# 播放页双击与设置布局改进

- 日期：2026-12-13
- 范围：播放器双击手势、倍速/比例/方向菜单布局与自动隐藏交互

## 目标

1. 双击画面中间区域暂停/继续播放，左右区域保留现有 ±步长 seek。
2. 倍速、比例、方向菜单从顶部/远处改为**锚定在按钮上方**，并在菜单打开期间暂停控件自动隐藏。

## 非目标

- 不重做整个播放页底栏。
- 不改变自定义倍速对话框的内部逻辑。
- 不改变手势亮度/音量/横向 seek 的算法。

## 方案

### 双击

- 画面按宽度三等分：左 1/3 后退，右 1/3 前进，中间 1/3 播放/暂停。
- 保留 `doubleTapSeekMs` 设置作为左右步长。
- 中间双击显示 OSD「已暂停 / 继续播放」，不切换控制条显隐。

### 设置菜单

- `PlayerControls` 中删除顶部的倍速选项 `Flex`，倍速按钮改用 `bindMenu`，菜单 `placement: Placement.Top`，选项来自 `speedOptions` + 「自定义…」。
- 比例按钮改用 `bindMenu`：自适应 / 填充（裁剪）/ 拉伸；按钮文案显示当前模式。
- 方向按钮改用 `bindMenu`：自动 / 横屏 / 竖屏；按钮文案显示当前模式。
- 菜单的 `onAppear` / `onDisappear` 通过 `onMenuOpenChange(open)` 通知页面；菜单打开时 `scheduleControlsHide()` 不执行，关闭后重新计时。
- 选择菜单项后菜单关闭，选项通过 `onSpeed`、`onScaleMode`、`onOrientationMode` 回调到 `PlayerPage`。

## 组件接口

`PlayerControls` 新增：

```ts
@Prop scaleLabel: string = '自适应';
onMenuOpenChange: (open: boolean) => void = () => {};
onScaleMode: (index: number) => void = () => {};
onOrientationMode: (mode: string) => void = () => {};
```

`PlayerPage` 新增/调整：

- `togglePlayback()`：复用现有播放/暂停逻辑。
- `controlsMenuOpen` 标志与 `onControlsMenuOpen(open)`。
- `setScaleIndex(index)` 与 `setOrientationMode(mode)`，替代仅循环切换。
- 双击按三等分判断，中间调用 `togglePlayback()` 并显示 OSD。

## 验收

- 双击中间暂停/继续，左右双击仍按设置步长 seek。
- 倍速菜单出现在倍速按钮上方；从点击到选择期间控制条不自动消失。
- 比例、方向菜单同样就近弹出，选项与当前状态一致。
- 菜单关闭后自动隐藏计时恢复；退出播放页无残留计时器。
- 真机 PCE-W30 验证。
