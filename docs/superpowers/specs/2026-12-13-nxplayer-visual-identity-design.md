# NXplayer 视觉识别重构：图标与配色

> 目标：替换现有「胶片孔 + 奶油米色 + 琥珀橙」的图标与整套配色，让界面从暖调退回到石墨 + 电光青，并顺手清掉散落在页面里的硬编码颜色。

## 背景

现有图标是一块奶油色（`#F3ECDF`）胶片板，衬在深炭底色（`#1E222B`）上，X 的一条斜腿是琥珀橙（`#D97B16`）。为了让界面和图标同源，`AppTheme` 把整套暖色搬进了 UI：浅色主题底色 `#FAF7F1`、强调色 `#A85A08`。

两个问题：

1. **暖色铺满整屏**。浅色主题底色、卡片底、分割线、文件夹色块全是米色系，视觉上像一张长期泛黄的纸，与「视频播放器」的暗场语境相反。
2. **强调色被迫变暗**。`accent` 一个 token 同时承担「按钮填充」和「文字/链接」，浅色下只能用 `#A85A08` 这种暗棕才能保证可读，于是强调色几乎不可能真正出现在界面上。

## 决策

选定的方向是 **A 石墨 · 电光**：

- 保留 NX 字标（品牌连续），去掉胶片孔与奶油内板；
- 底色转冷石墨，强调色改为电光青；
- 浅色主题的强调填充用亮青 + 深墨字（而不是深青 + 白字），让品牌色在浅色下也成立；
- 播放器维持深色，只借用强调色与危险色。

已评估并放弃的三个方向：纯黑白 + 酸性荧光（过于挑品味、暗色桌面上图标没有边界）、绛红取景框（仍带胶片叙事的怀旧感）、夜蓝 + 金（符号化后丢失字标，且暖色仍是点缀主力）。

## 图标规范

| 项 | 规范 |
|---|---|
| 分层图标底 `background.png` | 竖向渐变 `#1E2630 → #151B22`，左上叠一层模糊柔光，保证在深色壁纸上仍有边界 |
| 分层图标前景 `foreground.png` | 透明底，仅 NX 字标；Arial Bold 等比缩放到画布宽度 **58%**，按字形外框（不是排版宽度）光学居中 |
| 强调腿 | X 的「/」腿填 `#3BE0CE`；按字形蒙版取样自动定位，并整体内收 **6%**，留一条墨色边——这是小尺寸（≤72px）下 X 不糊成一团的关键 |
| 主体色 | 字标与「\」腿 `#F2F6FA` |
| 启动图标 `startIcon.png` | 两层合成后套 22.5% 圆角，152×152 |
| 资源位置 | `AppScope/resources/base/media/` 与 `entry/src/main/resources/base/media/` 各一份，内容一致 |
| 分层声明 | `layered_image.json` 不变（仍引用 `$media:background` / `$media:foreground`） |

资产由一次性脚本生成（Pillow 绘制字标蒙版 + 采样字腿宽度），脚本本身不入库；若日后需要再调，按本节的参数重建即可。

## 色彩 token

| token | 浅色 | 深色 | 用途 |
|---|---|---|---|
| `background` | `#F6F8FA` | `#0F1318` | 页面底色 |
| `surface` | `#FFFFFF` | `#171D25` | 卡片、来源行、弹窗 |
| `surfaceAlt` | `#EDF1F5` | `#212832` | 胶囊、次级按钮、缩略图占位 |
| `divider` | `#E1E7ED` | `#2A3340` | 分割线、进度条底 |
| `textPrimary` | `#131922` | `#E9EEF4` | 标题与正文 |
| `textSecondary` | `#5F6B7A` | `#8B97A6` | 元信息、说明 |
| `accent` | `#1FB6A8` | `#2FD6C6` | **仅作填充**：主按钮、NEW 徽标、进度、选中 |
| `onAccent` | `#04191B` | `#07161A` | 压在 `accent` 上的字 |
| `accentText` | `#0A736E` | `#5FE3D6` | **仅作文字**：链接式按钮、数值、激活标签 |
| `accentSoft` | `#DCF5F2` | `#12312F` | 选中行底色（章节面板） |
| `danger` | `#C0392E` | `#F2685E` | 删除、清空 |
| `dangerSoft` | `#FBEAE8` | `#33191A` | 危险操作的浅底按钮 |
| `inputBg` | `#EFF3F7` | `#1E262F` | 输入框底 |

三条用色规则（写进 `AppTheme` 注释）：

1. `accent` 只用于填充，且必须与 `onAccent` 成对出现；
2. 需要在浅色底上「看起来是品牌色」的文字，用 `accentText`，不要用 `accent`；
3. 危险操作按钮 = `dangerSoft` 底 + `danger` 字；危险确认弹窗按钮 = `danger` 字。

实测对比度（WCAG 2.1，正文阈值 4.5:1）：

| 组合 | 比值 |
|---|---|
| 浅色 正文 / background | 16.6 |
| 浅色 textSecondary / background | 5.1 |
| 浅色 accentText / background | 5.35 |
| 浅色 onAccent / accent | 8.6 |
| 深色 正文 / background | 16.0 |
| 深色 textSecondary / surface | 5.7 |
| 深色 accentText / background | 10.3 |
| 深浅两色 danger / background | 5.1 / 5.4 |

## 改动范围

| 文件 | 改动 |
|---|---|
| `AppTheme.ets` | 新调色板；`ThemeColors` 新增 `accentText`、`accentSoft`、`dangerSoft`，并在注释里写明对比度与用色规则 |
| `ThemeService.ets` | `COMPONENT_THEME` 的 brand/warning/alert/font\*/container 全部换新（原生按钮、开关、滑块、对话框随之变色） |
| `FolderTints.ets` | 四组暖色（沙、赭、橄榄、蓝灰）换成冷色四组：深青、靛蓝、石板、冷青 |
| `VideoCard` / `BrowseListRow` / `RecentMiniCard` | NEW 徽标改用 `accent` + `onAccent`，不再写字面色值 |
| `ContinueCard` | 剩余时长胶囊文字由奶油色改为 `#E9EEF4` |
| `SettingsPage` / `SearchPage` / `HistoryPage` | 危险按钮底改用 `dangerSoft`（原来是 `#3A2320`/`#F7E7E3`/`#24xxxxxx`） |
| `SpeedDialog` / `SourcesPage` / `BrowsePage` | 强调色文字改用 `accentText` |
| `ChapterSheet` | 当前章节高亮底改用 `accentSoft` |
| `PlayerControls` / `PlayerPage` | 倍速选中、播放键、进度、队列「播放中」改用深色调色板（`AppTheme.colors(true)`），不再硬编码 `#E08A2E` |
| `resources/base/element/color.json`、`resources/dark/element/color.json` | 启动窗口底色 `#FFFFFF`/`#000000` → `#F6F8FA`/`#0F1318` |
| `AppScope`、`entry` 的 `background.png`、`foreground.png`、`startIcon.png` | 按图标规范重绘 |

`Typography.ets` 不动：本次只换颜色与图标，不动字号与间距体系。

## 不做

- 不改布局、层级、字号、圆角、间距；
- 不引入自定义字体（图标里的 NX 是资产，不是运行时字体）；
- 不改视频缩略图占位底（`#111111`）与播放器遮罩（`#66000000`、`#33FFFFFF`）——它们属于「视频画面」语境，不是主题色；
- 不动 `#666666` 这类系统对话框按钮色。

## 验收

1. `assembleHap` 构建通过（含 ArkTS 类型检查）。
2. `entry/src/main/ets` 下不再出现旧调色板任何色值：`#14171D`、`#1E222B`、`#262B36`、`#2E3440`、`#9AA1AD`、`#6E6A62`、`#E4DCCD`、`#F2EDE3`、`#F3ECDF`、`#FAF7F1`、`#A85A08`、`#B4761F`、`#E08A2E`、`#E5675C`、`#B83A2E` 及 `FolderTints` 旧四组。
3. 真机走查以下位置（深浅各一次）：桌面图标（深/浅壁纸）、首页继续观看与最近添加、来源行、设置页「删除此来源」、搜索历史「清空」、章节面板选中态、倍速弹窗数值、播放器进度与播放键。
4. 检查点：NEW 徽标在深浅两种主题下都清晰；浅色主题下 `全部`/`查看全部` 一类链接文字不刺眼；深色主题下删除按钮的红字可读；播放器仍保持深色、不与页面主题串色。
