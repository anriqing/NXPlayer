# NXplayer v1 设计 SPEC

- 日期：2026-12-12
- 状态：待评审
- 目标平台：HarmonyOS 7（API 26），手机与平板，arm64 真机
- 工程名：NXplayer，bundleName `com.nxplayer.app`

## 1. 背景与目标

### 1.1 背景

现有鸿蒙 7 的本地/NAS 播放器中，流心播放器体验最接近 MXPlayer，但缺少两项能力：

1. 跨目录的「最近添加」——新文件放进任意子目录后无法直观看到；
2. 用第 x 秒画面作为视频封面。

VidHub 只有「最近添加」，且依赖 TMDB 在线刮削，私有视频/未刮削资源体验差。

已有分析见 `docs/流心播放器改造方案.md`。本 SPEC 描述**自主开发**的完整播放器，不复用流心代码，不依赖其私有子模块。

### 1.2 v1 目标

1. 本地目录 + SMB 共享的目录浏览；
2. 跨来源「最近添加」聚合页，按天分组，7 天内新条目带 NEW 角标；
3. 播放中一键「用当前画面作封面」，或片库弹窗拖动到第 x 秒取帧作封面；
4. 基础播放控制 + MXPlayer 式手势，播放进度记忆；
5. 家庭多设备自签侧载使用。

### 1.3 非目标（v1 明确不做）

| 非目标 | 原因 |
|---|---|
| avi / rmvb / wmv 回放 | 系统 AVPlayer 不支持；文件在列表可见但标「不支持」 |
| 字幕（内封轨、外挂 srt/ass） | 已确认基本不需要 |
| WebDAV / NFS / DLNA / 投屏 | v1 网络源只做 SMB |
| TMDB 刮削、海报墙、媒体库归组 | 主浏览方式为目录浏览 |
| 后台扫描、后台播放、画中画 | 鸿蒙后台限制与耗电，v1 不做 |
| 多用户、云同步、账号体系 | 家庭自用，状态按设备本地保存 |
| 上架应用市场 | 家庭设备自签侧载 |

## 2. 需求与验收标准

### 2.1 功能 A：最近添加

| 编号 | 需求 | 验收标准 |
|---|---|---|
| A1 | 跨来源聚合 | 本地目录与 SMB 来源的新文件出现在同一列表 |
| A2 | 按时间倒序 | 分「今天 / 昨天 / 本周 / 更早」四组；有真实 mtime 用 mtime，否则用首次发现时间 |
| A3 | 新文件标记 | 基线扫描之后首次被发现的条目，7 天内带 NEW 角标 |
| A4 | 直达播放 | 点击进入播放器；长按弹出操作菜单（详情、设为封面、隐藏此条） |
| A5 | 打开即用 | 有缓存时进入页面 1 秒内出首屏；扫描在页面内异步进行（非系统后台任务），顶部显示进度 |
| A6 | 可控 | 下拉刷新触发全量扫描；单个来源可禁用；扫描可中断；离线时读缓存可用 |

### 2.2 功能 B：指定秒作封面

| 编号 | 需求 | 验收标准 |
|---|---|---|
| B1 | 播放中一键设置 | 播放器「更多」菜单点「用当前画面作封面」，返回列表后封面立即更新 |
| B2 | 库内任意时间点 | 详情弹窗「截取第 x 秒作封面」，拖动时间轴 500ms 内更新帧预览 |
| B3 | 可回溯 | 记住取帧时间 `cover_time_ms`，播放器菜单「回到封面帧」跳转到该时间 |
| B4 | 可恢复 | 「恢复默认封面」删除自定义封面，回到自动缩略图 |
| B5 | 状态持久 | 杀进程重进后自定义封面仍生效 |

### 2.3 基础片库与浏览

| 编号 | 需求 | 验收标准 |
|---|---|---|
| C1 | 来源管理 | 添加本地文件夹（系统目录选择器）、添加 SMB 共享（地址/共享名/账号）；可改名、禁用、删除 |
| C2 | 目录浏览 | 列表/网格两种视图；面包屑导航；文件夹与视频混排，文件夹优先、按名称排序 |
| C3 | 视频信息 | 卡片显示文件名、大小、修改时间（可得时）、时长（抽帧后回填）、NEW/不支持角标 |
| C4 | 自适应 | 手机单列、平板多列；横竖屏均可用 |

### 2.4 播放与手势

| 编号 | 需求 | 验收标准 |
|---|---|---|
| D1 | 基础控制 | 播放/暂停、拖动进度、±10 秒、倍速 0.5/0.75/1.0/1.25/1.5/2.0、画面比例（自适应/填充/裁剪） |
| D2 | 手势 | 双击左/右 ±10 秒；左右滑进度预览；左半屏上下滑调亮度、右半屏上下滑调音量；长按 2 倍速；锁屏按钮 |
| D3 | 进度记忆 | 播放中每 5 秒与暂停/退出时保存；再次播放自动续播，控件提示「从 xx:xx 继续 · 重播」 |
| D4 | 状态保持 | 播放中保持屏幕常亮；退出播放器释放 AVPlayer 与 SMB 流 |

## 3. 技术选型与约束

### 3.1 环境

| 项 | 要求 |
|---|---|
| IDE | DevEco Studio 26.0.x + HarmonyOS SDK 26（API 26） |
| 构建目标 | arm64-v8a 真机；不使用模拟器（SMB 库含 arm64 原生库，模拟器 x86_64 无法加载）；真机验证为发布门槛 |
| 最低系统 | HarmonyOS 6.1（API 24），`compatibleSdkVersion 6.1.1(24)`；低于该版本的设备安装报 9568297 |
| 签名 | 华为账号实名 + 自动签名；家庭设备 UDID 需加入调试证书设备列表 |
| 系统设置 | 开发者模式、USB 调试、关闭纯净模式「增强防护」 |

### 3.2 播放内核

使用系统 `media.AVPlayer`（@kit.MediaKit）。

- 支持：MP4、MPEG-TS、MKV 容器（AVPlayer 官方支持范围）。
- 可播放扩展名白名单：`mp4, m4v, mkv, ts, m2ts`。
- 可显示但不可播放：`mov, avi, rmvb, wmv, webm, flv`（卡片显示「不支持」角标，点击提示「当前版本不支持该格式」）。
- 其他扩展名不视为视频，不显示。
- 视频渲染使用 `XComponent` 的 SurfaceId（`avPlayer.surfaceId`）。
- 不使用 AVPlayer 字幕能力（非目标）。

### 3.3 SMB 客户端选型策略

SMB 访问封装在 `SmbClient` 接口后，v1 用现成库实现。候选：

| 候选 | 形态 | 已知能力 | 风险 |
|---|---|---|---|
| `@isaced/libsmb2-ohos` | libsmb2 预编译 HAR + NAPI | 列目录含 mtime、stat、readFile | 随机区间读接口需实测 |
| `@ohos/libsmbclient` | Samba libsmbclient + NAPI | connect/openDir/stat/openFile、随机读 | 初始化需设置 cacheDir；线程模型需遵守 |

**决策规则（M0 验证阶段执行，1~2 人日）**，用用户家庭 NAS 实测：

1. 能完成 SMB2 或 SMB3 协商并认证（guest 与账号两种）；
2. 能列目录并返回文件大小；至少一个候选能返回 mtime；
3. 能从任意偏移读取 1MB 数据，局域网内单次 ≤2 秒；
4. 顺序读吞吐 ≥15MB/s（千兆局域网，机械盘 NAS 下限）；
5. 连续 30 分钟播放无崩溃、无连接泄漏。

选择顺序：两项都通过 → 选支持 mtime 的 `@isaced/libsmb2-ohos`；仅一项通过 → 选通过者；均不通过 → 触发方案变更（改为自编 libsmb2 NAPI），需重新评估工期后经用户确认，不在本 SPEC 实施范围内。

`SmbClient` 最小接口：

```ts
interface SmbClient {
  connect(server: SmbServer): Promise<void>;
  list(share: string, path: string): Promise<SmbEntry[]>;   // 含 name/size/isDir/mtime?
  stat(share: string, path: string): Promise<SmbEntry>;
  open(share: string, path: string): Promise<SmbHandle>;
  read(handle: SmbHandle, offset: number, length: number): Promise<ArrayBuffer>;
  close(handle: SmbHandle): Promise<void>;
  disconnect(): Promise<void>;
}
```

约束：同一 `SmbClient` 会话上的操作串行化；连接与读取不得在 UI 线程阻塞；读取通过 TaskPool `@Concurrent` 投递。

### 3.4 本地 HTTP 代理（SMB 播放与抽帧的唯一数据通路）

SMB 视频不能直接交给 AVPlayer，需应用内 HTTP 服务中转：

- 使用 `@ohos.net.socket` 的 `constructTCPSocketServerInstance()` 实现最小 HTTP/1.1 服务。
- 只监听 `127.0.0.1`；端口从 `18080–18099` 依次尝试，全部占用则报错提示。
- URL 形态：`http://127.0.0.1:<port>/s/<fileId>`。`fileId` 为启动时随机生成的会话内不透明 ID，映射到 `(sourceId, path)`；应用重启后全部失效。
- 支持方法：`GET`、`HEAD`。
- 支持单区间 `Range: bytes=start-end`，返回 `206` + `Content-Range`；无 Range 返回 `200`；越界返回 `416`。`Accept-Ranges: bytes` 始终返回。
- `Content-Length` 取自 SMB `stat`，不做分块传输。
- 读取策略：按 8MB 对齐窗口预读，窗口内存缓存（单文件最多 2 个窗口）；来自抽帧的小随机读不触发整窗预读。
- 并发：最多 4 个 TCP 连接、2 个并发 SMB 流（播放 + 缩略图）。缩略图请求由队列串行化。
- 生命周期：首个 SMB 打开时惰性启动；无活动流 30 秒后自动关闭；应用退出时强制关闭。
- 明文 HTTP 策略：通过 `module.json5` 的网络安全配置放行 `127.0.0.1` / `localhost` 的明文流量（API 23+ 的 `5411012` 错误对应此项）。M0 阶段验证该配置对 `AVMetadataExtractor.setUrlSource` 生效。

### 3.5 抽帧能力

| 来源 | 接口 | 说明 |
|---|---|---|
| 本地文件 | `AVImageGenerator.fetchFrameByTime`（fd） | 仅支持本地 fd |
| SMB 文件 | `AVMetadataExtractor.setUrlSource(proxyUrl)` + `fetchFrameByTime`（API 20+） | 支持 http/https 的 MP4/TS/MKV；不支持 HLS/直播 |

统一封装 `FrameExtractor.extract(source, positionMs): Promise<PixelMap>`，内部按来源选择上述路径；失败时返回错误，不影响播放。

### 3.6 权限与本地文件访问

| 能力 | 方式 |
|---|---|
| 网络 | `ohos.permission.INTERNET` |
| 本地文件夹 | 系统目录选择器获取 URI，调用系统 URI 持久化授权接口（`persistPermission`，只读）；保存根 URI 到来源配置；不申请宽泛存储权限 |
| 保持屏幕常亮 | `window.setWindowKeepScreenOn(true)`（播放页） |
| 亮度手势 | 窗口亮度 `window.setWindowBrightness`，不修改系统亮度 |
| 音量手势 | `@ohos.multimedia.audio` AudioVolumeManager 修改系统媒体音量，需 `ohos.permission.MODIFY_AUDIO_SETTINGS`；未授予时降级为 `AVPlayer.setVolume`（0~1） |

本地目录持久化授权有数量上限（系统限制约 512 条），v1 来源数量上限 32 个，满足家庭场景。

## 4. 总体架构

### 4.1 分层

```
┌────────────────────────── UI 层 ──────────────────────────┐
│ SourcesPage   BrowsePage   RecentAddedPage   PlayerPage   │
│ SettingsPage  CoverPickerDialog   PlayerControls(手势)     │
└──────────────────────────────┬────────────────────────────┘
                               │ 仅通过 Service 接口调用
┌────────────────────────── 服务层 ──────────────────────────┐
│ SourceStore      LibraryStore       RecentAddedIndex       │
│ RecentAddedScanner  ThumbnailService  CoverService         │
│ ProgressStore       PlayerEngine(AVPlayer 封装)            │
└──────────────┬──────────────────────────────┬──────────────┘
               │                              │
┌────── 媒体源抽象 ──────┐        ┌──── 网络/存储适配 ────┐
│ MediaSource (interface)│        │ SmbClient (interface) │
│  ├ LocalSource  → fd://│        │  ├ Libsmb2Adapter     │
│  └ SmbSource   → http │        │  └ LibsmbclientAdapter│
└────────────┬───────────┘        └───────────┬───────────┘
             │                                │
      ┌──────▼──────────┐           ┌─────────▼─────────┐
      │ LocalHttpServer │◄──────────│  SMB 读取(随机读)  │
      │ TCPSocket+Range │           └───────────────────┘
      │ 预读缓存 8MB/流  │
      └─────────────────┘
```

### 4.2 模块职责

| 模块 | 职责 | 依赖 |
|---|---|---|
| `SourceStore` | 来源配置增删改查、凭据存取、启停 | Asset Store、Preferences |
| `SmbClient` 适配器 | SMB 连接、列目录、stat、随机读 | 第三方 SMB 库 |
| `LocalHttpServer` | Range 服务、fileId 映射、预读缓存 | SmbClient |
| `MediaSource` | 对上层暴露 `fd://` 或代理 URL；统一本地/SMB 差异 | LocalSource / SmbSource |
| `LibraryStore` | 目录列表内存缓存、最近目录记忆 | MediaSource |
| `RecentAddedIndex` | 索引模型、分组排序、防抖原子落盘 | 文件系统 |
| `RecentAddedScanner` | 前台 BFS 增量/全量扫描、基线与新文件判定 | MediaSource |
| `ThumbnailService` | 可见区缩略图队列、自动缩略图、缓存 LRU | FrameExtractor |
| `CoverService` | 指定时间抽帧、封面落盘、封面元数据 | FrameExtractor |
| `ProgressStore` | 播放进度存取（LRU 5000 条） | 文件系统 |
| `PlayerEngine` | AVPlayer 状态机、seek、倍速、surface 绑定 | AVPlayer |
| UI 组件 | 展示与交互，不直接访问文件系统/SMB | Service 层 |

### 4.3 工程结构

```
entry/src/main/ets/
  entryability/EntryAbility.ets
  pages/
    SourcesPage.ets  BrowsePage.ets  RecentAddedPage.ets
    PlayerPage.ets   SettingsPage.ets
  components/
    VideoCard.ets  RecentGroupHeader.ets  CoverPickerDialog.ets
    PlayerControls.ets  EmptyState.ets  SourceEditDialog.ets
  service/
    library/ SourceStore.ets LibraryStore.ets
             RecentAddedIndex.ets RecentAddedScanner.ets
    smb/     SmbClient.ets Libsmb2Adapter.ets LibsmbclientAdapter.ets
    http/    LocalHttpServer.ets RangeParser.ets ReadAheadCache.ets
    media/   MediaSource.ets LocalSource.ets SmbSource.ets FrameExtractor.ets
    thumb/   ThumbnailService.ets CoverService.ets
    play/    PlayerEngine.ets ProgressStore.ets
  model/     Source.ets MediaItem.ets RecentEntry.ets Cover.ets
  common/    Constants.ets NavigationRoutes.ets Breakpoints.ets
  utils/     Hash.ets AtomicJsonFile.ets FileType.ets TimeFormat.ets
```

### 4.4 核心数据模型

```ts
export type SourceType = 'local' | 'smb';

export interface SmbServer {
  host: string;            // 主机名或 IP
  port: number;            // 默认 445
  share: string;           // 共享名
  rootPath: string;        // 共享内相对根路径，默认 ''
  domain?: string;
}

export interface Source {
  id: string;              // 本地：sha1('local:'+rootUri)；SMB：sha1('smb:'+host+':'+port+'/'+share+'/'+rootPath)
  type: SourceType;
  label: string;           // 展示名
  localRootUri?: string;   // 本地目录 URI
  smb?: SmbServer;         // SMB 配置（不含密码）
  enabled: boolean;
  createdAt: number;
  lastScanAt: number;
  baselineDone: boolean;   // 首扫完成标记
  baselineAt?: number;     // 基线扫描完成时间，NEW 判定依据
}

export interface MediaItem {
  sourceId: string;
  path: string;            // 源内相对路径，统一 '/' 分隔
  name: string;
  size: number;
  isDir: boolean;
  mtime?: number;
  playable: boolean;       // 扩展名是否在可播放白名单
  durationMs?: number;     // 抽帧或播放后回填
  coverPath?: string;      // 自定义封面沙箱路径
}

export interface RecentEntry {
  key: string;             // sourceId + '\0' + path
  sourceId: string;
  path: string;
  name: string;
  size: number;
  firstSeen: number;       // 首次发现时间
  lastSeen: number;        // 最近一次扫描仍存在
  modified?: number;       // 真实 mtime（可得时）
  durationMs?: number;
  missing?: boolean;       // 本次扫描未再出现
  hidden?: boolean;        // 用户从列表隐藏，扫描仍维护
}

export interface CoverMeta {
  coverPath: string;       // files/covers/<sha1>.jpg
  coverTimeMs: number;     // 取帧时间
  origin: 'auto' | 'frame';
  updatedAt: number;
}
```

封面元数据按 `key`（同 `RecentEntry.key`）存放在 `files/covers/index.json`，不写入 `RecentEntry` 文件本身，避免扫描与封面互相覆盖。

## 5. 核心数据流

### 5.1 来源管理与本地目录

1. 添加本地来源：系统目录选择器选中文件夹 → 立即调用持久化授权 → 读取根目录判断可访问 → 写入 `SourceStore`。目录枚举使用 `fs.listFile(rootUri)`；子项 URI 由根 URI + 相对路径拼接，全部依赖目录级持久化授权。
2. 添加 SMB 来源：输入主机/IP、端口、共享名、根路径、账号密码 → 尝试连接并列一次目录 → 成功后保存配置；密码写入 Asset Store（键为 `source.id + ':smb'`），配置文件只存非敏感字段。
3. 禁用来源：保留配置与索引，列表与最近添加中隐藏，不参与扫描。
4. 删除来源：删除配置、索引文件、该来源缩略图/封面；Asset Store 凭据一并删除。

### 5.2 目录浏览

1. 进入 `BrowsePage(sourceId, path)`：先读内存缓存，未命中则调用 `MediaSource.list`。
2. 文件夹排在文件前，各按名称自然排序（数字感知）。
3. 视频文件按扩展名判定 `playable`；不可播放项显示「不支持」角标。
4. 进入视频文件：本地直接 `fd://` 播放；SMB 先注册 fileId，再由 `LocalHttpServer` 提供 URL。
5. 目录列表仅内存缓存（LRU 20 个目录），不做全树持久化；断网时已有缓存目录可浏览，未缓存目录提示重试。

### 5.3 最近添加扫描

**首次扫描（`baselineDone === false`）**

- 递归遍历来源根目录，建立索引；
- 全部条目 `firstSeen = 扫描开始时间`，若有 mtime 则 `modified = mtime`；
- 扫描完成后置 `baselineDone = true`、`baselineAt = now`；
- 不产生 NEW 标记。

**后续扫描**

- 索引中不存在的文件 → 新增，`firstSeen = now`；
- 已存在文件 → 更新 `lastSeen`、`size`、`modified`；
- 索引中但本次未出现 → `missing = true`；连续缺失满 7 天删除条目。

**扫描参数**

| 参数 | 值 |
|---|---|
| 触发时机 | 进入最近添加页：`baselineDone = false` 时全量基线扫描；否则增量（距上次扫描 ≥10 分钟才扫）；下拉刷新（全量） |
| 遍历方式 | BFS，深度上限 8 |
| 并发 | 本地来源 4 个目录并发；SMB 单会话串行（受库线程模型限制） |
| 单源条目上限 | 20000，超出停止收录并记日志 |
| 单次超时 | 180 秒，超时保留已扫结果 |
| 可中断 | 退出页面或用户点「停止」即中断，已写入部分保留 |
| 排除目录 | `@eaDir`、`#recycle`、`$RECYCLE.BIN`、`System Volume Information`、`.Trash`、`.thumbnails`、`lost+found`、`.git` |
| 收录扩展名 | `mp4, m4v, mkv, ts, m2ts, mov, avi, rmvb, wmv, webm, flv` |

**分组与 NEW**

- 时间基准：`modified ?? firstSeen`；
- 分组：今天 / 昨天 / 本周（本周一至今且非今天昨天）/ 更早；
- NEW：`firstSeen >= baselineAt` 且 `now - firstSeen ≤ 7 天`；
- 隐藏：长按菜单「隐藏此条」置 `hidden = true`，列表不显示；扫描继续维护该条目。

### 5.4 播放流程

```
用户点视频
  ├─ 不可播放 → 提示「当前版本不支持该格式」
  └─ 可播放
      ├─ 本地 → fs.open(uri) → fd://
      └─ SMB  → 确保 SmbClient/SmbSource 就绪
               → LocalHttpServer 注册 fileId
               → http://127.0.0.1:<port>/s/<fileId>
  → PlayerEngine: idle → initialized → prepared → playing
  → 绑定 XComponent surfaceId
  → 读 ProgressStore：10s ≤ pos ≤ duration-30s 时 seek 并提示续播
  → 播放中每 5s / 暂停 / 退出 / 进入后台 保存进度
```

`PlayerEngine` 状态机（AVPlayer）：

- 监听 `stateChange`、`error`；进度显示与自动保存使用 500ms 定时器读取 `currentTime`（不依赖 `timeUpdate` 事件）；
- `prepared` 后读取 duration；seek 使用 `seek(ms, SeekMode.SEEK_PREV_SYNC)`；
- 倍速使用 `setPlaybackSpeed`；
- 退出时顺序执行 `pause → release`；本地 fd 关闭；SMB 流注销。

### 5.5 缩略图管线

1. 卡片进入视口 → 请求缩略图；离开视口取消未开始的请求。
2. 队列串行（并发 1），播放中缩略图请求让位 200ms 后再执行，避免与播放抢 SMB 带宽。
3. 时长获取：本地用 `AVMetadataExtractor.fetchMetadata(fd)`，SMB 用 `AVMetadataExtractor.setUrlSource(proxyUrl)` + `fetchMetadata()`，结果回填 `durationMs`。
4. 本地取帧：`AVImageGenerator.fetchFrameByTime(fd, min(10%时长, 300s))`，fd 按请求打开、用完关闭。
5. SMB 取帧：先经 `SmbSource` 注册 fileId（未启动时启动 `LocalHttpServer`），再用 `AVMetadataExtractor.setUrlSource(proxyUrl)` + `fetchFrameByTime`。
6. 时长未知时取 0 秒帧作为兜底。
7. 输出 480×270 JPEG，存 `cache/thumbs/<sha1(key)>.jpg`；缓存上限 300MB，按最近使用 LRU 清理。
8. 浏览页与最近添加均优先使用自定义封面，其次缩略图。

### 5.6 封面取帧流程

**入口 1：播放中「用当前画面作封面」**

1. 读取 `avPlayer.currentTime`；
2. `CoverService.extract(source, positionMs)` 走 `FrameExtractor`（与缩略图同一通路，得到无 UI 叠加的干净帧）；
3. 等比裁剪为 720×405，编码 JPEG，写入 `files/covers/<sha1(key)>.jpg`（临时文件 + rename 原子替换）;
4. 更新 `files/covers/index.json`：`origin='frame'`、`coverTimeMs`；
5. 通知列表封面刷新（页面级 `coverRefreshToken`）；
6. Toast「已设为封面」。

**入口 2：库内「截取第 x 秒作封面」**

1. 打开弹窗时经 `AVMetadataExtractor`（本地 fd / SMB 代理 URL）读取时长，进度条范围 0~duration；读取失败则隐藏入口 2；
2. 拖动 → 500ms 防抖 → 请求预览帧；同一时刻最多 1 个在途请求，过期请求按 requestId 丢弃；
3. 预览显示 16:9 区域；
4. 点「设为封面」执行与入口 1 相同的 3~6 步。

**边界**

| 场景 | 处理 |
|---|---|
| 不可播放格式 | 两个入口均不可用 |
| 时长未知（如 ts 探测失败） | 入口 2 隐藏；入口 1 仍可用（取当前时间） |
| 连续点击 | `coverRunning` 互斥，按钮置灰 |
| 抽帧失败 | Toast「取帧失败，请重试」，不写半成品文件 |
| 网络中断（SMB） | Toast「网络中断」，取消任务 |
| 「恢复默认封面」 | 删除封面文件与索引项，`origin` 回到 `auto` |

### 5.7 播放进度

- 键：`sha1(sourceId + '\0' + path + '\0' + size)`；
- 值：`{ positionMs, durationMs, updatedAt }`；
- 保存时机：播放中每 5 秒、暂停、退出播放器、应用进入后台；
- 续播条件：`10s ≤ positionMs ≤ durationMs - 30s`；
- 容器：`files/progress.json`，上限 5000 条，超出按 `updatedAt` 淘汰。

## 6. 存储设计

```
files/
  sources.json                  Source[]（不含密码）
  recent/
    <sourceId>.json             RecentEntry[]（按时间倒序）
  covers/
    index.json                  { [key]: CoverMeta }
    <sha1(key)>.jpg             自定义封面 720×405
  progress.json                 播放进度
cache/                          系统可清理，可再生
  thumbs/<sha1(key)>.jpg        自动缩略图 480×270
```

- 所有 JSON 写入：写 `tmp/<name>.tmp` → `fs.rename` 原子替换；
- 索引写入 2 秒防抖，应用退出时强制落盘；
- 单来源索引文件上限 5MB；
- 封面与进度在文件系统中独立于扫描索引，互不覆盖。

## 7. UI 设计

### 7.1 页面与导航

| 页面 | 内容 |
|---|---|
| `SourcesPage` | 来源列表（本地/SMB 图标、名称、类型）；「添加来源」；点击进入 BrowsePage；长按编辑/禁用/删除 |
| `BrowsePage` | 面包屑 + 列表/网格切换；文件夹与视频卡片；下拉刷新；空态（空文件夹/需要连接） |
| `RecentAddedPage` | 来源筛选下拉；刷新与扫描进度；按天分组卡片；NEW 角标；缺失项置灰；下拉刷新；空态区分「未添加来源」与「暂无新文件」 |
| `PlayerPage` | 全屏视频 + 控件；横竖屏自适应；锁屏按钮 |
| `SettingsPage` | 缩略图缓存大小与清理；关于；版本 |
| `CoverPickerDialog` | 预览 + 时间轴 + 取消/设为封面 |
| `DetailsSheet` | 文件名、来源路径、大小、修改时间、时长；按钮：播放、设为封面、恢复默认封面、隐藏此条 |
| `SourceEditDialog` | 本地：目录选择器；SMB：主机/端口/共享/根路径/账号/密码/测试连接 |

### 7.2 线框

```
最近添加
┌──────────────────────────────────────┐
│ [全部来源 ▾]                 [⟳ 42/318] │
│ ── 今天 ──────────────────────────────│
│ ┌────┐ 剧集名.S02E03.mkv        NEW   │
│ │封面│ 2:14:03 · 影音库/日剧          │
│ └────┘                                │
│ ── 昨天 ──────────────────────────────│
│ ...                                   │
└──────────────────────────────────────┘

播放器（点按显示控件）
┌──────────────────────────────────────┐
│ ← 剧集名.S02E03.mkv                    │
│                    [锁屏]              │
│              （视频画面）               │
│                    [更多 ⋮]            │
│  00:12:34 ──────●────────── 01:02:11  │
│         [«10]    ▶/⏸    [10»]         │
└──────────────────────────────────────┘

取帧弹窗
┌──────────────────────────────┐
│      [ 帧预览 16:9 ]          │
│  00:12:34  ●──────────────    │
│  [取消]            [设为封面]  │
└──────────────────────────────┘
```

### 7.3 手势定义

| 手势 | 行为 |
|---|---|
| 单击画面 | 显示/隐藏控件（3 秒自动隐藏） |
| 双击左半屏 | 后退 10 秒，短暂提示「-10s」 |
| 双击右半屏 | 前进 10 秒，短暂提示「+10s」 |
| 水平拖动 | 进度预览，松手 seek |
| 左半屏垂直拖动 | 窗口亮度 |
| 右半屏垂直拖动 | 系统媒体音量 |
| 长按画面 | 临时 2 倍速，松手恢复 |
| 锁屏按钮 | 屏蔽以上手势与控件，仅保留解锁 |

### 7.4 自适应

- 断点：宽度 < 600vp 手机单列；600~840vp 双列；> 840vp 三列。
- 平板横屏时最近添加为两栏（分组导航 + 内容）。
- 播放页控件尺寸按断点缩放，触控目标 ≥ 44vp。

## 8. 错误处理

| 场景 | 行为 |
|---|---|
| SMB 认证失败 | 来源卡片标红，提示重新编辑凭据 |
| SMB 主机不可达/超时（10 秒） | Toast「无法连接」，目录页可重试 |
| 播放中断网 | 暂停播放并提示，保留进度；用户可重试 |
| HTTP 代理端口全被占用 | 启动失败，Toast「本地播放服务启动失败」，记录日志 |
| 明文 HTTP 被系统拒绝（5411012） | 提示配置错误；M0 已验证网络安全配置 |
| AVPlayer 报错 | 暂停并 Toast「无法播放（错误码 xxx）」，退出播放页 |
| 不可播放格式 | 入口禁用/点击提示，不创建播放器 |
| 抽帧失败 | Toast 提示，不写文件 |
| 磁盘写入失败 | 保留旧封面/索引，Toast「保存失败」 |
| 索引文件损坏 | 读取失败时备份原文件为 `.bak`；保留 `baselineDone/baselineAt`，重建空索引并全量扫描该来源，全部按基线处理，不产生 NEW |
| 扫描超时/中断 | 保留已收录条目，下次增量继续 |
| 应用被杀 | 索引与进度每 2 秒/5 秒落盘，最多丢失 5 秒进度 |

## 9. 性能预算

| 场景 | 目标 |
|---|---|
| 冷启动到来源页 | ≤1.5 秒 |
| 最近添加首屏（缓存 10000 条） | ≤1 秒 |
| 增量扫描 2000 个 SMB 文件 | ≤90 秒，可中断 |
| 缩略图生成（局域网） | 单个 ≤1.5 秒，可见区 20 个 ≤10 秒 |
| SMB 代理顺序读吞吐 | ≥15MB/s（M0 验证门槛） |
| 播放内存占用 | ≤250MB |
| 缩略图缓存 | 300MB LRU |
| 单来源索引 | ≤5MB / ≤20000 条 |

## 10. 测试策略

### 10.1 单元测试

- `RangeParser`：单区间、开区间、越界（416）、非法头；
- 时间分组与 NEW 判定：边界日期、时区、基线；
- `RecentAddedIndex`：新增/更新/缺失/清理合并逻辑；
- `ProgressStore`：续播条件、LRU 淘汰；
- 扩展名白名单与 `playable` 判定；
- `AtomicJsonFile`：模拟中断后文件仍完整。

### 10.2 集成测试（真机）

- 本地文件夹导入 → 浏览 → 播放 → 进度记忆；
- SMB 来源添加（guest / 账号）→ 浏览 → 播放 → seek；
- 代理 Range：`GET` 带 `Range` 返回 206 且内容正确；
- 抽帧：本地与 SMB 各取 3 个时间点，覆盖自定义封面；
- 扫描：新增文件 → 最近添加出现 NEW；删除文件 → 7 天后清理。

### 10.3 验收用例

1. 在 SMB 的深层子目录新增 mkv，进入最近添加，增量扫描后 90 秒内出现并带 NEW。
2. 断网时最近添加仍显示缓存；恢复网络后下拉刷新更新。
3. 播放 SMB mkv，任意拖到 80% 位置继续播放，无花屏/卡死；退出重进自动续播。
4. 播放到 12:34 点「用当前画面作封面」，返回列表封面即时更新；杀进程重进仍生效。
5. 库内弹窗拖到 3:00 设为封面，预览帧与最终封面一致；「回到封面帧」跳到 3:00。
6. 「恢复默认封面」后回到自动缩略图。
7. avi/rmvb/wmv 文件显示且标「不支持」，点击给出明确提示，不崩溃。
8. 手机竖屏、手机横屏、平板横屏三种布局正常。
9. 错误的 SMB 密码：来源标红并提示，不阻塞其他来源。
10. 冷启动进最近添加（10000 条缓存）1 秒内出首屏。
11. 双击、滑动、长按、锁屏手势符合第 7.3 节定义。
12. 首次接入大库（>5000 文件）不产生全量 NEW，只有基线后的新增带 NEW。

## 11. 里程碑与工期

| 阶段 | 内容 | 人日 |
|---|---|---|
| M0 验证 | 环境与空白 HAP 真机安装；SMB 库选型实测；本地 HTTP + `AVMetadataExtractor` 抽帧验证；明文策略验证 | 2 |
| M1 骨架 | 工程分层、导航、来源模型与本地目录导入/浏览 | 3 |
| M2 播放核心 | 本地 HTTP 代理、SMB 播放、PlayerEngine、控件、手势、进度记忆 | 5 |
| M3 最近添加 | 扫描器、索引、分组页面、NEW、下拉刷新 | 4 |
| M4 缩略图与封面 | 缩略图管线、取帧弹窗、播放中设封面、恢复默认 | 4 |
| M5 打磨交付 | 错误处理、空态、平板布局、家庭设备签名与安装说明 | 3 |
| M6 回归 | 验收用例全跑、弱网/大库/长播回归 | 3 |
| 合计 | | 24（区间 20~28） |

**前置依赖**：M0 的 SMB 选型结论决定 M2 排期；若选型失败触发自编原生库，需重新评估并另行确认。

## 12. 风险与缓解

| 风险 | 影响 | 缓解 |
|---|---|---|
| 现成 SMB 库不满足（SMB3/随机读/吞吐） | 主干卡住 | M0 最先验证；`SmbClient` 接口隔离；备选自编 libsmb2 需变更确认 |
| 明文 HTTP 策略拒绝 localhost | 播放/抽帧不可用 | M0 用网络安全配置验证；备选：`AVDataSrcDescriptor` 仅用于播放（抽帧仍走下载策略） |
| 代理吞吐不足 | 4K 高码率卡顿 | 8MB 预读窗口、增大到 16MB、限制缩略图并发；实测门槛写入 M0 |
| ts 容器兼容性差异 | 部分录播无法播放 | 真机矩阵测试；失败则标「不支持」并记录 |
| AVPlayer 长时间播放内存增长 | 中途崩溃 | 30 分钟长播回归；退出严格 release |
| 扫描大库耗时 | 首扫体验差 | 限深限条数、可中断、基线机制、增量扫描 |
| 索引/封面写入中断损坏 | 数据丢失 | 临时文件 + rename；损坏自动备份重建 |
| 家庭设备签名过期/UDID 未登记 | 无法安装 | 文档化 AGC 设备列表维护与每年换签流程 |
| 后台/锁屏打断 SMB 连接 | 续播失败 | 回到前台重建连接并 seek 上次位置 |

## 13. 决策记录

| 决策 | 结论 | 依据 |
|---|---|---|
| 开发形态 | 完整播放器，系统 AVPlayer | 用户确认；避免私有子模块；主流格式够用 |
| 网络协议 | 仅 SMB | 用户确认 |
| 老格式 | 可见不可播 | 用户确认少量老文件可暂不支持 |
| 字幕 | 不做 | 用户确认基本不需要 |
| 使用范围 | 家庭多设备、自签侧载 | 用户确认 |
| 浏览模型 | 目录浏览 + 最近添加 | 用户确认；不依赖刮削 |
| 播放控制 | 基础 + MXPlayer 式手势 | 用户确认 |
| SMB 接入 | 现成库 + 本地 HTTP 代理（方案 1） | 用户确认；接口隔离可升级自编原生库 |
