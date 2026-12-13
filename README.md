# NXplayer

> 鸿蒙（HarmonyOS 6.1 / 7）上的本地与 SMB/NAS 视频播放器，补齐「跨目录最近添加」与「指定第 x 秒画面作封面」两项能力。

**架构一句话**：ArkUI 页面 + `AppContext` 服务层（来源/片库/最近添加、SMB 双适配器、本地 HTTP Range 代理、抽帧与封面、播放进度），
播放使用系统 `AVPlayer` + `XComponent` Surface，SMB 随机读在 TaskPool worker 中执行。

## 功能

- 本地目录与 SMB 共享来源，目录浏览、自然排序、视频过滤；
- SMB 局域网 mDNS 发现、共享列表多选添加、domain 账号、断网自动重连并续播；
- 跨来源「最近添加」聚合页，按天分组，7 天内新增带 NEW，下拉刷新，离线读缓存；`LazyForEach` 虚拟化渲染，3000+ 条目首屏不再全量建卡；
- 首页聚合「继续观看 + 最近添加 + 来源」，应用内自动增量扫描（播放中暂停），搜索不再依赖手动扫描；
- 搜索支持全拼/首字母/子序列、类型/时长/日期/来源筛选、搜索历史与当前文件夹内搜索；
- 播放进度记忆与续播，MXPlayer 式手势（双击、滑动、长按、锁屏）并带时间/亮度/音量 OSD，
  双击中间暂停/继续、左右双击按设置步长 seek，右半屏上下滑调系统媒体音量（0–100%），
  沉浸式全屏与自动/锁横/锁竖方向，缓冲加载提示；
- 倍速（0.25–4×、按片记忆）、比例与方向菜单就近弹出，菜单打开时暂停控制条自动隐藏；
  可配置双击间隔与快进/快退步长、自动隐藏时长；
- 播放控件图标化，支持上一集/下一集、剩余时间、播放队列重排与持久化；
- 章节面板（MKV/MP4 chpl）、时间码跳转、逐帧、当前帧截图与 3 秒/5fps GIF（通过系统文件保存对话框选择位置）；
- 「用当前画面作封面」与片库内拖动取帧作封面，预览一致，可恢复默认封面；
- 容器/编码探测与兼容判定：AVI/RMVB/WMV3/FLV(H.264)/WebM/MPEG-PS/3GP 等按内容尝试播放，按实际编码给出提示；
- 进度条拖动缩略图预览（每段视频 60 帧，粗粒度全片 + 拖动位置优先，磁盘缓存，可取消）；
- 跨来源搜索、浏览页排序/筛选（偏好持久化）、收藏夹与自动连播；
- 文件管理：长按菜单与多选，支持本地/SMB 删除、重命名、分享（本地）、设为封面、加入收藏/队列；
- 视频信息面板（容器/编码/分辨率/时长/码率/大小）与全局设置中心；
- 深浅主题（跟随系统/浅色/深色），手机/平板自适应布局（1/2/3 列按断点切换）；
- 错误状态：来源连接失败标红不阻塞、单目录扫描失败继续、损坏索引自动降级。

## 兼容性

| 项 | 值 |
|---|---|
| 目标 SDK | API 26（`targetSdkVersion 26.0.1`，HarmonyOS 7） |
| 最低系统 | HarmonyOS 6.1 / API 24（`compatibleSdkVersion 6.1.1(24)`） |
| 设备类型 | phone / tablet，仅 arm64 真机（SMB 原生库无模拟器版本） |
| 构建环境 | DevEco Studio 26.0.1.450 + HarmonyOS SDK 26 |

## 快速开始

**构建前置**：本仓库不包含第三方 SMB 原生库 HAR（`.gitignore` 排除了 `*.har`）。

1. 下载并校验：
   - `https://github.com/isaced/libsmb2-ohos/releases/download/v0.2.0/libsmb2-ohos.har`
   - `https://github.com/isaced/libsmb2-ohos/releases/download/v0.2.0/SHA256SUMS`
   校验通过后放到 `entry/libs/libsmb2-ohos.har`。
2. 在 DevEco Terminal 安装依赖（会同时安装 `@ohos/libsmbclient`）：

   ```bash
   ohpm install
   ```

构建签名 HAP（使用 DevEco 自带 Node/JBR/hvigor）：

```bash
export PATH="/c/Program Files/Huawei/DevEco Studio/tools/node:/c/Program Files/Huawei/DevEco Studio/jbr/bin:$PATH"
export DEVECO_SDK_HOME="C:/Program Files/Huawei/DevEco Studio/sdk"
"/c/Program Files/Huawei/DevEco Studio/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon
```

安装到已授权设备：

```bash
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
```

首次在新设备上安装、自动签名、UDID 登记、证书年度更新与常见错误码，见 [安装与签名](docs/安装与签名.md)。

本地单元测试：

```bash
export PATH="/c/Program Files/Huawei/DevEco Studio/tools/node:/c/Program Files/Huawei/DevEco Studio/jbr/bin:$PATH"
export DEVECO_SDK_HOME="C:/Program Files/Huawei/DevEco Studio/sdk"
"/c/Program Files/Huawei/DevEco Studio/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default -p product=default test --no-daemon
```

设备集成测试（构建 `entry@ohosTest` 后执行，保持屏幕解锁）：

```bash
hdc shell aa test -b com.nxplayer.app -m entry_test -s unittest OpenHarmonyTestRunner -s timeout 300000
```

## 文档

| 文档 | 内容 |
|---|---|
| [设计 SPEC](docs/superpowers/specs/2026-12-12-nxplayer-design.md) | 需求、验收标准、技术选型、数据模型、错误处理与里程碑 |
| [实施计划](docs/superpowers/plans/2026-12-12-nxplayer-v1.md) | 20 个任务的实现步骤、接口与测试要求 |
| [视觉识别重构](docs/superpowers/specs/2026-12-13-nxplayer-visual-identity-design.md) | 图标规范（石墨 + 电光青）、配色 token、对比度与用色规则 |
| [安装与签名](docs/安装与签名.md) | 自动签名、新设备 UDID、构建/安装/测试命令、纯净模式、错误码 |
| [验收记录](docs/验收记录.md) | SPEC 10.3 的 12 条用例、自动化/设备测试证据、偏差与已知限制 |
| [SMB 选型记录](docs/spike/smb-selection.md) | libsmb2 + libsmbclient 混合方案的实测与指标 |
| [鸿蒙开发环境搭建](docs/鸿蒙开发环境搭建.md) | 环境安装历史笔记（实际路径以《安装与签名》为准） |
| [流心播放器改造方案](docs/流心播放器改造方案.md) | 立项前的背景分析与两条实现路线 |

## 工程结构

| 层 | 位置 | 职责 |
|---|---|---|
| 页面 | `entry/src/main/ets/pages/` | `Index` 导航容器、浏览、最近添加、播放、来源、设置、SMB 调试页 |
| 组件 | `entry/src/main/ets/components/` | 视频卡片、播放控件、取帧弹窗、详情面板、来源编辑 |
| 媒体源 | `entry/src/main/ets/service/media/` | `MediaSource` 抽象、本地/SMB 实现、抽帧 |
| SMB | `entry/src/main/ets/service/smb/` | `SmbClient` 接口、libsmb2 元数据 + libsmbclient TaskPool 随机读、工厂与会话管理 |
| HTTP 代理 | `entry/src/main/ets/service/http/` | Range 解析、8 MiB 预读窗口、本地流式代理 |
| 片库 | `entry/src/main/ets/service/library/` | 来源与凭据、目录缓存、最近添加索引与递归扫描 |
| 播放 | `entry/src/main/ets/service/play/` | `PlayerEngine`（AVPlayer + Surface）、进度记忆、音量/亮度 |
| 缩略图/封面 | `entry/src/main/ets/service/thumb/` | 缩略图管线、版本化封面文件 |
| 公共 | `entry/src/main/ets/common/`、`utils/`、`model/` | 服务定位、常量、导航参数、类型与纯工具 |

## 已知限制

- **格式**：可尝试播放 mp4 / m4v / mkv / ts / m2ts / mov / avi / rmvb / rm / wmv / asf / webm / flv / mpg / mpeg / vob / 3gp / 3g2 / f4v；实际能力依赖设备。仅 WMV1/WMV2、VC-1 Advanced(WVC1)、DivX 3、FLV1 等少数老编码可能只有声音或无画面，EAC3 可能无声。无 HLS/直播。
- **软解**：已移除整容器拦截，按真实容器/编码探测提示；未集成 FFmpeg，少数老编码仍依赖设备解码能力。
- **SMB RMVB**：SMB 上的 RM/RMVB 可能在播放中报 `DEM_PARSE_ERR`，目前会提示先复制到本地。
- **预览**：进度条预览缓存上限 200 MiB，清理「缩略图/预览缓存」会一并删除；生成中退出会保留已生成帧。
- **SMB 发现**：mDNS 只覆盖主动广播 `_smb._tcp` 的设备；未广播的服务器需手动输入。
- **搜索**：拼音依赖系统转写能力，不支持时降级为子串/子序列/首字母；只覆盖已完成扫描的来源。
- **章节**：仅解析 MKV EBML 与 MP4 `chpl`；其他容器显示「无章节」。
- **截图/GIF**：GIF 固定 3 秒、5fps、宽度上限 320；保存通过系统文件保存对话框选择位置，不直接写入相册、不申请相册写权限。
- **字幕**：不支持内封轨与外挂字幕。
- **网络源**：仅 SMB，不支持 WebDAV / NFS / DLNA 与投屏。
- **文件操作**：本地来源需在「来源设置」中重新授权写入；SMB 写操作受服务器共享权限/ACL 限制。
- **视频信息**：个别 SMB 文件在播放中探测不到容器/编码时显示「未知」，分辨率/时长/码率/大小仍可用。
- **主题**：覆盖首页、浏览、最近、搜索、历史、收藏、设置与主要弹窗；播放器保持深色。
- **分发许可**：`@ohos/libsmbclient` 内含 Samba `libsmbclient`（GPLv3）二进制，对外分发前须完成许可证合规确认。
- **平台**：仅 arm64 真机；仅应用内扫描，无后台扫描、后台播放、画中画；不上架应用市场。
- **测试状态**：本地单元测试 146/146 通过；2026-12-13 在 HOP-AL10（API 26）用真实 Surface 跑了 41 个格式样本；PCE-W30（API 24）已验证系统媒体音量 0–100% 与 2 小时视频预览 60/60。第三轮已真机走查 mDNS 发现、拼音搜索、筛选、时间码、逐帧、章节面板、截图保存对话框、GIF 完整生成与保存框；多共享列表、断网续播与带真实章节的样本仍待补充验证，详见 [验收记录](docs/验收记录.md)。
- **签名**：调试证书约 1 年有效，到期前需重新自动签名并覆盖安装。
