# NXplayer 第二轮易用性增强 SPEC：播放器体验、片库首页、文件管理与设置中心

- 日期：2026-12-12
- 状态：已确认，按本 SPEC 实施
- 基线：`master`（53bdd17）
- 范围：TOP2（沉浸式全屏与方向）、TOP3（手势/加载反馈）、TOP6（文件与目录操作）、TOP7（来源管理闭环）、TOP8（首页聚合）、TOP9（时长与进度可视化）、TOP10（应用内自动扫描）、TOP11（队列持久化与收藏夹）、TOP14（倍速与双击跳转可配置）、TOP15（播放控件重做）、TOP16（视频信息面板）、TOP20（全局设置中心与深色主题）

## 1. 背景与目标

第一轮已经补齐「最近添加、封面、续播、MX 式手势、倍速/比例、进度条预览、搜索/排序、播放队列、兼容探测」。本轮不再扩展解码能力，而是解决日常使用中的易用性缺口：

1. 播放页没有真正的全屏与屏幕方向控制，手势调整时没有任何屏幕反馈；
2. 片库只能浏览，不能删除、重命名、多选，也不能显示时长与已看进度；
3. 首页只是来源列表，找不到「继续观看」，搜索还要求用户先手动打开「最近添加」完成扫描；
4. 队列重启即丢，没有收藏；倍速与双击跳转间隔不可配置；
5. 播放控件是文字与 emoji 拼装，缺少上一集/下一集、缓冲提示与视频信息；
6. 全局设置没有入口，也没有深色主题。

本轮结束后，用户应能在不依赖第三方文件管理器的情况下完成「找片 → 看片 → 管理片 → 下次接着看」的闭环。

## 2. 已对齐的决策

| 决策 | 结论 |
|---|---|
| 交付方式 | 12 项一次做完，最后统一跑自动化测试与真机走查，不逐项停顿 |
| 文件操作范围 | 本地来源与 SMB 都支持删除/重命名；本地来源需要读+写权限 |
| 自动扫描范围 | 应用内自动增量扫描，退到后台不扫描；播放中暂停扫描 |
| 播放列表形态 | 队列持久化 + 一个跨来源收藏夹，不做多个命名播放列表 |

## 3. 非目标

- 不实现字幕、音轨切换、音画同步、音量增强。
- 不实现系统「打开方式」、后台播放、AVSession、画中画、投屏。
- 不实现双指缩放、旋转/镜像、本机媒体库自动发现。
- 不引入 WebDAV/FTP/DLNA/HTTP 直链、FFmpeg 软解。
- 不改变 AVPlayer 播放内核与 SMB 传输架构。
- 不做多语言；界面文案仍为中文。
- 不做完整的全应用主题重构，只覆盖本轮涉及的主要页面与组件。

## 4. 功能需求与验收

### F1 沉浸式全屏与屏幕方向（TOP2）

**行为**

- 进入播放页：隐藏状态栏与导航栏，内容铺满窗口。
- 方向策略三选一：`auto`（跟随传感器）、`landscape`（自动旋转但锁定横屏）、`portrait`（自动旋转但锁定竖屏）。
- 控制栏提供方向按钮，点击循环三种策略并持久化到设置；当前策略用短提示显示。
- 离开播放页：恢复系统栏与 `AUTO_ROTATION`；横屏观看后回到列表页不残留横屏。
- 平板与手机行为一致；窗口 API 失败时记录日志并继续播放。

**验收**

- A1：进入播放页后状态栏/导航栏不可见，视频区域覆盖全屏。
- A2：方向按钮循环 `自动 → 锁横 → 锁竖`，重启应用后保持上次选择。
- A3：旋转设备时 `auto` 跟随，`landscape/portrait` 不跳出所选方向。
- A4：返回列表页后系统栏恢复，列表方向恢复自动。

### F2 手势与加载反馈（TOP3）

**行为**

- 横滑 seek：屏幕中央显示目标时间、相对偏移（如 `12:34  +00:15`）与快进/后退图标；松开后保持 600ms。
- 左半屏竖滑亮度、右半屏竖滑音量：显示图标与百分比（0–100%）。
- 双击：显示 `« 10s` 或 `10s »`（秒数取设置中的双击间隔）。
- 长按：显示 `2.0× 松开恢复`；松开/取消后恢复原倍速。
- 缓冲：播放器 `bufferingUpdate` 开始/结束时显示/隐藏中央加载圈；从 `prepared` 到首次 `playing` 之间也显示加载圈。
- 手势 OSD 不拦截触摸；控制栏隐藏时仍显示。

**验收**

- B1：任意手势进行中都能看到对应数值，停止后 600ms 内自动消失。
- B2：双击左右半屏分别后退/前进设置的秒数，并显示对应提示。
- B3：SMB 视频首次打开时出现加载圈；缓冲开始/结束能正确切换。
- B4：长按 2× 与恢复倍速在 OSD 上可见。

### F3 文件与目录操作（TOP6）

**行为**

- 浏览页网格/列表卡片支持长按菜单：播放、详情、重命名、删除、设为封面、加入收藏/取消收藏、加入播放队列、复制路径、分享（仅本地来源）。
- 浏览页支持多选：进入多选后点击卡片为选中/取消，底部提供「收藏」「删除」「退出多选」。
- 删除与重命名必须二次确认（重命名通过输入对话框完成，删除通过确认对话框）。
- 重命名校验：非空、不含 `/` 与 `\`、不是 `.`/`..`、长度 ≤ 255；扩展名变化时提示但允许。
- 写操作成功后：
  - 删除：清理历史、进度、收藏、最近索引、封面、缩略图、播放队列项；目录缓存失效。
  - 重命名：迁移历史、进度（键按文件大小重算）、收藏、最近索引、封面、队列项；旧缩略图删除并在下次显示时重建。
- 写操作失败：不修改任何缓存，显示可操作错误（权限、只读共享、文件不存在）。
- 本地来源选目录时申请读+写权限；老来源没有写权限时，来源设置提供「重新授权写入」，重新选择同一目录后升级权限。
- 所有 SMB 错误信息不得包含凭据或完整 `smb://` URL。

**验收**

- C1：本地与 SMB 文件均可重命名，重命名后列表、历史、收藏、队列中的名称/路径同步更新，续播位置不丢。
- C2：删除文件后该条目从列表、历史、收藏、最近添加、队列中消失，缩略图与封面被清理。
- C3：无写权限时删除/重命名失败且缓存不变，提示引导重新授权。
- C4：多选删除 N 个文件时只弹一次确认；部分失败时汇总成功/失败数量。
- C5：多选状态下单击不会进入播放；退出多选后恢复原行为。

### F4 来源管理闭环（TOP7）

**行为**

- 来源设置页可编辑：显示名称、SMB 账号、密码、域；提供「测试连接」与「保存」。
- 主机、端口、共享名、根路径为身份字段，修改会改变来源 ID；本轮只读展示，并提示「如需更换请删除后重新添加」。
- 支持启用/禁用切换（此前只有禁用，无法恢复）。
- 删除来源必须二次确认，并清理：媒体源缓存、SMB 会话、凭据、目录缓存、最近索引、封面、历史、收藏、队列、元数据缓存。
- 浏览页/播放页鉴权失败时，浏览页错误区提供「更新凭据」入口，直接打开该来源设置。
- 「添加来源」成功后立即触发一次该来源的扫描。
- 删除来源的清理逻辑抽成共享服务，`SourcesPage` 与 `SettingsPage` 不再各自实现一份。

**验收**

- D1：修改密码后保存并测试连接成功，旧密码不再生效。
- D2：禁用来源后首页显示「已禁用」，可再次启用并恢复浏览。
- D3：删除来源前出现确认；确认后所有关联数据被清理，来源重新添加时不会出现旧历史/封面。
- D4：鉴权失败可从浏览页错误区进入来源设置。

### F5 首页聚合（TOP8）

**行为**

- `SourcesPage` 升级为媒体库首页，自上而下：
  1. 顶部操作：搜索、收藏、历史、设置（齿轮）、添加；
  2. 「继续观看」横滑列表（最多 10 条）：封面/缩略图、名称、进度条、剩余时间；
  3. 「最近添加」前 8 条，带「查看全部」；
  4. 来源列表。
- 「继续观看」取历史中位置 ≥ 10 秒且距结尾 ≥ 30 秒的条目，按最近播放排序；点击后以该列表为队列续播。
- 无历史或来源时隐藏对应区块；完全没有来源时显示引导添加。
- 首页在 `onShown`、扫描完成、封面变化、库变更时刷新。
- 首页与历史页只读取缓存缩略图/封面，不主动连接 SMB 生成缩略图；未缓存时显示占位图。

**验收**

- E1：播放任意视频后回到首页，「继续观看」出现该条目并显示正确进度与剩余时间。
- E2：点击继续观看卡片可直接续播，播放队列为继续观看列表。
- E3：最近添加区块显示最新 8 条，「查看全部」进入最近添加页。
- E4：首页启动时不因 SMB 来源离线而卡顿或报错。

### F6 时长与观看进度可视化（TOP9）

**行为**

- 卡片（浏览、首页、最近、收藏）显示视频时长角标；时长未知时不显示。
- 已看条目显示底部细进度条与「已看 xx% / 剩 xx 分钟」；剩余 ≤ 30 秒或进度 ≥ 95% 视为已看完，显示「已看完」并不再出现在继续观看。
- 时长来源：缩略图探测结果写入 `MediaMetaStore`；最近添加与历史条目使用已有 `durationMs`。
- 浏览页加载列表时先读 `MediaMetaStore` 填充，缩略图探测完成后当前卡片即时更新。

**验收**

- F1：首次进入目录时未知时长不显示；缩略图生成后角标出现，无需刷新页面。
- F2：播放过的文件在列表中显示进度条；接近结尾的文件标记已看完。
- F3：首页继续观看不包含已看完条目。

### F7 应用内自动扫描（TOP10）

**行为**

- 新增 `ScanCoordinator`，接管原 `RecentAddedPage` 的扫描逻辑（baseline、增量、partial 重试、损坏索引重建）。
- 触发时机：应用启动、回到前台、添加来源、用户下拉刷新、用户在搜索页点击「立即扫描」。
- 扫描串行执行；同一时间只运行一个来源；已在运行时重复调用复用同一 Promise。
- 跳过策略：基线未完成且 2 分钟内重试过则跳过；基线完成后 10 分钟内不重复增量扫描；损坏索引强制重建。
- 播放中暂停扫描（在目录之间检查暂停标记），播放结束后自动恢复。
- 扫描状态通过 AppStorage 暴露：`scanRunning`、`scanCount`、`scanLabel`、`scanPartial`、`scanFailed`、`scanDoneToken`。
- 最近添加页与搜索页监听 `scanDoneToken` 自动刷新；搜索页在来源未扫描时提示并提供「立即扫描」，扫描中显示进度。
- 扫描在页面退出后继续，不再随 `aboutToDisappear` 取消。

**验收**

- G1：首次启动后无需打开最近添加页，搜索页也能搜到已扫描来源的文件。
- G2：扫描进行中离开最近添加页，返回后仍能看到最新结果。
- G3：播放中扫描暂停，退出播放后继续。
- G4：单个来源失败不影响其他来源，失败状态可见。

### F8 队列持久化与收藏夹（TOP11）

**行为**

- 播放队列写入 `files/queue.json`（items + currentIndex），应用重启后恢复；来源被删除时移除对应项。
- 队列面板支持：跳转、上移、下移、移除、清空（二次确认）；当前项高亮。
- 收藏夹为单一跨来源列表，写入 `files/favorites.json`；支持加入/取消收藏、去重、按加入时间倒序、上限 2000。
- 收藏入口：首页顶部、播放器「更多」、浏览页长按菜单、最近添加详情面板。
- 收藏页显示封面/缩略图、来源、进度；支持单条移除、全部播放（跳过不可播放文件）。
- 文件删除/重命名/来源删除时同步更新收藏与队列。

**验收**

- H1：设置队列后杀掉应用，重启进入播放器仍能看到队列与当前项。
- H2：队列可上移/下移/清空，当前播放项不因重排丢失。
- H3：收藏在两个不同来源的文件之间可用，重复收藏不产生重复项。
- H4：删除收藏文件后收藏页自动移除该条。

### F9 倍速与双击跳转可配置（TOP14）

**行为**

- 设置项：
  - 双击跳转间隔：5 / 10 / 20 / 30 秒；
  - 快进/快退按钮步长：5 / 10 / 15 / 30 秒；
  - 默认倍速：0.25–4.0；
  - 是否按片记忆倍速。
- 倍速菜单：0.5 / 0.75 / 1 / 1.25 / 1.5 / 2 / 3 / 4 + 「自定义」，自定义范围 0.25–4.0，步进 0.25。
- 按片记忆时，打开文件自动应用上次倍速；手动修改后立即持久化。
- 长按临时 2× 与松开恢复逻辑不变，并显示 OSD。
- 双击左右半屏使用配置的间隔；快进/快退按钮使用配置的步长，长按按钮连续累加（每 200ms 一步）。

**验收**

- I1：双击间隔改为 30 秒后，双击左右半屏跳转 30 秒。
- I2：快进步长改为 15 秒后，按钮与提示一致。
- I3：开启按片记忆后，A 片设为 1.5×，切到 B 片仍为默认倍速，回到 A 片恢复 1.5×。

### F10 播放控件重做（TOP15）

**行为**

- 用 SVG 图标替代文字/emoji 按钮：返回、锁定/解锁、播放/暂停、快退、快进、上一集、下一集、倍速、画面比例、方向、更多。
- 底部控制区分两层：
  1. 进度行：已播时间、进度条、总时长/剩余时间（点击切换）；
  2. 传输行：上一集、快退、播放/暂停、快进、下一集；
  3. 次级行（可与传输行合并）：锁定、倍速、比例、方向、更多。
- 进度条显示已缓冲区间；拖动时继续显示预览帧。
- 竖屏与横屏使用不同间距与按钮尺寸；平板横屏按钮更大、间距更宽。
- 自动隐藏时长取设置（2/4/6/8 秒）；暂停、锁定时不隐藏。
- 所有图标按钮提供无障碍文本。
- 「更多」菜单定位在右上角，不再使用固定百分比坐标；包含：视频信息、收藏/取消收藏、播放队列、下一集、从头播放、用当前画面作封面、回到封面帧、关闭。

**验收**

- J1：所有控制项可见且可点击，图标与动作一致；无文字挤压。
- J2：横屏/竖屏布局均不遮挡字幕区域（当前无字幕，保留底部安全区）。
- J3：下一集/上一集可直接操作，队列首尾时按钮禁用并给出提示。
- J4：更多菜单在窗口缩放后仍位于可视区域内。

### F11 视频信息面板（TOP16）

**行为**

- 入口：播放器「更多 → 视频信息」、浏览页长按「详情」、最近添加详情面板。
- 展示字段：文件名、来源、相对路径、容器、视频编码、音频编码、分辨率、帧率（可获取时）、码率（大小×8/时长，时长可用时）、时长、文件大小。
- 播放中可显示 `videoSizeChange` 的最新分辨率；未播放时使用元数据缓存或显示「未知」。
- 面板提供「复制路径」。
- 探测失败不阻塞打开面板，对应字段显示「未知」。

**验收**

- K1：mkv/h264+aac 文件显示容器、编码、分辨率、时长、大小与码率。
- K2：无法探测的文件面板仍可打开，字段显示「未知」。
- K3：SMB 路径只显示相对路径，不显示主机与凭据。

### F12 全局设置中心与深色主题（TOP20）

**行为**

- 新增全局设置页，入口：首页齿轮、播放器「更多 → 设置」。
- 设置分组：
  - 播放：双击间隔、快进步长、默认倍速、按片记忆、自动连播、控件自动隐藏、默认方向；
  - 外观：主题（跟随系统/浅色/深色）；
  - 存储：缩略图/预览缓存大小与清理、默认封面时间；
  - 关于：版本。
- 主题：
  - 跟随系统时监听配置变化；
  - 浅色/深色立即生效并持久化；
  - 播放器保持深色；
  - 覆盖首页、浏览、最近、搜索、历史、收藏、设置、来源编辑、封面选择、详情/文件菜单、视频信息。
- 浏览页排序、网格/列表、仅可播三个偏好持久化；下次进入目录保持。
- 原来源设置页移除缓存与封面时间，只保留来源级设置。

**验收**

- L1：系统切到深色时，首页/浏览/设置等页面同步变深色；强制浅色时不被系统覆盖。
- L2：重启应用后主题、排序、视图、播放器偏好保持。
- L3：缓存清理与默认封面时间在全局设置中可用，来源设置中不再重复出现。
- L4：无来源时也能进入全局设置。

## 5. 架构与模块

### 5.1 新增服务

| 模块 | 位置 | 职责 |
|---|---|---|
| `ScanCoordinator` | `service/library/ScanCoordinator.ets` | 全局扫描调度、状态广播、播放暂停 |
| `ScanPolicy` | `service/library/ScanPolicy.ets` | 纯函数：是否应扫描 |
| `MediaMetaStore` | `service/library/MediaMetaStore.ets` | 时长/分辨率缓存 |
| `FavoritesStore` | `service/library/FavoritesStore.ets` | 收藏夹持久化 |
| `PlaybackPrefsStore` | `service/play/PlaybackPrefsStore.ets` | 按片倍速 |
| `QueueStore` | `service/play/QueueStore.ets` | 队列快照持久化 |
| `LibraryMutations` | `service/library/LibraryMutations.ets` | 删除/重命名/删除来源的缓存迁移与清理 |
| `SourceRemovalService` | 合并进 `LibraryMutations` | 统一来源删除清理 |
| `PlayerWindowService` | `service/play/PlayerWindowService.ets` | 全屏、系统栏、方向 |
| `ThemeService` / `AppTheme` | `service/theme/` | 主题解析与应用 |
| `WatchProgress` | `utils/WatchProgress.ets` | 进度比例、已看完判定 |
| `MediaKeys` | `common/MediaKeys.ets` | `<sourceId><NUL><path>` 键 |
| `SmbProbe` | `service/smb/SmbProbe.ets` | 测试 SMB 连接（不干扰现场会话） |

### 5.2 新增页面与组件

| 模块 | 位置 |
|---|---|
| 全局设置页 | `pages/GlobalSettingsPage.ets` |
| 收藏页 | `pages/FavoritesPage.ets` |
| 手势/缓冲浮层 | `components/PlayerOsd.ets` |
| 视频信息面板 | `components/MediaInfoSheet.ets` |
| 文件操作菜单 | `components/FileActionsSheet.ets` |
| 重命名对话框 | `components/RenameDialog.ets` |
| 倍速自定义对话框 | `components/SpeedDialog.ets` |
| 图标资源 | `resources/base/media/ic_*.svg` |

### 5.3 改动模块

- `common/AppContext.ets`：装配新增服务；初始化队列、收藏、元数据、扫描协调器。
- `common/NavigationRoutes.ets`：新增 `FAVORITES`、`SETTINGS_GENERAL`。
- `pages/Index.ets`：注册新路由；根页面仍为 `SourcesPage`。
- `pages/SourcesPage.ets`：首页聚合、来源删除确认、入口调整。
- `pages/BrowsePage.ets`：多选、长按、进度/时长、偏好持久化。
- `pages/HistoryPage.ets`：缩略图、进度条、剩余时间、清空。
- `pages/RecentAddedPage.ets`：改用 `ScanCoordinator`，移除本地扫描状态机。
- `pages/SearchPage.ets`：扫描触发与状态提示。
- `pages/PlayerPage.ets`：全屏/方向、OSD、缓冲、倍速偏好、队列重排、信息/收藏入口。
- `components/PlayerControls.ets`：整体重写。
- `pages/SettingsPage.ets`：凭据编辑、测试连接、启用/禁用、删除确认、重新授权。
- `service/media/MediaSource.ets` + `LocalSource` / `SmbSource`：`canWrite/remove/rename`。
- `service/smb/SmbClient.ets` + `Libsmb2Adapter` / `HybridSmbAdapter`：`remove/rename`。
- `service/play/PlaybackQueue.ets`：快照、恢复、重排、按来源/路径清理。
- `service/play/PlayerEngine.ets`：缓冲事件、视频尺寸、completed 重播。
- `service/play/HistoryStore.ets`：`clear`、改名迁移。
- `service/thumb/ThumbnailService.ets`：元数据回调、缓存路径查询、删除单条。
- `service/media/FrameExtractor.ets`：`probe()` 返回时长/宽高。
- `service/thumb/CoverService.ets`：键迁移、删除单条。
- `service/library/AppSettings.ets`：新增设置字段与校验。
- `service/library/SourceStore.ets`：无需改 schema，补充更新方法复用。
- `entryability/EntryAbility.ets`：前台扫描触发、主题应用、系统颜色模式监听。
- `entry/src/main/module.json5`：不需要新增权限；本地写权限属于 URI 持久授权。

## 6. 数据模型

### 6.1 AppSettings（`files/settings.json`）

```ts
interface AppSettingsData {
  coverFrameSeconds: number;        // 0..3600, 默认 10
  themeMode: 'system' | 'light' | 'dark'; // 默认 system
  browseSortMode: 'name' | 'mtime' | 'size'; // 默认 name
  browseGridView: boolean;          // 默认 true
  browseOnlyPlayable: boolean;      // 默认 false
  doubleTapSeekMs: number;          // 5/10/20/30 秒，默认 10000
  seekStepMs: number;               // 5/10/15/30 秒，默认 10000
  defaultSpeed: number;             // 0.25..4，默认 1
  rememberSpeed: boolean;           // 默认 false
  autoPlayNext: boolean;            // 默认 true
  autoHideControlsMs: number;       // 2000/4000/6000/8000，默认 3000
  playerOrientation: 'auto' | 'landscape' | 'portrait'; // 默认 auto
}
```

兼容性：缺失字段取默认值；非法值按白名单/范围回退；旧文件只含 `coverFrameSeconds` 时其余字段默认。

### 6.2 MediaMeta（`files/media-meta.json`）

```ts
interface MediaMeta {
  durationMs: number;
  width?: number;
  height?: number;
  updatedAt: number;
}
```

- 键：`<sourceId><NUL><path><NUL><size>`。
- 上限 5000 条，超出按写入顺序淘汰。
- 由缩略图探测写入；文件大小变化时键自然失效。

### 6.3 FavoriteEntry（`files/favorites.json`）

```ts
interface FavoriteEntry {
  sourceId: string;
  path: string;
  name: string;
  size: number;
  addedAt: number;
}
```

- 键：`<sourceId><NUL><path>`；上限 2000；按 `addedAt` 倒序读取。

### 6.4 队列快照（`files/queue.json`）

```ts
interface QueueSnapshot {
  items: QueueItem[]; // sourceId/path/name/size
  index: number;
}
```

- 载入时过滤来源已不存在的项，索引夹取；空队列时 index=-1。
- 变更后 500ms 防抖写入。

### 6.5 PlaybackPref（`files/playback-prefs.json`）

```ts
interface PlaybackPref {
  speed: number; // 0.25..4
  updatedAt: number;
}
```

- 键：`<sourceId><NUL><path>`；上限 2000。

### 6.6 扫描状态（AppStorage）

| 键 | 类型 | 含义 |
|---|---|---|
| `scanRunning` | boolean | 是否有扫描在跑 |
| `scanCount` | number | 当前来源已发现文件数 |
| `scanLabel` | string | 当前来源显示名 |
| `scanPartial` | boolean | 本次是否有超时/截断 |
| `scanFailed` | boolean | 是否有来源根目录失败 |
| `scanDoneToken` | number | 每轮扫描完成递增，页面据此刷新 |

## 7. 关键流程

### 7.1 删除文件

1. 用户确认 → `MediaSource.remove(path)`。
2. 成功后 `LibraryMutations.onRemoved(sourceId, item)`：
   - 历史删除并保存；
   - 进度键（`sha1(sourceId,path,size)`）删除并保存；
   - 收藏删除并保存；
   - 最近索引过滤该键并保存；
   - 封面删除（文件 + 元数据）；
   - 缩略图缓存删除；
   - 队列删除该项；
   - 目录缓存失效；
   - 递增 `libraryRefreshToken`、`coverRefreshToken`。
3. 页面显示结果；任一步骤失败只记录日志，不影响文件已删除的事实。

### 7.2 重命名文件

1. 用户输入新名称 → 校验 → `MediaSource.rename(path, newName)`。
2. 成功后 `LibraryMutations.onRenamed(sourceId, oldItem, newPath)`：
   - 历史：删除旧键，按新路径写回；
   - 进度：旧键取值后写入新键；
   - 收藏：路径/名称更新；
   - 最近索引：条目 key/path/name 更新；
   - 封面：`CoverService.moveKey`；
   - 缩略图：删除旧缓存；
   - 队列：更新项；
   - 目录缓存失效并广播刷新。
3. 新名称与旧名称相同则直接返回。

### 7.3 自动扫描

1. `EntryAbility.onForeground`、首页出现、添加来源、搜索页点击「立即扫描」调用 `ensureScanned(force)`。
2. 协调器按启用来源顺序执行；每个来源先判断 `ScanPolicy.shouldScan`。
3. 扫描中每个目录之间检查 `playbackActive` 与取消标记；播放中暂停。
4. 完成后写索引与来源的 `lastScanAt/baselineDone/baselineAt`，递增 `scanDoneToken`。

## 8. 错误处理

| 场景 | 行为 |
|---|---|
| 本地写权限缺失 | 不执行写操作，提示「需要写入权限」，来源设置提供重新授权 |
| SMB 只读共享/ACL 拒绝 | 显示「服务器拒绝写入」，不清理缓存 |
| 重命名目标已存在 | 显示「同名文件已存在」，不改本地状态 |
| 扫描单源根目录失败 | 标记该来源失败，继续其他来源；保留旧索引 |
| 扫描超时/截断 | 标记 partial，不清理未见条目，不标记基线完成 |
| 元数据探测失败 | 信息面板显示「未知」，卡片不显示时长 |
| 全屏/方向/主题 API 失败 | 记录日志并降级，不阻断播放 |
| 队列/收藏文件损坏 | 读取失败按空处理，原文件备份为 `.bak` |
| 缩略图生成失败 | 卡片保持占位图，不影响列表 |

## 9. 测试计划

### 9.1 本地单元测试（`entry/src/test`）

- `AppSettings`：默认值、旧文件兼容、非法值回退、新字段持久化。
- `ScanPolicy`：基线/增量/partial/强制四种分支。
- `PlaybackQueue`：快照序列化/恢复、重排索引、按路径移除。
- `FavoritesStore`：去重、删除、按来源清理、排序。
- `WatchProgress`：比例、剩余时间、已看完边界（30 秒/95%）。
- `MediaMetaStore`：读写、大小键失效、容量淘汰。
- `MediaKeys` / 迁移键：历史键、封面键、进度键计算。
- `SpeedPresets`：自定义倍速校验与格式化。
- `ThemeResolve`：system/light/dark 与系统颜色模式映射。

### 9.2 设备测试（`entry/src/ohosTest`）

- `LocalFileOps`：在沙箱目录创建文件，`LocalSource.rename/remove` 成功；重命名后 `stat` 返回新路径。
- 现有 14 条套件回归。

### 9.3 真机走查

- 构建 HAP → 安装到平板/手机 → 按 F1–F12 验收项逐条走查并截图。
- 至少覆盖：本地来源、SMB 来源、横竖屏切换、播放中扫描暂停、删除/重命名、收藏/队列重启恢复、深浅主题切换。

## 10. 实施顺序

1. 基础设施：AppSettings、MediaKeys、WatchProgress、MediaMetaStore、FavoritesStore、QueueStore、PlaybackPrefsStore、ScanPolicy、Theme。
2. 扫描与写操作：ScanCoordinator、ScanToken 暂停、MediaSource/SmbClient 写操作、LibraryMutations、CoverService 迁移、ThumbnailService 元数据/删除。
3. 播放器：PlayerWindowService、PlayerEngine 缓冲/尺寸、PlayerOsd、PlayerControls、信息面板、倍速/双击设置、队列重排。
4. 片库页面：首页、浏览多选/长按、历史、收藏、搜索、最近添加接入扫描。
5. 设置与来源：全局设置、来源设置闭环、主题接入页面。
6. 测试与真机走查。

## 11. 风险与缓解

| 风险 | 缓解 |
|---|---|
| `bufferingUpdate` / `videoSizeChange` 在目标 API 行为不一致 | 编译期验证；不可用时退回 prepared→playing 加载态与「未知」分辨率 |
| 老本地来源无法升级写权限 | 提供重新授权入口；失败时明确提示 |
| 本地 `fs` 对 DocumentViewPicker URI 的写操作受限 | 先持久化读+写权限；失败降级为只读并提示 |
| SMB 写操作受服务器配置限制 | 明确错误提示，不影响其他来源 |
| 主题改造面广导致回归 | 限定页面范围；色板集中定义；播放器不动 |
| 扫描与播放抢 SMB 带宽 | 播放中暂停扫描；串行扫描 |
| 队列文件过大 | 上限 20000 项；载入时过滤无效来源 |

## 12. 验收口径

- 12 项功能按第 4 节验收项全部通过。
- 本地单元测试全绿；设备测试全绿。
- 真机走查无阻断问题；性能上首页冷启动不因扫描/缩略图阻塞。
- 代码不引入新权限；不修改 SMB 传输架构；不删除既有数据格式。
