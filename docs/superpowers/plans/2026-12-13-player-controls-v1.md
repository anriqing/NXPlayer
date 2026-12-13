# Player Controls Double-Tap & Anchored Menus Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add center double-tap play/pause and move speed/aspect/orientation menus next to their buttons, pausing auto-hide while a menu is open.

**Architecture:** A pure zone helper decides left/center/right double-tap behavior. `PlayerControls` replaces the top speed panel with `bindMenu` anchored to each option button and reports menu open/close to `PlayerPage`; the page suspends its auto-hide timer while a menu is open and exposes explicit scale/orientation setters.

**Tech Stack:** ArkTS / ArkUI, HarmonyOS API 26, hypium local tests.

**Spec:** `docs/superpowers/specs/2026-12-13-player-controls-design.md`

## Global Constraints

- Target SDK API 26; compatible SDK 6.1.1(24); PCE-W30 device verification.
- Do not change brightness/volume/seek gesture algorithms.
- Do not redesign the full player bottom bar.
- Local tests: `hvigorw --mode module -p module=entry@default -p product=default test --no-daemon`.
- Do not commit unless the user asks.

---

### Task 1: Tap zone helper

**Files:**
- Create: `entry/src/main/ets/utils/TapZone.ets`
- Test: `entry/src/test/TapZone.test.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces: `type TapZone = 'back' | 'toggle' | 'forward'`
- Produces: `tapZoneFor(x: number, width: number): TapZone`

- [ ] **Step 1: Write the failing test**

```ts
import { describe, it, expect } from '@ohos/hypium';
import { tapZoneFor } from '../main/ets/utils/TapZone';

export default function tapZoneTest() {
  describe('TapZone', () => {
    it('splitsIntoThirds', 0, () => {
      expect(tapZoneFor(0, 300)).assertEqual('back');
      expect(tapZoneFor(100, 300)).assertEqual('toggle');
      expect(tapZoneFor(150, 300)).assertEqual('toggle');
      expect(tapZoneFor(200, 300)).assertEqual('forward');
      expect(tapZoneFor(300, 300)).assertEqual('forward');
    });
    it('fallsBackToToggleWhenWidthUnknown', 0, () => {
      expect(tapZoneFor(50, 0)).assertEqual('toggle');
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run the local test command above.
Expected: FAIL because `TapZone` does not exist.

- [ ] **Step 3: Implement `TapZone.ets`**

```ts
export type TapZone = 'back' | 'toggle' | 'forward';

export function tapZoneFor(x: number, width: number): TapZone {
  if (!Number.isFinite(width) || width <= 0) {
    return 'toggle';
  }
  const third = width / 3;
  if (x < third) {
    return 'back';
  }
  if (x > width - third) {
    return 'forward';
  }
  return 'toggle';
}
```

- [ ] **Step 4: Run tests and register the suite**

Expected: PASS. Add `import tapZoneTest from './TapZone.test';` and `tapZoneTest();` to `List.test.ets`.

---

### Task 2: Center double-tap play/pause

**Files:**
- Modify: `entry/src/main/ets/pages/PlayerPage.ets`
- Modify: `entry/src/main/ets/components/PlayerOsd.ets`

**Interfaces:**
- Consumes: `tapZoneFor(x, width)` from Task 1.
- Produces: private `togglePlayback(): void`.

- [ ] **Step 1: Add `togglePlayback()`**

Move the existing play/pause logic out of the `onTogglePlay` callback:

```ts
private togglePlayback(): void {
  this.frameStepMode = false;
  if (this.playing) {
    this.engine.pause();
    this.saveProgress(true);
  } else {
    this.engine.play();
  }
}
```

`onTogglePlay` becomes `this.touchControls(); this.togglePlayback();`.

- [ ] **Step 2: Use three zones in the double-tap branch**

Replace the left/right half check with `tapZoneFor(point.x, this.windowWidth)`:

```ts
const zone = tapZoneFor(point.x, this.windowWidth);
if (zone === 'back') {
  this.jump(-step);
  this.showOsd('seek', `« ${Math.round(step / 1000)}s`, -1, 600);
} else if (zone === 'forward') {
  this.jump(step);
  this.showOsd('seek', `${Math.round(step / 1000)}s »`, -1, 600);
} else {
  const wasPlaying = this.playing;
  this.togglePlayback();
  this.showOsd('play', wasPlaying ? '已暂停' : '继续播放', -1, 600);
}
```

- [ ] **Step 3: Add the OSD symbol**

In `PlayerOsd.symbol()`, add:

```ts
if (this.mode === 'play') {
  return '⏯';
}
```

- [ ] **Step 4: Build and verify compile**

Run the local test command and `assembleHap`; both must be successful.

---

### Task 3: Anchored menus in PlayerControls

**Files:**
- Modify: `entry/src/main/ets/components/PlayerControls.ets`

**Interfaces:**
- Consumes: `onSpeed`, `onCustomSpeed`, `onOrientationMode`, `onScaleMode`, `onMenuOpenChange`.
- Produces props/callbacks:
  - `@Prop scaleLabel: string = '自适应'`
  - `onMenuOpenChange: (open: boolean) => void`
  - `onScaleMode: (index: number) => void`
  - `onOrientationMode: (mode: string) => void`

- [ ] **Step 1: Remove the top speed panel**

Delete `@State showSpeedMenu`, the `if (this.showSpeedMenu) { Flex... }` block, and the `onScale`/`onOrientation` callbacks.

- [ ] **Step 2: Add menu builders**

```ts
private speedMenu(): MenuElement[] {
  const items: MenuElement[] = [];
  for (const value of this.speedOptions) {
    items.push({ value: speedLabel(value), action: () => this.onSpeed(value) });
  }
  items.push({ value: '自定义…', action: () => this.onCustomSpeed() });
  return items;
}

private scaleMenu(): MenuElement[] {
  return [
    { value: '自适应', action: () => this.onScaleMode(0) },
    { value: '填充（裁剪）', action: () => this.onScaleMode(1) },
    { value: '拉伸', action: () => this.onScaleMode(2) }
  ];
}

private orientationMenu(): MenuElement[] {
  return [
    { value: '自动', action: () => this.onOrientationMode('auto') },
    { value: '横屏', action: () => this.onOrientationMode('landscape') },
    { value: '竖屏', action: () => this.onOrientationMode('portrait') }
  ];
}

private menuOptions(): MenuOptions {
  return {
    placement: Placement.Top,
    onAppear: () => this.onMenuOpenChange(true),
    onDisappear: () => this.onMenuOpenChange(false)
  };
}
```

- [ ] **Step 3: Bind menus to the bottom buttons**

```ts
Button(`倍速 ${speedLabel(this.currentSpeed)}`)
  .fontSize(12)
  .backgroundColor('#33FFFFFF')
  .onClick(() => this.onMenuOpenChange(true))
  .bindMenu(this.speedMenu(), this.menuOptions())
Button(`比例 ${this.scaleLabel}`)
  .fontSize(12)
  .backgroundColor('#33FFFFFF')
  .onClick(() => this.onMenuOpenChange(true))
  .bindMenu(this.scaleMenu(), this.menuOptions())
Button(`方向 ${this.orientationLabel}`)
  .fontSize(12)
  .backgroundColor('#33FFFFFF')
  .onClick(() => this.onMenuOpenChange(true))
  .bindMenu(this.orientationMenu(), this.menuOptions())
```

- [ ] **Step 4: Build**

Run `assembleHap`; must succeed.

---

### Task 4: Page wiring, auto-hide suspension, explicit setters

**Files:**
- Modify: `entry/src/main/ets/pages/PlayerPage.ets`

**Interfaces:**
- Consumes: Task 3 callbacks.
- Produces: `controlsMenuOpen`, `onControlsMenuOpen(open)`, `setScaleIndex(index)`, `setOrientationMode(mode)`.

- [ ] **Step 1: Add menu-open flag and suspend auto-hide**

```ts
private controlsMenuOpen: boolean = false;

private onControlsMenuOpen(open: boolean): void {
  this.controlsMenuOpen = open;
  if (open) {
    this.clearControlsTimer();
  } else {
    this.scheduleControlsHide();
  }
}
```

In `scheduleControlsHide()`, after `this.clearControlsTimer();` add:

```ts
if (this.controlsMenuOpen) {
  return;
}
```

- [ ] **Step 2: Explicit scale/orientation setters**

Replace `cycleScale()` with:

```ts
private setScaleIndex(index: number): void {
  const modes: media.VideoScaleType[] = [
    media.VideoScaleType.VIDEO_SCALE_TYPE_SCALED_ASPECT,
    media.VideoScaleType.VIDEO_SCALE_TYPE_FIT_CROP,
    media.VideoScaleType.VIDEO_SCALE_TYPE_FIT
  ];
  this.scaleIndex = Math.max(0, Math.min(modes.length - 1, index));
  this.engine.setScale(modes[this.scaleIndex]);
}

private scaleLabelText(): string {
  return ['自适应', '填充', '拉伸'][this.scaleIndex];
}
```

Replace `cycleOrientation()` with:

```ts
private setOrientationMode(mode: PlayerOrientation): void {
  this.orientationMode = mode;
  AppContext.settings.setPlayerOrientation(mode);
  AppContext.settings.save();
  this.windowService.applyOrientation(mode).catch((err: Error) => {
    console.warn(`切换方向失败: ${err.message}`);
  });
  this.showOsd('orientation', `方向：${this.orientationLabelText()}`, -1, 900);
}
```

- [ ] **Step 3: Wire new props/callbacks**

In the `PlayerControls({...})` call add:

```ts
scaleLabel: this.scaleLabelText(),
onMenuOpenChange: (open: boolean) => this.onControlsMenuOpen(open),
```

Replace `onScale`/`onOrientation` with:

```ts
onScaleMode: (index: number) => {
  this.touchControls();
  this.setScaleIndex(index);
},
onOrientationMode: (mode: string) => {
  this.touchControls();
  this.setOrientationMode(mode as PlayerOrientation);
},
```

- [ ] **Step 4: Keep controls visible while the custom speed dialog is open**

In `onCustomSpeed` set `this.controlsMenuOpen = true; this.clearControlsTimer();` before showing the dialog. In `SpeedDialog` `onPick` and `onCancel`, set `this.controlsMenuOpen = false; this.scheduleControlsHide();` after closing.

- [ ] **Step 5: Build and run unit tests**

Both must succeed.

---

### Task 5: Device verification

- [ ] Double-tap center pauses and resumes, with OSD text.
- [ ] Double-tap left/right still seeks by the configured step.
- [ ] Speed menu appears above the speed button; controls do not auto-hide while it is open.
- [ ] Aspect and orientation menus appear above their buttons and select the requested mode.
- [ ] Closing a menu restores auto-hide.
