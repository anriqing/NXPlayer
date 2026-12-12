# NXplayer 第三轮 SPEC：SMB 发现/多共享/重连、搜索增强、播放器工具

- 日期：2026-12-12
- 状态：已确认，按本 SPEC 实施
- 基线：`master`（63fd8a3）
- 范围：TOP9（SMB 局域网发现、多共享、断线自动重连）、TOP12（拼音/模糊搜索、筛选、搜索历史、文件夹内搜索）、TOP13（章节、时间码跳转、逐帧、截图、3 秒 GIF）

## 1. 已对齐的决策

| 决策 | 结论 |
|---|---|
| 局域网发现 | mDNS 监听 `_smb._tcp`，5 秒超时；不扫描网段；未发现时手动输入兜底 |
| 多共享模型 | 每个共享生成一个独立 `Source`；现有 Source/凭据/路由模型不变 |
| 断线重连 | 播放中最多自动重试 2 次（1s/3s 退避），保存进度后续播；失败回错误层 |
| 搜索 | 系统 `Transliterator` 做全拼/首字母，子序列模糊 + 多词 AND + 评分 |
| 截图/GIF | 当前帧 JPEG + 3 秒 5fps GIF；用系统文件保存对话框保存，不新增权限 |

## 2. 非目标

- 不做网段扫描、NetBIOS/Workgroup 浏览、服务端 SMB 共享自动发现以外的协议发现。
- 不做服务器级“一个来源多共享切换”，不修改 Source 身份模型。
- 不做拼写纠错（Levenshtein）、搜索词高亮、搜索条件持久化。
- 不做 MP4 QuickTime 章节轨、TS/AVI 章节解析；本轮只支持 MKV 与 MP4 `chpl`。
- 不做 MP4 片段截取、GIF 自定义时长/帧率/分辨率。
- 不新增权限；不改变 AVPlayer 播放内核。
- 不做软解、字幕、音轨、投屏。

## 3. 功能需求与验收

### F1 SMB 局域网发现

**行为**

- 添加来源 → SMB → 「扫描局域网」：创建 mDNS 发现服务，监听 `_smb._tcp`，收集 `serviceFound` 并解析主机/端口，5 秒后停止。
- 结果去重（host:port），列表显示名称与地址；点击填入主机与端口。
- 未发现时显示「未发现设备，可能是服务器未广播，请手动输入」。
- 发现失败/无网络不阻塞手动添加。

**验收**

- A1：局域网内广播 SMB 的 NAS 能在 5 秒内出现在列表。
- A2：点击结果正确填入主机/端口，可继续选择共享。
- A3：不广播的服务器仍可手动输入并添加。

### F2 SMB 多共享

**行为**

- 填写主机/端口/账号/密码/域后，「浏览共享」列出该服务器可用共享（过滤系统隐藏共享可保留但标注）。
- 支持多选；未选择时可手填一个共享名。
- 保存前对每个共享做连接探测，全部成功才写入；任一失败则表单保持打开并显示原因。
- 每个共享生成独立来源，label 默认 `<用户输入或 host>/<share>`；凭据按来源分别保存。
- `SmbServer.domain` 参与探测与凭据保存。

**验收**

- B1：一次选择 2 个共享后来源列表出现 2 条独立来源。
- B2：任一共享探测失败时不会只添加成功的那部分。
- B3：带域账号能正常连接并保存。

### F3 断线自动重连

**行为**

- 播放中发生非 5400106 错误：保存当前位置，显示「连接中断，正在重连（n/2）」与加载圈；清理引擎、流与 SMB 会话，退避 1s/3s 后重建并跳回断点继续播放。
- 成功后重置重试计数；2 次失败进入现有错误层。
- 5400106（音轨/编码不支持）不自动重试。
- 退出播放页/切换条目时取消未完成的重试。
- 浏览页 SMB 列表失败自动重连 1 次，仍失败显示错误与「更新凭据」。

**验收**

- C1：播放中关闭 Wi-Fi 后恢复网络，自动重连并从断开位置继续。
- C2：连续失败 2 次后停止重试，显示错误与「重试」。
- C3：退出播放页后不再发起重试。
- C4：浏览页临时断网恢复后能自动重载列表。

### F4 拼音与模糊搜索

**行为**

- `SearchTextIndex` 为每条最近索引条目生成全拼与首字母，持久化到 `files/search-text.json`；首次建立分块进行并显示进度。
- 查询按空格分词，多词 AND；每个词可命中名称/路径子串、全拼、首字母、有序子序列。
- 评分：名称精确 > 名称前缀 > 名称子串 > 拼音/首字母 > 路径 > 子序列；同分按时间倒序。
- 转写不可用时降级为子串+子序列+首字母，并提示当前设备不支持拼音索引。
- 索引在扫描完成、条目新增时增量补齐；删除/改名后的旧键由容量淘汰。

**验收**

- D1：输入 `xdl` 或 `xiongdi` 能命中《兄弟连》。
- D2：输入 `s b j d` 等空格分词可组合匹配。
- D3：输入名称中不连续的字（子序列）能命中。
- D4：拼音索引建立后搜索不卡顿，结果按评分排序。
- D5：重启应用后无需重新建立完整索引。

### F5 搜索筛选

**行为**

- 新增筛选面板：类型（mp4/mkv/ts/其他）、时长（未知/<10 分钟/10–30/30–60/>60）、日期（不限/今天/7 天/30 天/1 年）、来源多选、仅可播。
- 筛选与查询同时生效；无查询时筛选也可用于浏览最近索引结果（显示结果列表）。
- 筛选条件不持久化，退出搜索页重置。

**验收**

- E1：选择 `mkv + 30–60 分钟 + 最近 7 天` 后结果全部满足。
- E2：来源多选只返回选中来源。
- E3：清空筛选恢复全部结果。

### F6 搜索历史

**行为**

- 提交搜索（键盘搜索/点击结果）时记录关键词；去重，最近 20 条。
- 空查询时展示历史 chips；点击直接搜索；支持单条删除与清空。
- 持久化到 `files/search-history.json`。

**验收**

- F1：搜索两次相同词只保留一条并置顶。
- F2：重启后历史仍在。
- F3：清空后历史为空。

### F7 当前文件夹搜索

**行为**

- 浏览页顶部增加搜索按钮，展开本地搜索栏。
- 输入时仅过滤当前目录 `items`，支持子串、子序列与拼音；与排序/仅可播/多选叠加。
- 清空或关闭搜索栏恢复原列表。

**验收**

- G1：在包含中英文文件的目录中输入拼音或中文均能过滤。
- G2：切换排序/仅可播时搜索条件仍生效。
- G3：关闭搜索栏恢复完整列表。

### F8 章节

**行为**

- 新增 MKV EBML 与 MP4 `chpl` 章节解析；读取文件头/尾各 2 MiB。
- 播放器「更多 → 章节」打开面板：加载中、无章节、章节列表、当前章节高亮、点击跳转。
- 解析失败或容器不支持时返回空列表，不阻塞播放。

**验收**

- H1：带章节的 MKV 显示章节标题和时间，点击跳转正确。
- H2：带 `chpl` 的 MP4 显示章节。
- H3：无章节文件显示「该文件没有章节」。

### F9 时间码跳转

**行为**

- 「更多 → 跳转到时间」输入 `HH:MM:SS`、`MM:SS` 或秒数，校验 0–时长，非法输入提示。
- 跳转后立即更新进度与 OSD。

**验收**

- I1：输入 `01:23:45` 跳到对应位置。
- I2：输入超过时长的值被拒绝并提示。
- I3：输入 `abc` 被拒绝。

### F10 逐帧

**行为**

- 「更多 → 逐帧模式」暂停并显示浮动条：上一帧/当前时间/下一帧/退出。
- 使用 `SEEK_CLOSEST` 按 33ms 步进；点击播放自动退出逐帧模式。

**验收**

- J1：逐帧前后时间按约 33ms 变化。
- J2：逐帧模式不自动恢复播放。
- J3：点击播放后浮动条消失并正常播放。

### F11 截图

**行为**

- 「更多 → 截图」取当前帧原始分辨率，编码 JPEG（质量 90），写入缓存后弹出系统文件保存对话框选择位置。
- 用户取消/保存成功均有提示；失败显示可重试错误。
- 不新增 `WRITE_IMAGEVIDEO` 权限；实施偏差：目标设备上相册确认框未弹出，改为文件保存对话框。

**验收**

- K1：截图保存后目标文件出现对应图片。
- K2：取消保存不产生文件、不报错。
- K3：SMB 播放中截图可成功或给出明确失败原因。

### F12 GIF

**行为**

- 「更多 → 生成 GIF」从当前位置生成 3 秒、5fps、最多 15 帧、宽度上限 320 的 GIF；不足 3 秒按剩余时长生成。
- 生成前自动暂停；显示「GIF 7/15」进度与取消按钮；取消后不保存。
- 编码使用 `packToFileFromPixelmapSequence`（`delayTimeList=[20]`、`loopCount=0`），直接写入缓存文件，保存流程同截图（系统文件保存对话框）。
- 完成后恢复生成前的播放状态。
- 实施偏差：原定 10fps/30 帧/480 宽在目标设备上负载过高，改为 5fps/15 帧/320 宽后完整生成与保存框均正常。

**验收**

- L1：生成 3 秒 GIF 并在保存位置可播放。
- L2：进度可见且可取消。
- L3：接近结尾生成时自动截断且不越界。
- L4：生成完成后恢复播放。

## 4. 架构与新增模块

| 模块 | 位置 | 职责 |
|---|---|---|
| `MdnsDiscovery` | `service/smb/MdnsDiscovery.ets` | mDNS 发现 SMB 主机 |
| `SmbProbe.listShares` | `service/smb/SmbProbe.ets` | 浏览共享、探测连接 |
| `ReconnectPolicy` | `service/play/ReconnectPolicy.ets` | 纯函数：是否重试、退避时间 |
| `SearchTextIndex` | `service/library/SearchTextIndex.ets` | 拼音/首字母缓存与持久化 |
| `PinyinService` | `utils/PinyinService.ets` | 系统转写封装与降级 |
| `SearchHistoryStore` | `service/library/SearchHistoryStore.ets` | 搜索历史持久化 |
| `ChapterProbe` | `service/compat/ChapterProbe.ets` | MKV/MP4 章节解析（纯函数） |
| `ChapterService` | `service/media/ChapterService.ets` | 读取头尾、解析与缓存 |
| `Timecode` | `utils/Timecode.ets` | 时间码解析 |
| `CaptureService` | `service/media/CaptureService.ets` | 截图/GIF 生成与相册保存 |
| `FrameExtractor.frameOriginal/frameSequence` | `service/media/FrameExtractor.ets` | 原始帧与序列帧 |
| `PlayerEngine.seekAccurate` | `service/play/PlayerEngine.ets` | SEEK_CLOSEST 精确定位 |
| `SearchFilterSheet` | `components/SearchFilterSheet.ets` | 搜索筛选面板 |
| `TimecodeDialog` | `components/TimecodeDialog.ets` | 时间码输入 |
| `ChapterSheet` | `components/ChapterSheet.ets` | 章节列表 |

新增持久化：`files/search-text.json`、`files/search-history.json`。

## 5. 数据模型

### SearchTextEntry

```ts
interface SearchTextEntry {
  pinyin: string;   // 小写、无空格、无音调
  initials: string; // 每个音节首字母
  updatedAt: number;
}
```

- 键：`<sourceId><NUL><path>`；名称变化通过路径变化或重新计算覆盖。
- 上限 20000，超出按写入顺序淘汰。

### SearchHistory

```ts
interface SearchHistoryEntry {
  query: string;
  searchedAt: number;
}
```

- 上限 20，去重，最新在前。

### Chapter

```ts
interface Chapter {
  startMs: number;
  title: string;
}
```

### SearchFilters

```ts
interface SearchFilters {
  types: string[];       // 'mp4' | 'mkv' | 'ts' | 'other'
  durations: string[];   // '<10' | '10-30' | '30-60' | '>60' | 'unknown'
  date: string;          // 'any' | 'today' | '7d' | '30d' | '1y'
  sourceIds: string[];
  onlyPlayable: boolean;
}
```

## 6. 关键流程

### 6.1 添加多共享

1. 用户点击「扫描局域网」，选择设备或手动填 host/port。
2. 填账号/密码/域，点击「浏览共享」→ `SmbProbe.listShares`。
3. 多选共享 → 保存：`SmbProbe.test` 逐个共享验证；全部通过后 `SourceStore.addSmb` 逐个写入并保存凭据。
4. 触发每个新来源的扫描。

### 6.2 播放重连

1. `onError`（非 5400106）→ `ReconnectPolicy.shouldRetry(attempt, playbackStarted)`。
2. `saveProgress(true)` → 清空引擎/流/SMB 会话 → 等待退避。
3. 重建并读取进度跳回断点；`playing` 时重置 attempt。
4. 超过上限 → 显示错误层。

### 6.3 搜索

1. 搜索页打开时读取历史；从全部已扫描来源收集条目。
2. `SearchTextIndex.ensure(entries)` 分块补齐拼音缓存，显示进度。
3. 输入变化后 `matchEntries` 计算评分与筛选，按分数/时间排序。
4. 提交搜索或点击结果时写入历史。

### 6.4 GIF

1. 暂停播放，计算 3 秒内帧计划（15 帧，5fps，截断到结尾）。
2. 打开一次帧流，按位置序列取帧（宽度上限 320）。
3. 编码 GIF；显示进度、支持取消。
4. 写入缓存 → 相册确认框 → 复制字节到目标 URI。

## 7. 错误处理

| 场景 | 行为 |
|---|---|
| mDNS 无结果/失败 | 显示手动输入提示，不阻塞 |
| 共享列表为空/无权限 | 保留手填共享名 |
| 多共享部分探测失败 | 不写入任何来源，表单显示失败原因 |
| 重连失败 | 2 次后回到错误层，提供手动重试 |
| 页面退出/切换 | 取消重试、取消 GIF、释放帧流 |
| 拼音转写不支持 | 降级匹配并提示 |
| 章节解析失败 | 返回空列表，显示「无章节」 |
| 相册保存取消 | 静默取消，临时文件删除 |
| GIF 编码/取帧失败 | 提示失败，恢复播放状态 |

## 8. 测试计划

### 单元测试

- `MdnsDiscovery.dedupe`、`ReconnectPolicy`、多共享选择/探测结果汇总纯函数。
- `PinyinService` 降级、`SearchTextIndex` 序列化/淘汰、`SearchMatch` 评分/分词/子序列/筛选、`SearchHistoryStore` 去重/上限。
- `ChapterProbe`：合成 MKV EBML 与 MP4 `chpl` 字节；空/损坏返回空。
- `Timecode.parse`：`HH:MM:SS`、`MM:SS`、秒数、非法、越界。
- `CaptureService.gifFramePlan`：正常/结尾截断/零时长。

### 设备测试

- `SmbProbe.listShares`（需 NAS 凭据，能跳过的环境跳过）。
- 搜索页拼音索引建立与历史持久化。
- 章节解析读取本地样本（若仓库无样本，使用合成文件系统测试）。
- 相册保存对话框取消路径（不实际写入相册）。

### 真机走查

- mDNS 发现设备、多共享添加、断开 Wi-Fi 后恢复播放。
- 拼音/子序列/筛选/文件夹搜索。
- 章节面板、时间码、逐帧、截图、GIF 保存与取消。
- 回归：播放、首页、文件管理、主题。

## 9. 风险与缓解

| 风险 | 缓解 |
|---|---|
| NAS 不广播 mDNS | 手动输入兜底并明确提示 |
| `listShares` 无权限 | 保留手填共享 |
| 拼音转写 ID 不可用 | 启动时探测，降级匹配并提示 |
| GIF 在 SMB 上较慢 | 限宽 320、3 秒/5fps、直接写文件、进度与取消；已在真机完整生成并弹出保存框 |
| 章节解析格式差异 | 只支持 MKV 与 MP4 `chpl`，失败降级为空 |
| 运行时重连与用户操作冲突 | 重试状态机 + 退出取消 + 上限 2 次 |

## 10. 验收口径

- F1–F12 验收项全部通过。
- 单元测试全绿；设备测试全绿；真机走查无阻断问题。
- 不新增权限；不修改既有数据格式；不影响已交付功能。
