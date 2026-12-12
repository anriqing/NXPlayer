# NXplayer 功能增强 SPEC：兼容性框架、预览缩略图、搜索与播放队列

- 日期：2026-12-12
- 状态：已确认，按本 SPEC 实施
- 范围：TOP2（格式/编码兼容框架 + 探测降级）、TOP4（进度条缩略图预览）、TOP5（全局搜索/排序筛选/播放队列）
- 基线：`master`（3793c94）

## 1. 背景与目标

NXplayer v1 已具备本地/SMB 浏览、最近添加、封面与基础播放。与 MX Player 相比，三项高频能力缺口最影响日常使用：

1. 无法播放时只给笼统提示，`.mov` 等实际可播文件被扩展名白名单误拦截，AVI/RMVB/WMV 与 AC3/DTS 音轨缺少原因说明；
2. 拖动进度条只能看时间，无法预览画面；
3. 万级文件库缺少跨来源搜索、排序筛选与连续播放。

本次目标：

- 建立可扩展的解码兼容层：容器/编码探测、判定、持久化缓存、软解插件边界；不做真实 FFmpeg 解码。
- 播放页拖动进度条时显示该时间点缩略图，并按需补齐缓存。
- 提供跨来源搜索、浏览页排序/筛选，以及目录/搜索结果顺序的播放队列与自动连播。

## 2. 非目标

- 不集成 FFmpeg 或任何原生软解库；`DecoderPlugin` 仅预留接口。
- 不实现字幕、音轨切换、投屏、后台播放。
- 不改播放内核（AVPlayer）与 SMB 传输层。
- 不持久化播放队列；进程重启后队列为空。
- 不做拼音/模糊搜索，仅大小写不敏感的子串匹配。

## 3. 功能 A：兼容性框架与探测降级

### A1. 容器探测

新增 `ContainerProbe`，输入文件头（最多 512 KiB）与文件尾（MP4 需要时最多 2 MiB），输出：

```ts
interface ProbeResult {
  container: 'mp4' | 'mov' | 'mkv' | 'webm' | 'ts' | 'avi' | 'rmvb' | 'wmv' | 'flv' | 'unknown';
  videoCodecs: string[];   // 如 h264 / hevc / vp9 / rv40
  audioCodecs: string[];   // 如 aac / mp3 / ac3 / eac3 / dts / opus
}
```

判定顺序与规则：

| 容器 | 识别依据 | 编码提取 |
|---|---|---|
| MP4/MOV | offset 4 `ftyp`; brand `qt  ` 记为 mov | 解析 `moov/trak/mdia/hdlr/stsd` 的 sample entry fourcc（`avc1/hvc1/hev1/vp09/mp4a/ac-3/ec-3/dtsc` 等） |
| MKV/WebM | `1A 45 DF A3` + DocType | 扫描 Tracks 内 CodecID（`V_MPEG4/ISO/AVC`、`V_MPEGH/ISO/HEVC`、`V_VP9`、`A_AAC`、`A_AC3`、`A_DTS` 等） |
| TS/M2TS | 同步字节 `0x47`，188/192 字节间隔 | 不解析编码（unknown） |
| AVI | `RIFF` + `AVI ` | 不解析编码 |
| RMVB | `.RMF` | 不解析编码 |
| WMV/ASF | 标准 ASF GUID | 不解析编码 |
| FLV | `FLV` | 不解析编码 |

探测失败（读取超时、越界、格式异常）返回 `unknown`，不阻塞后续播放尝试。

### A2. 兼容判定

```ts
type CompatVerdict = 'playable' | 'warning' | 'blocked' | 'unknown';

interface CompatDecision {
  verdict: CompatVerdict;
  reason: string;       // 面向用户的一句话
  probe?: ProbeResult;
  pluginAvailable: boolean;
}
```

规则：

1. 容器 `avi / rmvb / wmv / flv / webm`：`blocked`，原因「该容器需要软解，当前版本未安装软解插件」。
2. `mp4 / mov / mkv / ts`：
   - 视频编码含 `rv*`、`wmv*` 或已知不支持的编码 → `blocked`，原因包含编码名；
   - 音频编码含 `ac3 / eac3 / dts / truehd` → `warning`，原因「音轨可能无声，仍可尝试播放」；
   - 其余 → `playable`。
3. 探测结果 `unknown`：`unknown`，按原扩展名白名单决定是否尝试。
4. `.mov` 且编码为 H.264/HEVC + AAC/MP3 → `playable`（解除扩展名误拦截）。
5. `DecoderPlugin` 接口与注册表：`isAvailable()`、`canHandle(probe)`。当前无插件，`pluginAvailable = false`；若未来插件可用，`blocked` 可转为可尝试。

### A3. 缓存与读取

- `MediaSource` 新增 `readRange(path, offset, length): Promise<ArrayBuffer>`：
  - 本地：独立 fd 读取，`finally` 关闭；
  - SMB：独立 `open/read/close`，不影响播放句柄。
- 决策缓存写入 `files/compat.json`：

```ts
interface CompatRecord {
  key: string;        // sourceId + NUL + path
  size: number;
  mtime?: number;
  verdict: CompatVerdict;
  reason: string;
  container: string;
  videoCodecs: string;
  audioCodecs: string;
  updatedAt: number;
}
```

- 上限 2000 条，按 `updatedAt` 淘汰；size/mtime 变化视为失效。
- 内存 Map 作为一级缓存，避免重复探测。

### A4. UI 行为

- 浏览页点击视频：
  - 扩展名可播且无缓存记录：直接播放（保持现状，避免每次点击都探测）；
  - 扩展名不可播：先 `CompatService.check()`；
    - `playable` → 直接播放；
    - `warning` → Toast 提示后播放；
    - `blocked` → 弹窗显示原因，不创建播放器。
- 播放中/打开失败（含 5400106）：调用 `check()` 并记录结果；提示尽量区分「容器不支持」「视频编码不支持」「音轨可能无声」。
- 最近添加页详情面板：异步探测后显示「兼容性」行（容器 / 视频编码 / 音频编码 / 判定）；探测中显示「检测中…」，失败不显示。
- 不修改 `FileType` 的静态白名单语义；兼容层只决定「是否放行/如何提示」。

### A5. 验收

1. H.264/AAC 的 MP4 判定 `playable`。
2. H.265 + AC3 的 MKV 判定 `warning`，允许播放并提示音轨风险。
3. AVI/RMVB/WMV 点击后弹窗说明需要软解，不进入播放页。
4. H.264/AAC 的 `.mov` 可通过探测直接播放。
5. 探测读取失败时回到原扩展名逻辑，不崩溃、不长时间卡住（单次探测 ≤ 5 秒）。
6. 同一文件第二次点击命中缓存，无额外读取。

## 4. 功能 B：进度条缩略图预览

### B1. 生成计划

```ts
interface PreviewPlan { count: number; intervalMs: number; }
```

- `duration <= 0` → `count = 0`；
- `duration < 60 秒` → `count = max(1, ceil(duration/1000))`，`interval = duration/count`；
- 其余 → `count = 60`，`interval = duration/60`；
- `indexFor(positionMs)`：`clamp(floor(positionMs / interval), 0, count-1)`；
- `timeFor(index)`：`index * interval`。

### B2. 服务与缓存

新增 `PreviewStripService`：

- 目录：`cache/previews/<hash>/`，`hash = sha1('v1|' + sourceId + NUL + path + NUL + size)`；包含 `meta.json` 与 `0.jpg … n.jpg`。
- `meta.json`：`{ durationMs, count, intervalMs, done }`。
- 打开播放页后按低优先级串行生成：每次取帧 160×90、JPEG 质量 60；播放中每帧之间让位 200 ms，避免与 SMB 播放抢带宽。
- 已存在且元数据匹配的文件直接复用；缺失帧按索引顺序补齐。
- 支持取消：页面退出后停止后续帧，已生成文件保留。
- 缓存上限 200 MiB；设置页清理缓存时一并删除。
- 单帧失败跳过，不中断整条预览；连续失败 3 次停止本次生成。

### B3. UI

- `PlayerControls` 在拖动 Slider 时显示浮动预览条：
  - 内容：缩略图（若已生成）+ 对应时间；
  - 位置：按进度比例在进度条上方水平对齐（用左右 `Blank().layoutWeight` 近似，比例限制 5%–95%，避免贴边）；
  - 缩略图未就绪时只显示时间，不阻塞拖动与松手 seek。
- `PlayerPage` 持有 `PreviewStripService` 会话：`prepared` 后启动，`duration` 变化时重建，`aboutToDisappear` 取消。
- 预览 URI 数组通过 `@State` 传入控件，逐帧到达即刷新。

### B4. 验收

1. 打开视频后拖动进度条，已生成的帧按时间出现；未生成时显示时间。
2. 松手后正常 seek，不因预览请求卡顿或跳错位置。
3. 退出重进命中缓存，缩略图立即可用。
4. 设置页清理缓存后，预览文件被删除并可重新生成。
5. 生成过程不导致播放明显卡顿；失败文件仅无预览，不影响播放。

## 5. 功能 C：搜索、排序筛选与播放队列

### C1. 搜索

新增 `SearchService.search(query, options)`：

- 数据源：所有启用来源的 `RecentIndexStore` 索引条目（`missing`、`hidden` 排除）。
- 匹配：query 按空白拆词，全部词命中 `name.toLowerCase()` 或 `path.toLowerCase()`。
- 结果字段：`sourceId / path / name / size / mtime / durationMs / playable`。
- 排序：`modified ?? firstSeen` 倒序；上限 200 条。
- 未完成 `baselineDone` 的来源跳过；页面提示「部分来源尚未扫描，请先到最近添加完成扫描」。
- 索引损坏（`corrupted`）跳过该来源，不抛错。

新增 `SearchPage`：

- 入口：来源页顶部「搜索」按钮。
- 输入框 200 ms 防抖；「仅显示可播放」开关。
- 结果列表显示文件名、来源、路径、大小；点击播放，并把当前结果列表设为播放队列。

### C2. 排序与筛选

新增纯函数 `sortMediaItems(items, mode)` 与 `filterMediaItems(items, onlyPlayable)`：

- `mode`：`name`（默认，文件夹优先 + 自然序）、`mtime`（新→旧）、`size`（大→小）；文件夹始终排在文件前。
- 浏览页新增「排序」菜单（名称/时间/大小）与「仅可播」开关，即时重排当前列表。
- 排序偏好仅保存在页面会话（`@State`），不落盘。

### C3. 播放队列

新增 `PlaybackQueue`（挂到 `AppContext.queue`，内存态）：

```ts
interface QueueItem { sourceId: string; path: string; name: string; size: number; }

class PlaybackQueue {
  set(items: QueueItem[], startIndex: number): void;
  current(): QueueItem | undefined;
  next(): QueueItem | undefined;
  hasNext(): boolean;
  list(): QueueItem[];
  currentIndex(): number;
  jump(index: number): QueueItem | undefined;
  remove(index: number): void;
  clear(): void;
}
```

- `set` 时校验 `startIndex` 并钳制。
- `next()` 前进一位并返回；到末尾返回 `undefined`，索引保持在末尾。
- `remove` 删除当前项时索引指向下一项；删除当前项之前时索引减一。

入队规则：

- 浏览页：当前目录按显示顺序的可播放视频（不含文件夹）；
- 最近添加：当前可见条目顺序；
- 历史页：当前历史列表顺序；
- 搜索结果：当前结果顺序；
- 如果列表为空或无播放项，不设置队列。

播放页行为：

- `state === 'completed'` 且队列有下一项 → 自动播放下一项：释放当前引擎与流，更新当前 `sourceId/path`，重置进度与封面状态，重新走 `startPlayback()`。
- 自动连播失败：停止并停留在结束/错误状态，不循环重试。
- 「更多」菜单新增：
  - 「下一集」：手动前进；
  - 「播放队列」：显示当前与后续条目，可点击跳转、移除条目；
  - 队列为空时按钮隐藏或置灰。

### C4. 验收

1. 搜索跨本地与 SMB 来源命中文件名/路径，大小写不敏感。
2. 点击搜索结果后按结果顺序自动连播。
3. 目录播放结束自动下一集；到末尾停止。
4. 队列面板跳转/移除后索引正确；自动连播不重复播放同一文件。
5. 排序切换时间/大小/名称即时生效，文件夹始终在前。
6. 「仅可播」过滤隐藏不可播放条目。
7. 未扫描来源显示提示，不影响已扫描来源的结果。

## 6. 架构与模块

```
model/Compat.ets                     容器/编码/判定类型
service/compat/ContainerProbe.ets    纯字节解析（无 I/O）
service/compat/CompatService.ets     探测编排、缓存、判定、插件注册
service/media/MediaSource.ets        新增 readRange 接口
service/media/LocalSource.ets        readRange 实现
service/media/SmbSource.ets          readRange 实现
utils/PreviewPlan.ets                预览帧计划（纯函数）
service/thumb/PreviewStripService.ets 预览生成、缓存、取消
utils/MediaSort.ets                  排序/过滤（纯函数）
service/library/SearchService.ets    跨源搜索
service/play/PlaybackQueue.ets       队列模型
pages/SearchPage.ets                 搜索页
common/NavigationRoutes.ets          SEARCH 路由
common/AppContext.ets                注册 compat/preview/search/queue
pages/BrowsePage.ets                 排序/筛选/探测放行/入队
pages/RecentAddedPage.ets            队列/详情兼容性
pages/HistoryPage.ets                入队
pages/PlayerPage.ets                 预览、自动连播、队列面板
components/PlayerControls.ets        拖动预览浮层
components/DetailsSheet.ets          兼容性行
pages/SourcesPage.ets                搜索入口
components/SearchRow.ets（可选）      搜索结果行
```

数据流：

- 兼容：点击 → `CompatService.check()` → `MediaSource.readRange` → `ContainerProbe` → 判定 → 缓存 → UI。
- 预览：`prepared` → 计算计划 → 打开 frame 流 → `FrameExtractor.frame` → JPEG 缓存 → 回调 URI → 控件显示。
- 搜索：输入 → 防抖 → 读取各来源索引 → 过滤/排序 → 结果 → 点击设置队列 → 播放页。
- 队列：页面 `set` → 播放页 `next` → 重建播放管线。

## 7. 错误处理

| 场景 | 行为 |
|---|---|
| 探测读取超时/失败 | 返回 `unknown`，按原逻辑尝试；记录一次警告日志 |
| 容器/编码不支持且无插件 | 弹窗说明原因；「知道了」关闭；不创建播放器 |
| 音轨风险 | Toast 提示后播放 |
| 探测缓存文件损坏 | 忽略并使用空缓存，下次探测成功后再写 |
| 预览帧生成失败 | 跳过该帧；连续 3 次失败停止本次生成 |
| 预览缓存目录不可写 | 静默禁用预览，不影响播放 |
| 搜索结果来源读取失败 | 跳过该来源，不阻塞其他来源 |
| 队列为空/越界 | `next/jump` 返回 `undefined`，播放页停留当前状态 |
| 自动连播时目标不存在 | 停止连播并提示「无法播放下一项」 |
| 播放页退出时生成中 | 取消后续生成，已写文件保留 |

## 8. 存储与上限

| 项 | 值 |
|---|---|---|
| 兼容决策缓存 | `files/compat.json`，≤2000 条 |
| 预览缓存 | `cache/previews/`，≤200 MiB |
| 单条预览 | 60 帧 × 160×90 JPEG（质量 60） |
| 搜索上限 | 200 条/次 |
| 探测读取 | 头 512 KiB；MP4 尾 2 MiB；单次总预算 5 秒 |
| 预览生成 | 单帧复用 `FRAME_TIMEOUT_MS`；整条无固定总预算，可取消 |

## 9. 测试策略

### 9.1 本地单元测试（hypium）

- `ContainerProbe`：各容器魔数识别；MKV CodecID 解析；MP4 stsd 解析（H.264/AAC、HEVC/AC3）；未知字节 → unknown。
- `CompatService` 判定：容器/编码/音轨/`.mov` 升级/unknown 矩阵；缓存失效（size/mtime 变化）。
- `PreviewPlan`：短/长/零时长；索引映射边界。
- `MediaSort`：文件夹优先、自然序、时间/大小倒序、仅可播过滤。
- `SearchService`：大小写、多关键词、hidden/missing 排除、上限。
- `PlaybackQueue`：set 钳制、next 末尾、remove 当前/之前、jump 越界。

### 9.2 设备/集成验证

- 真实 SMB 文件探测与预览生成（平板 PCE-W30）。
- 播放页拖动预览、自动连播、队列跳转。
- `readRange` 与播放并发不互相干扰。

## 10. 里程碑

| 阶段 | 内容 | 预估 |
|---|---|---|
| M1 | 兼容层（类型、探测、判定、缓存、readRange、UI 接入、单测） | 1.5 天 |
| M2 | 预览层（计划、服务、控件、设置清理、单测） | 1.5 天 |
| M3 | 搜索/排序/队列（服务、页面、路由、播放页连播、单测） | 2 天 |
| M4 | 构建、单测、问题修复与文档更新 | 1 天 |

## 11. 风险

| 风险 | 缓解 |
|---|---|
| MP4/MKV 头部结构多样，探测误判 | 解析失败降级为 unknown；只用于放行/提示，不替代 AVPlayer 真实结果 |
| SMB 上探测增加一次往返 | 仅对不可播扩展名按需触发；结果持久化 |
| 预览生成抢占 SMB 带宽 | 串行 + 播放中让位 + 可取消 + 缓存 |
| 自动连播重建管线引入状态泄漏 | 复用现有重试释放路径；单飞标志防止重复触发 |
| ArkTS 对字节解析/数组的类型限制 | 全部使用 `Uint8Array` 与显式类型；纯函数便于单测 |
