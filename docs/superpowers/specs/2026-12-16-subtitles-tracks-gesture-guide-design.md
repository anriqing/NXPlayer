# NXPlayer SPEC：外挂字幕、多音轨/字幕轨与手势引导

- 日期：2026-12-16
- 状态：待确认
- 基线：`master`（7965165）
- 范围：外挂字幕（SRT/ASS/SSA/VTT、同目录自动匹配、样式与偏移、选择与持久化）、多音轨与内封字幕轨切换、播放页手势引导与功能入口重排
- 关联文档：[设计 SPEC](2026-12-12-nxplayer-design.md)、[播放页双击与设置布局改进](2026-12-13-player-controls-design.md)、[验收记录](../../验收记录.md)

## 1. 背景与目标

NXPlayer 已具备本地/SMB 播放、手势、倍速、章节、逐帧、截图、队列、搜索与设置等能力，但与 MX Player 相比仍缺两项最影响日常观影的播放能力：**字幕**与**多音轨/字幕轨切换**；同时播放页关键功能入口分散在「更多」菜单里，手势也只能靠用户摸索。

本次目标：

1. 支持外挂字幕：自动发现视频同目录同名字幕，支持 SRT / ASS / SSA / VTT，UTF-8 / UTF-16 / GBK 编码自动识别，自绘字幕覆盖层，支持字号、颜色、描边、背景、边距与时间偏移。
2. 支持多音轨与内封字幕轨：通过 AVPlayer 轨道接口枚举并切换，显示轨道语言/名称/编码；内封字幕轨可开关。
3. 首次播放给出可重看的手势引导；播放页把「字幕」「音轨」提升为一等入口，整理「更多」菜单分组，设置页补充字幕与引导项。

成功标准：NAS 剧集同目录放入同名 `.srt` 后打开视频即可直接显示中文字幕；多音轨 MKV/MP4 能切换音轨；第一次进播放页能看懂全部手势；已看过的用户不再被打扰。

## 2. 非目标

- 不集成 FFmpeg / libass，不做内嵌字幕完整 ASS 特效排版（位置、动画、矢量绘制）。
- 不支持 SMI、VobSub、PGS 等位图/老式字幕格式；不做在线字幕搜索与下载。
- 不做音频延迟/音画同步调节、不做音频软解（EAC3 无声仍按现有兼容提示处理）。
- 不实现后台播放、画中画、外部「打开方式」接收（后续迭代）。
- 不重做播放页整体视觉风格；播放页保持深色。

## 3. 方案选型

### 3.1 字幕加载与渲染

| 方案 | 说明 | 取舍 |
|---|---|---|
| A. 完全走 AVPlayer 字幕链 | `addSubtitleFromFd/Url` + `on('subtitleUpdate')` 拿文本或让系统渲染 | 代码少；但此前真机实测 `addSubtitleFromFd` 成功后未收到 `subtitleUpdate`，行为不可控，且无法做字号/偏移/样式控制，SRT 编码支持有限 |
| B. 外挂自解析自渲染 + 内封走 AVPlayer 选轨 | ArkTS 读取字幕文件字节并解析为 cue 列表，ArkUI 覆盖层渲染；内封轨用 `getTrackDescription` / `selectTrack` | 外挂 100% 可控，支持样式/偏移/双语；内封行为依赖系统，需要真机探测后决定是否叠加自绘 |
| C. 集成 libass / FFmpeg | 完整 ASS 渲染 | 包体与工程成本远超本次范围，否决 |

**采用 B。** 外挂字幕不依赖 AVPlayer 字幕接口，避免已知回调不可靠问题；内封字幕轨作为「轨道切换」能力接入，启动前先做一次真机探测（见 11 节），若系统通过 `subtitleUpdate` 回调文本则复用同一覆盖层，若系统直接画进画面则走系统渲染并对内封轨隐藏偏移/样式控制并给出说明。

### 3.2 手势引导形态

- 独立新手页（多页滑动）：打扰大、跳转成本高，否决。
- **单张半透明覆盖卡片**（推荐）：进播放页首次成功起播后覆盖在画面上，列出全部手势与作用，点「知道了」关闭；「更多」菜单与设置页可重复打开。

### 3.3 入口重排

- 全部收进「更多」：入口更深，否决。
- **底栏次级操作条常驻「字幕」「音轨」**，保留「倍速」「比例」「方向」就近菜单；「更多」按分组整理工具项（推荐）。底栏横向可滚动，避免窄屏挤压。

## 4. 功能 A：外挂字幕

### A1 字幕发现与匹配

- 支持扩展名：`srt`、`ass`、`ssa`、`vtt`（不区分大小写）。
- 来源：仅在视频所在目录查找，不递归。
- 匹配规则（`utils/SubtitleMatch.ets`，纯函数可单测）：
  - 视频基名 = 去掉最后一个扩展名后的文件名。
  - 精确匹配：字幕基名与视频基名完全一致（忽略大小写）。
  - 前缀匹配：字幕基名以 `<视频基名>.`、`<视频基名>_`、`<视频基名>-` 或 `<视频基名> ` 开头，且剩余部分只用于语言/版本标注（如 `.zh.srt`、`.chs.ass`、`_eng.vtt`）。
  - 排序：精确匹配优先；其次语言标注含中文标签（`zh`、`chs`、`cht`、`chi`、`sc`、`tc`、`gb`、`简体`、`繁体`、`中字`）的候选；其余按自然序。
  - 自动加载：设置 `autoLoadSubtitle` 为真（默认）时，取候选列表第一项；若当前视频在 `SubtitlePrefsStore` 中已有显式设置（含「关闭」），以持久化设置为准，不再自动覆盖。
- 目录列举接口：`MediaSource` 新增 `listSubtitleFiles(dirPath: string): Promise<string[]>`，返回该目录下字幕文件名（有序、纯文件名）。
  - `LocalSource`：`fs.listFileSync` 读目录后按扩展名过滤。
  - `SmbSource`：复用 `SmbClient.list(dirPath)`，过滤非目录与字幕扩展名。

### A2 读取、编码识别与解析

- 读取：通过现有 `MediaSource.readRange(subtitlePath, 0, len)` 读取字节（本地与 SMB 通用，SMB 走已有随机读/TaskPool 路径）；先用 `stat` 校验，超过 `Limits.SUBTITLE_MAX_BYTES = 2 MiB` 拒绝并提示「字幕文件过大或无法读取」。
- 编码识别（`utils/SubtitleParser.ets` 的 `decodeSubtitle(bytes)`）：
  1. BOM：`EF BB BF` → UTF-8；`FF FE` → UTF-16LE；`FE FF` → UTF-16BE。
  2. 无 BOM 先用 `util.TextDecoder.create('utf-8', { fatal: true })` 严格解码，成功即 UTF-8。
  3. 失败回退 `gb18030`（覆盖 GBK/GB2312）；再失败提示「无法识别字幕编码」。
- 解析格式（输出 `SubtitleCue[]`，按 `startMs` 升序）：
  - **SRT**：`序号 → 时间行 HH:MM:SS,mmm --> HH:MM:SS,mmm → 多行文本`；兼容 `.` 毫秒分隔与缺省序号；去除 `<i>/<b>/<u>/<font ...>` 标签保留文字。
  - **WebVTT**：忽略 `WEBVTT` 头、`NOTE` 块、cue 标识与时间行后的位置设置；时间支持 `HH:MM:SS.mmm` 与 `MM:SS.mmm`。
  - **ASS/SSA**：定位 `[Events]` 的 `Format:` 字段顺序，解析 `Dialogue:` 行（按字段数切分，最后一个字段保留逗号）；`H:MM:SS.cc` 时间；文本处理：删除 `{...}` 覆盖标签，`\N`/`\n` → 换行，`\h` → 空格。忽略样式表与绘图命令。
  - 容错：无法解析的条目跳过；整体无有效 cue 时返回空并提示「未能解析字幕」；不抛出未捕获异常。
- 文本查询：`activeCuesAt(cues, timeMs)` 二分查找起点并收集所有 `startMs <= t < endMs` 的 cue（支持双语重叠行，最多合并 4 条，超出截断），用 `\n` 连接。

### A3 字幕渲染与计时

- 新组件 `components/SubtitleOverlay.ets`：只读展示，不拦截触摸（`HitTestBehavior.None`）。
- 渲染输入：当前字幕文本 + 样式设置（4.4）+ `controlsVisible`/`locked` 状态。
- 文本样式：
  - 字号：`small=16vp / medium=20vp / large=26vp / xlarge=32vp`，默认 `medium`；支持换行与居中，最大宽度 90%，自动多行。
  - 颜色：`white` / `yellow`（`#FFFFFFFF` / `#FFFFE066`）。
  - 描边：开启时黑色阴影（`textShadow` 偏移 0/1、半径 2、`#E6000000`）。
  - 背景：`none` / `translucent`（`#80000000` 圆角 4 padding 4×2）/ `black`（`#CC000000`）。
  - 底部边距：`low/medium/high = 40/88/136vp`（对应设置文案「标准/较高/高」）；控件条可见且未锁屏时底线至少抬到 `180vp`，避免与控件重叠；锁屏或控件隐藏时回到用户边距。
- 计时：
  - 字幕激活且播放中时，播放页维护 `subtitleTimer`，每 **100ms** 取 `engine.position()`，计算当前文本；仅当文本变化时更新 `@State subtitleText`，避免无谓重绘。
  - 暂停时保留当前帧文本；seek/拖动结束后立即按 `positionMs` 重算；拖动进度条（`isDragging`）期间隐藏字幕，松手后恢复。
  - 页面销毁、切换视频、切换到「关闭」时清理 `subtitleTimer`。
- 文本渲染只显示单行/多行文本；ASS 的复杂定位与特效按 2 节限制处理。

### A4 字幕样式与偏移设置

- 全局样式写入 `AppSettings`（`files/settings.json`，旧字段缺失自动回退默认）：
  - `subtitleFontScale`: `small | medium | large | xlarge`，默认 `medium`
  - `subtitleColor`: `white | yellow`，默认 `white`
  - `subtitleOutline`: boolean，默认 `true`
  - `subtitleBackground`: `none | translucent | black`，默认 `translucent`
  - `subtitleBottomGap`: `low | medium | high`，默认 `medium`
  - `autoLoadSubtitle`: boolean，默认 `true`
- 时间偏移：**按视频持久化**（`offsetMs`，范围 ±60000，步进 500ms），在字幕面板中操作：`−0.5s` / 归零 / `+0.5s`；实际查询时间 = `positionMs - offsetMs`（正偏移表示字幕延后出现）。
- 持久化：新增 `service/subtitle/SubtitlePrefsStore.ets`，文件 `files/subtitle-prefs.json`，条目按 `${sourceId}|${path}|${size}` 建键，最多 `Limits.SUBTITLE_PREFS_MAX_ENTRIES = 1000` 条，超出按 `updatedAt` 最旧淘汰：
  ```ts
  interface SubtitlePreference {
    subtitle: SubtitleChoice;      // 见下
    offsetMs: number;
    audio?: AudioChoice;
    updatedAt: number;
  }
  type SubtitleChoice =
    | { kind: 'auto' }                                   // 跟随自动匹配（无显式偏好时等价）
    | { kind: 'off' }
    | { kind: 'embedded'; trackIndex: number }
    | { kind: 'external'; path: string }                 // 同目录外挂字幕文件
    | { kind: 'localFile'; fileId: string; label: string }; // 用户选择的其他本地字幕副本
  type AudioChoice = { trackIndex: number; language?: string; name?: string };
  ```
  - 偏好的读取、生效与清理遵循 A6 的字幕状态机；只有成功生效的选择才写入偏好。
  - `localFile` 副本存放在 `files/subtitles/<hash>.<ext>`；偏好被淘汰或视频覆盖时尽力清理残留文件。

### A5 字幕选择 UI 与流程

- `SubtitleSheet`（新组件，仿 `ChapterSheet` 半透明深色面板）从底栏「字幕」chip 打开（样式刷新与跳转规则见 C4）：
  - 顶部：标题「字幕」、当前状态摘要、关闭按钮。
  - 「字幕轨道」分组：
    - `关闭` 项（无字幕）。
    - 内封字幕轨列表（来自 AVPlayer 轨道，显示 `名称 / 语言 / 编码`，选中态高亮）。
    - 同目录外挂候选列表（显示文件名，选中态高亮）；无候选时显示说明「未发现同名字幕，可放入同名 .srt/.ass 文件」。
    - `选择其他字幕文件…`：打开系统文件选择（`file.picker.DocumentViewPicker`，过滤字幕扩展名），读取校验成功后复制到 `files/subtitles/` 并作为 `localFile` 生效。
  - 「字幕设置」分组（仅外挂字幕生效，内封为系统渲染时给出提示）：
    - 时间偏移行：`−0.5s` / 当前 `+0.0s` / `+0.5s` / `归零`。
    - 快捷通知：字体大小、颜色、描边、背景、边距统一在「全局设置 → 字幕」调整，面板内提供入口按钮「字幕样式…」：点击后**先关闭 `SubtitleSheet`、清除自动隐藏计时并保持控件可见，再跳转 `Routes.SETTINGS_GENERAL`**；返回播放页时由 C4 的刷新机制立即应用新样式，并重新开始自动隐藏计时。
  - 选择某轨/关闭后立即生效并落盘偏好；面板关闭时恢复控件自动隐藏计时。
- 自动加载时机：视频 `prepared` 且成功拿到轨道与候选列表后执行一次；播放过程中不重复扫描。
- 失败提示（toast）：读取失败、编码无法识别、解析为空、文件过大、外挂文件消失，均给出可理解文案，并保持当前播放不被中断。

### A6 字幕状态机与失败回退

- **提交原则**：用户手动选择「关闭」/ 内封轨 / 外挂候选 / 本地文件时，先尝试加载并解析；只有生效成功才更新当前字幕并写入 `SubtitlePrefsStore`。加载、编码识别或解析失败时，**保持切换前的字幕状态与已存偏好不变**，只弹出错误 toast，面板高亮不移动。
- **进入播放时的状态解析**（轨道与候选列表就绪后执行一次）：
  1. 无偏好或 `kind: 'auto'`：若 `autoLoadSubtitle` 为真，取 A1 候选列表第一项加载；成功生效，不写偏好。候选读取/解析失败：toast「字幕加载失败：<文件名>」，本次保持无字幕，偏好维持 `auto`（下次播放重新尝试），不循环重试。
  2. `kind: 'off'`：不显示字幕，不自动匹配。
  3. `kind: 'external'` 或 `'localFile'`：目标文件不存在、读取失败或解析失败 → 清理该条偏好（视为回退到 `auto`），按规则 1 尝试自动匹配；若有候选并成功则 toast「上次选择的字幕不可用，已自动匹配同名字幕」，否则 toast「上次选择的字幕不可用，已关闭字幕」。
  4. `kind: 'embedded'`：按 B3 结论应用；轨道索引不存在、`selectTrack` 失败或该设备不支持内封字幕 → 清理偏好回退 `auto`，按规则 1 处理并 toast「上次选择的字幕不可用，已自动匹配同名字幕」（无候选时提示已关闭）。
- 自动匹配候选在列表与实际读取之间消失（文件被删）归类为规则 1 的加载失败；`localFile` 副本缺失归类为规则 3。

## 5. 功能 B：多音轨与字幕轨

### B1 轨道枚举

- 在 `PlayerEngine` 增加轨道能力（仅使用 API 12 起可用接口，兼容最低 API 24，不使用 API 26 才有的 `getCurrentTrack`）：
  ```ts
  async getTracks(): Promise<MediaTracks>;          // getTrackDescription + getSelectedTracks
  async selectTrack(index: number): Promise<void>;   // player.selectTrack(index)
  onSubtitleUpdate(cb: (info: media.SubtitleInfo) => void): void;
  offSubtitleUpdate(): void;
  ```
- 调用时机：`prepared` 状态后（以及 `playing` / `paused` 重新获取容错），序列切换视频时重置轨道状态。
- 纯映射函数 `service/play/TrackMapper.ets`（可单测）：把 `MediaDescription[]`（键 `track_index`、`track_type`、`codec_mime`、`language`、`track_name`、`channel_count`、`sample_rate`）和已选索引映射为：
  ```ts
  interface TrackOption {
    index: number;
    kind: 'audio' | 'subtitle';
    mime: string;
    language: string;
    name: string;
    channels?: number;
    sampleRate?: number;
    selected: boolean;
  }
  interface MediaTracks {
    audio: TrackOption[];
    subtitles: TrackOption[];
  }
  ```
  - `MediaType.MEDIA_TYPE_AUD` → 音轨；`MEDIA_TYPE_SUB`/`MEDIA_TYPE_SUBTITLE`（2）→ 字幕轨。
  - 显示名：`name` 非空用 `name`；否则 `language`；否则 `音轨 N` / `字幕 N`。编码显示由 mime 末尾段映射常见值（`mp4a-latm`→AAC、`ac-3`/`ac3`→AC3、`eac3`→EAC3、`opus`→OPUS、`flac`→FLAC、`dts`→DTS，其它原样大写）。
  - `getSelectedTracks()` 失败时视为选中索引未知，UI 不标选中但允许切换。

### B2 音轨切换

- 底栏「音轨」chip 仅在 `audio.length > 1` 时显示（单音轨不占位）；点击打开 `AudioTrackSheet`：
  - 列出音轨：`显示名 · 编码 · 声道数（如有）`，当前选中项高亮；点击后调用 `engine.selectTrack(index)`。
  - 切换成功：更新选中态、toast「已切换音轨：xxx」、写入该视频偏好（`audio.trackIndex` + language/name 用于下次校验）、保持当前播放进度与播放状态。
  - 切换失败：回滚选中态，toast「切换音轨失败，该轨道可能不受支持」；不中断播放。
  - 切换过程中若出现缓冲由现有 `bufferingUpdate` 提示承载，不新增加载态。
- 下次打开同一视频：在轨道枚举完成后，若偏好中的 `trackIndex` 存在且名称/语言与记录一致（或不含记录名称），自动调用 `selectTrack` 恢复；失败静默回退默认轨，不弹错。

### B4 起播时序（轨道恢复与 seek/play 的顺序）

现有流程在 `prepared` 后执行续播 seek 再 `play()`，且 seek 进行中调用 `play()` 会被拒绝（5400102）。轨道恢复必须插在 seek 之前，并设置总预算避免拖慢起播：

```
stateChange('prepared') 且未恢复过
  → startAfterPrepared():
      1. await restoreTracksForStart()   // 总预算 1200ms，内部异常与超时全部吞掉
      2. 恢复进度 seek（若有）
      3. play()
```

- `restoreTracksForStart()` 顺序：`getTracks()`（含 `getTrackDescription` + `getSelectedTracks`）→ 若存在已保存音轨偏好且匹配则 `selectTrack(audioIndex)` → 若内封字幕为路径 1/2 且偏好为 `embedded` 则 `selectTrack(subtitleIndex)`。每一步失败仅记录日志并跳过，不抛出、不阻塞后续 seek/play。
- 若 P0/P1 探测表明 `selectTrack` 不能在 `prepared` 调用：改为在首次 `playing`/`seekDone` 后 best-effort 应用已保存音轨选择（不阻塞起播），并把这一限制写入验收记录；此时新起播音频可能先短暂使用默认轨再切换。
- 外挂字幕的读取、解析、自动匹配与 AVPlayer 状态机无关：在 `prepared` 后与 `restoreTracksForStart` 并行启动，异步完成后更新 `SubtitleOverlay`，不占用 1200ms 预算，不阻塞起播。
- 复用现有 `autoPlayScheduled` 守卫，保证恢复步骤与 seek/play 序列只执行一次；切换上/下一集、重试播放时重置轨道状态并重新执行本时序。

### B3 内封字幕轨

- 与音轨同源枚举 `subtitles`；在 `SubtitleSheet` 展示并可选择/关闭。
- **SDK 约束**：当前 SDK 文档只保证 `subtitleUpdate` 对应**外挂添加的字幕**（`addSubtitleFromFd/Url`），`selectTrack/deselectTrack` 只写明用于**多音轨/视频轨**，并未承诺内封字幕轨行为。因此内封字幕是否可用、以何种方式渲染，必须先通过 §11 P0 真机探测确认，探测结论写入 `docs/验收记录.md`，代码按结论落其中一条路径：
  - **路径 1（自绘）**：`selectTrack(subtitleIndex)` 成功且收到 `subtitleUpdate` 的 `{startTime, duration, text}`，送入 `SubtitleOverlay`；时间偏移对系统给出的 `startTime` 同样生效，样式四项可用；`text` 为空的回调视为清除当前字幕。仅当探测确认此行为后，才实现该计时模型。
  - **路径 2（系统渲染）**：`selectTrack(subtitleIndex)` 成功、无回调但真机画面出现系统字幕；使用系统渲染，外挂样式与偏移不作用于内封轨，`SubtitleSheet` 对应设置置灰并提示「内封字幕由系统渲染，样式与偏移仅作用于外挂字幕」。
  - **路径 3（不支持）**：`selectTrack` 失败，或成功后既无回调画面也无字幕变化；则 `SubtitleSheet` 不提供内封字幕轨（或显示灰置说明「当前设备不支持内封字幕」），`TrackMapper` 的字幕轨映射与 `onSubtitleUpdate` 透传不进入播放主流程，本次交付收缩为外挂字幕 + 多音轨；该结论记入已知限制。
- 取消内封字幕：再次选同一轨或选择「关闭」时，路径 1 清空 overlay；路径 2 尝试 `deselectTrack(index)`，失败则提示「重新打开视频以关闭内封字幕」并记录限制。
- 内封与外部互斥：同一时刻只启用一个字幕源，选择内封轨会替换外挂，反之亦然；偏好记录最后一次成功生效的选择（失败按 A6 处理）。

## 6. 功能 C：手势引导与入口重排

### C1 手势引导

- 新增 `components/GestureGuide.ets`：全屏半透明遮罩 + 居中卡片（宽 `min(92%, 380vp)`，深色 `#E6111111` 圆角 14），不可穿透点击。
- 内容（标题「播放手势」，两列/行式：手势 — 作用）：
  1. `单击画面` — 显示 / 隐藏控件
  2. `双击左侧 / 中间 / 右侧` — 快退 / 暂停继续 / 快进（步长跟随设置）
  3. `左右滑动` — 拖动进度
  4. `左半屏上下滑` — 调节亮度
  5. `右半屏上下滑` — 调节音量
  6. `长按画面` — 2.0× 快放，松开恢复
  7. `锁屏按钮（右上）` — 防止误触
  底部说明「可随时在 更多 → 手势引导 或 设置中重看」，按钮「知道了」。
- 触发规则：
  - `AppSettings.gestureGuideSeen: boolean` 默认 `false`；记录在 `files/settings.json`。
  - 首次进入播放页且视频首次进入 `prepared`/`playing`（未出错）后显示一次；本轮播放页生命周期内只弹一次。
  - 显示期间：暂停控件自动隐藏计时（复用/扩展 `controlsMenuOpen` 或新增 `overlayBlockingHide` 标志）；不显示 OSD；不响应底层触摸手势。
  - 点击「知道了」或系统返回键：关闭并把 `gestureGuideSeen` 置 `true` 并保存；已看过则不再自动弹出。
  - 手动打开：`更多 → 手势引导` 立即弹出（不依赖首次标记）；关闭行为同上。
  - 设置页「重看手势引导」按钮：将 `gestureGuideSeen` 置 `false` 并提示「下次进入播放页将显示手势引导」（若在播放页内则无此按钮）。
  - 若用户进播放页时出错或未起播，则不标记已看、不弹引导（重试成功后仍会提示）。

### C2 播放页入口重排

- `PlayerControls` 顶部栏保持不变：返回、标题、锁屏、更多。
- 底部在播放/暂停控制行下方，改为**横向可滚动操作条**（`Scroll` 横向、隐藏滚动条、高度约 40vp，左右 padding 16），依次为：
  1. `字幕 <状态>`：常驻；文案示例 `字幕 关` / `字幕 中文 SRT` / `字幕 外挂` / `字幕 内封`，点击回调 `onSubtitle` 打开 `SubtitleSheet`。
  2. `音轨 <状态>`：仅 `audioTracks.length > 1` 显示；文案 `音轨 <当前显示名>`，点击回调 `onAudioTrack` 打开 `AudioTrackSheet`。
  3. `倍速 <当前>`：保留现有 `bindMenu` 就近菜单。
  4. `比例 <当前>`：保留现有 `bindMenu`。
  5. `方向 <当前>`：保留现有 `bindMenu`。
  - 移除原底栏末尾固定的「N 秒」步长提示，避免拥挤（步长仍在设置与手势引导中说明）。
  - 样式沿用现有半透明圆角 chip；选中/激活项不另加高亮，文案实时反映当前状态。
  - `PlayerControls` 新增 `subtitleLabel: string`、`audioLabel: string`、`hasAudioTracks: boolean`、`onSubtitle: () => void`、`onAudioTrack: () => void`。
- 弹层与自动隐藏：打开 `SubtitleSheet` / `AudioTrackSheet` 时通过 `onMenuOpenChange(true)`（或页面统一标志）暂停自动隐藏；关闭后恢复计时。弹层打开期间不响应底层触摸。

### C3 「更多」菜单分组

现有更多面板保持右侧弹出、滚动、遮罩关闭，但按钮按分组排列（分组标题小字灰色，项为统一高度的整行按钮）：

- **播放**：从头播放；下一集（有下一项时）；播放队列（队列非空时）；章节；跳转到时间；逐帧模式；手势引导。
- **画面与工具**：截图；生成 GIF（3 秒）；用当前画面作封面；回到封面帧；视频信息。
- **其他**：加入/取消收藏；全局设置；关闭。

保留所有既有回调行为不变，仅调整顺序与分组标题。

### C4 设置页补充

`GlobalSettingsPage.ets` 在「播放」分组后增加：

- **字幕** 分组：
  - 自动加载同名字幕（开关，默认开）
  - 字幕字号（选择：小 / 中 / 大 / 特大）
  - 字幕颜色（选择：白色 / 黄色）
  - 字幕描边（开关，默认开）
  - 字幕背景（选择：无 / 半透明 / 黑色）
  - 字幕底部边距（选择：标准 / 较高 / 高）
  - 说明文案：「内封字幕显示效果以系统为准」
- **引导** 分组：
  - 「重看手势引导」按钮：重置 `gestureGuideSeen`，toast「下次进入播放页将显示手势引导」。

所有设置修改即时保存到 `AppSettings`。

**样式即时生效机制（播放页仍在导航栈中）**：

- `GlobalSettingsPage` 每次保存设置（包括字幕样式各项）后，除写 `AppSettings` 外调用 `AppStorage.setOrCreate('settingsRevision', Date.now())`。
- `PlayerPage` 用 `@StorageProp('settingsRevision') @Watch('onSettingsRevision')` 监听，并在 `NavDestination.onShown` 时再调用一次 `refreshSubtitleStyle()`；该方法从 `AppContext.settings` 重新读取字号/颜色/描边/背景/边距为 `@State` 并立即驱动 `SubtitleOverlay` 重绘，同时清空 `SubtitleSheet` 打开标记与自动隐藏状态。
- 从设置页返回后若 `showControls` 为真则重新 `scheduleControlsHide()`；若此前因跳转清除了计时，按此恢复。若播放页已被销毁则不再读取。

## 7. 数据模型与接口汇总

```ts
// model/Types.ets 或 model/Subtitle.ets
export interface SubtitleCue { startMs: number; endMs: number; text: string; }

// utils/SubtitleParser.ets
export function decodeSubtitle(bytes: ArrayBuffer): string;
export function parseSubtitle(text: string, ext: string): SubtitleCue[];
export function activeCuesAt(cues: SubtitleCue[], timeMs: number): string;

// utils/SubtitleMatch.ets
export function subtitleCandidates(videoName: string, files: string[]): string[];
export function isSubtitleFile(name: string): boolean;

// service/subtitle/SubtitlePrefsStore.ets
export class SubtitlePrefsStore {
  constructor(path: string);
  load(): void;
  save(): void;
  get(sourceId: string, path: string, size: number): SubtitlePreference | undefined;
  put(sourceId: string, path: string, size: number, pref: SubtitlePreference): void;
  remove(sourceId: string, path: string, size: number): void;
}
```

`MediaSource` 新增：

```ts
listSubtitleFiles(dirPath: string): Promise<string[]>;
```

`PlayerEngine` 新增：

```ts
async getTracks(): Promise<MediaTracks>;
async selectTrack(index: number): Promise<void>;
async deselectTrack(index: number): Promise<void>;
onSubtitleUpdate(cb: (info: media.SubtitleInfo) => void): void;
offSubtitleUpdate(): void;
```

`PlayerControls` 新增/调整 Props 与回调见 C2。

`AppContext` 新增 `static subtitlePrefs: SubtitlePrefsStore`，`init()` 中于 `filesDir` 下初始化并 `load()`。

`Limits` 新增：`SUBTITLE_MAX_BYTES = 2 * 1024 * 1024`、`SUBTITLE_PREFS_MAX_ENTRIES = 1000`。

## 8. 文件变更清单

| 文件 | 变更 |
|---|---|
| `utils/SubtitleParser.ets`（新） | 编码识别、SRT/VTT/ASS/SSA 解析、时间轴查询 |
| `utils/SubtitleMatch.ets`（新） | 字幕扩展名判断、候选匹配与排序 |
| `service/subtitle/SubtitlePrefsStore.ets`（新） | 按视频持久化字幕/音轨选择、偏移 |
| `service/play/TrackMapper.ets`（新） | MediaDescription → TrackOption/MediaTracks、显示名与编码映射 |
| `components/SubtitleOverlay.ets`（新） | 字幕文本渲染与样式/位置 |
| `components/SubtitleSheet.ets`（新） | 字幕轨、外挂候选、本地文件选择、偏移 |
| `components/AudioTrackSheet.ets`（新） | 音轨列表与选择 |
| `components/GestureGuide.ets`（新） | 首次/手动手势引导卡片 |
| `service/media/MediaSource.ets`、`LocalSource.ets`、`SmbSource.ets` | `listSubtitleFiles` |
| `service/play/PlayerEngine.ets` | 轨道枚举/切换、内封字幕事件透传、释放清理 |
| `components/PlayerControls.ets` | 底栏操作条重排、字幕/音轨 chip、新回调 |
| `pages/PlayerPage.ets` | 轨道加载、字幕控制器与计时、弹层与引导状态、更多菜单分组、持久化接线 |
| `pages/GlobalSettingsPage.ets` | 字幕与引导设置分组 |
| `service/library/AppSettings.ets` | 字幕样式、自动加载、`gestureGuideSeen` 字段与读写 |
| `common/AppContext.ets`、`common/Constants.ets` | subtitlePrefs 服务、额度常量 |
| `entry/src/test/SubtitleParser.test.ets` 等（新） | 纯逻辑单测（解析、编码判定、匹配、TrackMapper、设置、状态机） |
| `entry/src/ohosTest/ets/test/SubtitleDevice.test.ets` 等（新） | 设备集成测试（TextDecoder 解码、SubtitlePrefsStore 文件 IO、本地字幕列举） |

## 9. 错误处理与降级

| 场景 | 行为 |
|---|---|
| 字幕文件 > 2 MiB 或读失败 | 手动选择：toast「字幕文件过大或无法读取」，保持原字幕与原偏好；自动匹配/已存偏好：按 A6 状态机处理 |
| 编码无法识别 / 解析结果为空 | 手动选择：toast 对应文案，保持原字幕与原偏好，不写入坏偏好；自动流程按 A6 处理 |
| 已存外部字幕失效（文件消失/不可读） | 按 A6 规则 3：清理该偏好回退 `auto`，尝试自动匹配并 toast 一次 |
| 自动匹配候选读取/解析失败 | 按 A6 规则 1：toast「字幕加载失败：<文件名>」，本次无字幕，偏好维持 `auto`，不循环重试 |
| 切换音轨失败 / 内封字幕选轨失败 | toast 原因简短文案，回滚 UI 选中态，不中断播放 |
| `getTrackDescription` 失败 | 轨道列表为空；字幕 chip 仍可用（外挂）；音轨 chip 隐藏 |
| `getSelectedTracks` 失败 | 无法标示选中项但允许切换，按成功回调更新 |
| 内封字幕系统渲染且 `deselectTrack` 失败 | 提示「重新打开视频以关闭内封字幕」，记录为已知限制 |
| 旧设置文件缺新字段 | `AppSettings.normalize` 使用默认值，不破坏旧数据 |
| 切视频/退出播放页 | 清理字幕/嵌入字幕监听与计时器，保存偏好与进度，不泄漏 Timer |

## 10. 测试与验收

### 10.1 本地单元测试（`entry/src/test`，仅纯逻辑、不依赖 `@ohos`/`@kit`）

现有本地测试全部是纯逻辑用例，因此把「字节解码」拆成可单测的纯函数，设备 API 与文件 IO 放到 `entry/src/ohosTest`：

- `SubtitleParser`：
  - `parseSubtitle(text, ext)`：SRT 基本解析、多行文本、CRLF、缺序号、时间逗号/点、HTML 标签清理、乱序条目排序；VTT 头/NOTE/位置信息忽略、`MM:SS.mmm` 时间；ASS/SSA Format 字段顺序变化、Dialogue 文本含逗号、`\N` 换行、`{\an8}` 等覆盖标签清理、时间 centisecond；坏数据不抛异常；
  - `detectSubtitleEncoding(bytes)`（纯函数）：UTF-8 BOM、UTF-16LE/BE BOM、无 BOM 严格 UTF-8 字节校验通过、非法 UTF-8 回退 `gb18030`；
  - `activeCuesAt` 边界（起始/结束毫秒、重叠双语、查询超出范围）。
- `SubtitleMatch`：扩展名判断；精确优先；`base.zh.srt` 等中文标签优先；无关前缀不匹配；自然序稳定。
- `TrackMapper`：区分音频/字幕轨（含 `MEDIA_TYPE_SUB` 与 `MEDIA_TYPE_SUBTITLE` 两种取值）、显示名回退顺序、编码映射、选中索引不合法时容错。
- `AppSettings`：新字段默认值、非法值回退、旧 JSON 升级、保存再读一致。
- 字幕状态机决策纯函数（如 `resolveSubtitleStart(pref, candidates, loadResult)`）：偏好 `off/auto/external 失效/embedded 失效/manual 失败` 各分支的回退与 toast 文案，不涉及真实文件。

### 10.1b 设备集成测试（`entry/src/ohosTest/ets/test`，跟随现有 `AtomicJsonFile.test.ets` 等模式）

- `decodeSubtitle(bytes)` 实际 `util.TextDecoder` 行为：UTF-8、UTF-16LE/BE、GBK/GB18030 中文字节在 HOP-AL10（API 26）与 PCE-W30（API 24）上解码正确、无乱码。
- `SubtitlePrefsStore`：读写、覆盖、条目上限淘汰、损坏文件容错、键包含 size 变化视为新文件（通过 `AtomicJsonFile` 真实文件 IO）。
- 本机 `MediaSource.listSubtitleFiles`（本地目录）过滤与排序。

### 10.2 真机验收（HOP-AL10 API 26 为主，PCE-W30 API 24 回归关键项）

1. 本地视频同目录放同名 UTF-8 `.srt`：打开自动显示字幕，时间与画面同步（误差 ≤ 200ms）；字幕不遮挡隐藏后的控件。
2. 同名多候选（`xx.srt`、`xx.zh.srt`、`xx.en.ass`）：自动选中文/精确候选；字幕面板可切换其它候选与「关闭」。
3. GBK 编码 `.srt`、UTF-16 `.srt` 正常显示中文无乱码。
4. `.ass` 对话文本、多行与粗体/定位标签清理正确显示，无溢出屏幕。
5. 时间偏移 ±0.5s 生效并随视频持久化；退出重进仍保持所选字幕与偏移。
6. 样式四项（字号/颜色/描边/背景）与边距在播放页即时生效；控件显示/隐藏时字幕自动避让。
7. SMB 视频同目录字幕可自动加载，读取不阻塞播放；SMB 断线重连后字幕仍正确。
8. 多音轨 MKV/MP4：音轨 button 仅多轨时显示；切换后声道语言正确，进度不跳变；重进视频恢复上次音轨选择；单音轨文件不显示该入口。
9. 内封字幕轨：按第 11 节探测结论验证可选/可关；不可支持时给出明确提示且不影响外挂字幕。
10. 首次删除应用数据或重置标记后进播放页弹出手势引导；显示期间控件不自动隐藏，底层手势无效；点「知道了」后不再弹；`更多 → 手势引导` 可随时打开；设置页「重看手势引导」重置后下次播放再次弹出。
11. 底栏操作条在手机竖屏/横屏与平板均可达、可横向滚动；倍速/比例/方向菜单仍就近弹出并保持不自动隐藏。
12. 「更多」菜单分组显示完整，所有既有功能（视频信息/收藏/设置/章节/时间码/逐帧/截图/GIF/封面/从头播放/下一集/队列）可正常触发，无回归。
13. 现有单元测试全部通过，原有播放、手势、进度、封面、搜索功能无回归。

## 11. 真机探测项与风险（实施前置）

- **P0 探测：内封字幕轨渲染路径**（HOP-AL10、PCE-W30）
  - 测试样本现场用本机 ffmpeg（`D:\01.Tools\ffmpeg\ffmpeg.exe`）生成到设备测试目录，不入库：MKV 用 2 条 AAC 音轨 + 1 条 SRT + 1 条 ASS 字幕轨（`-map 0:v -map 1:a -map 2:a -map 3 -map 4 -c:v libx264 -c:a aac -c:s copy`），MP4 用 2 条 AAC + 1 条 `mov_text` 字幕轨；另备一条带内封 PGS 的 MKV 作为不可解析格式对照（可选）。若生成后 `getTrackDescription` 未列出字幕轨，换用另一容器样本再测，避免把样本问题误判为设备不支持。
  - 进 `prepared` 后调用 `getTrackDescription`/`getSelectedTracks`，记录返回的 `MEDIA_TYPE_SUBTITLE` 轨字段（index、language、track_name、codec_mime）。
  - `selectTrack(subtitleIndex)` 后观察：是否收到 `subtitleUpdate` 回调（含 `startTime/duration/text`），以及画面是否已出现系统字幕；覆盖「`selectTrack` 失败」「成功+有回调」「成功+画面出现系统字幕」「成功但既无回调也无画面」四种结果，分别对应 B3 的路径 1 / 路径 2 / 路径 3（不支持）结论并写入验收记录。路径 3 时内封字幕功能不进入交付，外挂字幕与多音轨不受影响。
- **P1 探测：音频轨切换**：`selectTrack` 在 `prepared` / `playing` / `paused` 三个状态是否均可调用、切换后是否需重新 `play`、是否保持时间进度、切换前后 `getSelectedTracks()` 是否更新。
- **P2 探测：`TextDecoder` gb18030 与 fatal UTF-8 行为**在 API 24/26 真机一致性。
- 风险与对策：
  - AVPlayer 轨道接口对个别容器（如 TS）可能枚举不到轨道 → 轨道列表为空时隐藏音轨入口、字幕面板仍可用外挂；不阻塞播放。
  - 100ms 字幕定时器与 500ms 状态轮询并存，需确保仅在有字幕时运行并在暂停/退出时清理；通过 `engine.position()` 直读，开销可控。
  - 内封字幕若走系统渲染，样式/偏移控制不生效，需在 UI 明确说明，避免用户误判为 Bug。
  - SMB 上读取字幕走 `readRange`，应限制 2 MiB 与超时错误提示，避免慢网下卡住打开流程（读取异步进行，不阻塞起播，字幕稍后出现）。

## 12. 实施顺序建议

1. 纯逻辑层与配置：`SubtitleParser` 纯函数部分（解析、`detectSubtitleEncoding`）、`SubtitleMatch`、`TrackMapper`、字幕状态机决策函数、`AppSettings` 新字段、`SubtitlePrefsStore` + 本地单测与 ohosTest。
2. 媒体层：`MediaSource.listSubtitleFiles`（本地/SMB）、`PlayerEngine` 轨道与 `subtitleUpdate` 封装；用 ffmpeg 生成样本执行第 11 节 P0/P1 真机探测，记录路径 1/2/3 与 `selectTrack` 可用状态结论。
3. 外挂字幕链路：`SubtitleOverlay`、`SubtitleSheet`、播放页读取/解码/解析/自动匹配/计时/样式与偏移接线（含状态机、设置刷新机制）。
4. 音轨与内封字幕：`AudioTrackSheet`、按 B4 时序接入轨道恢复与持久化；按 P0 结论接入内封字幕路径 1 或 2，结论为路径 3 时跳过内封字幕实现并在面板/文档说明。
5. 入口与引导：`PlayerControls` 底栏操作条、`更多` 分组、`GestureGuide`、设置页字幕/引导分组、首次引导触发与重置。
6. 单测全量、真机走查验收并更新 `docs/验收记录.md`。
