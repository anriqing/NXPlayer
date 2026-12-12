# NXplayer 第二轮易用性增强 Implementation Plan

> **执行状态：** 2026-12-12 已按本计划完成实现、单元测试、设备测试与真机走查；
> 证据与偏差见《验收记录》第 8 节。

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在现有本地/SMB 播放器上补齐沉浸式播放、手势反馈、文件管理、首页聚合、自动扫描、队列/收藏、可配置倍速、控件重做、视频信息、全局设置与深色主题。

**Architecture:** 先补纯逻辑与持久化服务（设置、元数据、收藏、队列、扫描策略、键迁移），再把服务接入播放器与片库页面，最后统一接入主题与设置中心。所有新数据通过 `AtomicJsonFile` 原子写入，旧数据格式保持兼容。

**Tech Stack:** HarmonyOS API 26 / ArkTS / ArkUI / AVPlayer / XComponent / libsmb2 + libsmbclient / @ohos/hypium。

## Global Constraints

- 目标 SDK API 26，最低 API 24；仅 phone/tablet；不新增 module 权限。
- ArkTS 严格模式：禁止 `any`、对象展开、结构化类型；所有函数参数与返回值显式标注类型；语句以分号结尾。
- 所有新增持久化文件使用 `AtomicJsonFile`，并设置容量上限与损坏回退。
- 不修改 `ProgressStore` / `HistoryStore` / `CoverService` 现有键格式；缺失字段一律取默认值。
- SMB 错误信息不得包含凭据、主机或 `smb://` URL；对外只显示用户可理解的原因。
- 播放中不得运行扫描；扫描在目录之间检查暂停标记。
- 本轮不自动 `git commit`；如需提交由用户明确指示。
- 本地单元测试命令（下称 `UNIT_TEST_CMD`）：

```bash
export PATH="/c/Program Files/Huawei/DevEco Studio/tools/node:/c/Program Files/Huawei/DevEco Studio/jbr/bin:$PATH"
export DEVECO_SDK_HOME="C:/Program Files/Huawei/DevEco Studio/sdk"
"/c/Program Files/Huawei/DevEco Studio/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default -p product=default test --no-daemon
```

- 构建命令（下称 `BUILD_CMD`）：

```bash
export PATH="/c/Program Files/Huawei/DevEco Studio/tools/node:/c/Program Files/Huawei/DevEco Studio/jbr/bin:$PATH"
export DEVECO_SDK_HOME="C:/Program Files/Huawei/DevEco Studio/sdk"
"/c/Program Files/Huawei/DevEco Studio/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon
```

- hdc：`"/c/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe"`。

---

## 文件结构总览

**新增**

```
entry/src/main/ets/common/MediaKeys.ets
entry/src/main/ets/utils/WatchProgress.ets
entry/src/main/ets/service/library/MediaMetaStore.ets
entry/src/main/ets/service/library/FavoritesStore.ets
entry/src/main/ets/service/library/ScanPolicy.ets
entry/src/main/ets/service/library/ScanCoordinator.ets
entry/src/main/ets/service/library/LibraryMutations.ets
entry/src/main/ets/service/play/PlaybackPrefsStore.ets
entry/src/main/ets/service/play/QueueStore.ets
entry/src/main/ets/service/play/PlayerWindowService.ets
entry/src/main/ets/service/theme/AppTheme.ets
entry/src/main/ets/service/theme/ThemeService.ets
entry/src/main/ets/service/smb/SmbProbe.ets
entry/src/main/ets/components/PlayerOsd.ets
entry/src/main/ets/components/MediaInfoSheet.ets
entry/src/main/ets/components/FileActionsSheet.ets
entry/src/main/ets/components/RenameDialog.ets
entry/src/main/ets/components/SpeedDialog.ets
entry/src/main/ets/components/ContinueCard.ets
entry/src/main/ets/components/LibraryRow.ets
entry/src/main/ets/pages/GlobalSettingsPage.ets
entry/src/main/ets/pages/FavoritesPage.ets
entry/src/main/resources/base/media/ic_*.svg
entry/src/test/AppSettings.test.ets
entry/src/test/MediaKeys.test.ets
entry/src/test/WatchProgress.test.ets
entry/src/test/MediaMetaStore.test.ets
entry/src/test/FavoritesStore.test.ets
entry/src/test/PlaybackPrefsStore.test.ets
entry/src/test/QueueStore.test.ets
entry/src/test/ScanPolicy.test.ets
entry/src/test/ThemeResolve.test.ets
entry/src/ohosTest/ets/test/LocalFileOps.test.ets
```

**修改（按任务）**：`AppSettings`、`List.test.ets`、`FrameExtractor`、`ThumbnailService`、`VideoCard`、`HistoryStore`、`CoverService`、`PlaybackQueue`、`RecentAddedScanner`、`RecentAddedPage`、`SearchPage`、`EntryAbility`、`AppContext`、`NavigationRoutes`、`Index`、`SourcesPage`、`BrowsePage`、`HistoryPage`、`SettingsPage`、`PlayerPage`、`PlayerControls`、`PlayerEngine`、`MediaSource`/`LocalSource`/`SmbSource`、`SmbClient`/`Libsmb2Adapter`/`HybridSmbAdapter`、`SourceEditDialog`、`DetailsSheet`、`module.json5`（不新增权限）。

---

## Task 0: 基线验证

**Files:**
- Test: 现有 `entry/src/test/List.test.ets`

**Interfaces:**
- Consumes: 无
- Produces: 基线测试结果；确认 hdc 设备状态。

- [ ] **Step 1: 运行本地单元测试**

Run: `UNIT_TEST_CMD`
Expected: 现有测试全部通过（约 17 个 suite）。

- [ ] **Step 2: 检查设备连接**

Run: `"/c/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe" list targets`
Expected: 输出至少一个设备序列号；若为空，记录“真机走查待设备接入”，继续实现。

- [ ] **Step 3: 记录基线**

在 `docs/验收记录.md` 追加一行「第二轮基线：53bdd17，单元测试通过，设备状态：…」。不提交。

---

## Task 1: AppSettings v2

**Files:**
- Modify: `entry/src/main/ets/service/library/AppSettings.ets`
- Create: `entry/src/test/AppSettings.test.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Consumes: `AtomicJsonFile.read/write`
- Produces:
  - `export type ThemeMode = 'system' | 'light' | 'dark';`
  - `export type PlayerOrientation = 'auto' | 'landscape' | 'portrait';`
  - `export type BrowseSort = 'name' | 'mtime' | 'size';`
  - `AppSettingsData` 新字段（见下）
  - `static normalize(raw: AppSettingsInput | undefined): AppSettingsData`
  - 每个字段一对 `getX()/setX(v)`，setter 只改内存，调用方负责 `save()`

- [ ] **Step 1: 写失败测试**

Create `entry/src/test/AppSettings.test.ets`:

```ts
import { describe, it, expect } from '@ohos/hypium';
import { AppSettings } from '../main/ets/service/library/AppSettings';

export default function appSettingsTest() {
  describe('AppSettings', () => {
    it('defaultsWhenEmpty', 0, () => {
      const d = AppSettings.normalize(undefined);
      expect(d.coverFrameSeconds).assertEqual(10);
      expect(d.themeMode).assertEqual('system');
      expect(d.browseSortMode).assertEqual('name');
      expect(d.browseGridView).assertTrue();
      expect(d.browseOnlyPlayable).assertFalse();
      expect(d.doubleTapSeekMs).assertEqual(10000);
      expect(d.seekStepMs).assertEqual(10000);
      expect(d.defaultSpeed).assertEqual(1);
      expect(d.rememberSpeed).assertFalse();
      expect(d.autoPlayNext).assertTrue();
      expect(d.autoHideControlsMs).assertEqual(3000);
      expect(d.playerOrientation).assertEqual('auto');
    });

    it('keepsLegacyCoverSeconds', 0, () => {
      const d = AppSettings.normalize({ coverFrameSeconds: 42 });
      expect(d.coverFrameSeconds).assertEqual(42);
      expect(d.themeMode).assertEqual('system');
    });

    it('rejectsInvalidValues', 0, () => {
      const d = AppSettings.normalize({
        coverFrameSeconds: -1,
        themeMode: 'neon',
        browseSortMode: 'random',
        doubleTapSeekMs: 1234,
        seekStepMs: 0,
        defaultSpeed: 99,
        autoHideControlsMs: 1,
        playerOrientation: 'diagonal'
      });
      expect(d.coverFrameSeconds).assertEqual(10);
      expect(d.themeMode).assertEqual('system');
      expect(d.browseSortMode).assertEqual('name');
      expect(d.doubleTapSeekMs).assertEqual(10000);
      expect(d.seekStepMs).assertEqual(10000);
      expect(d.defaultSpeed).assertEqual(1);
      expect(d.autoHideControlsMs).assertEqual(3000);
      expect(d.playerOrientation).assertEqual('auto');
    });

    it('roundTripsValidValues', 0, () => {
      const d = AppSettings.normalize({
        coverFrameSeconds: 8,
        themeMode: 'dark',
        browseSortMode: 'mtime',
        browseGridView: false,
        browseOnlyPlayable: true,
        doubleTapSeekMs: 30000,
        seekStepMs: 15000,
        defaultSpeed: 1.25,
        rememberSpeed: true,
        autoPlayNext: false,
        autoHideControlsMs: 6000,
        playerOrientation: 'landscape'
      });
      expect(d.themeMode).assertEqual('dark');
      expect(d.browseSortMode).assertEqual('mtime');
      expect(d.browseGridView).assertFalse();
      expect(d.browseOnlyPlayable).assertTrue();
      expect(d.doubleTapSeekMs).assertEqual(30000);
      expect(d.seekStepMs).assertEqual(15000);
      expect(d.defaultSpeed).assertEqual(1.25);
      expect(d.rememberSpeed).assertTrue();
      expect(d.autoPlayNext).assertFalse();
      expect(d.autoHideControlsMs).assertEqual(6000);
      expect(d.playerOrientation).assertEqual('landscape');
    });
  });
}
```

在 `List.test.ets` 增加：

```ts
import appSettingsTest from './AppSettings.test';
// ...
  appSettingsTest();
```

- [ ] **Step 2: 运行测试确认失败**

Run: `UNIT_TEST_CMD`
Expected: 编译失败，`AppSettings.normalize` 不存在。

- [ ] **Step 3: 实现**

Replace `AppSettings.ets` with:

```ts
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';

export type ThemeMode = 'system' | 'light' | 'dark';
export type PlayerOrientation = 'auto' | 'landscape' | 'portrait';
export type BrowseSort = 'name' | 'mtime' | 'size';

export interface AppSettingsData {
  coverFrameSeconds: number;
  themeMode: ThemeMode;
  browseSortMode: BrowseSort;
  browseGridView: boolean;
  browseOnlyPlayable: boolean;
  doubleTapSeekMs: number;
  seekStepMs: number;
  defaultSpeed: number;
  rememberSpeed: boolean;
  autoPlayNext: boolean;
  autoHideControlsMs: number;
  playerOrientation: PlayerOrientation;
}

export interface AppSettingsInput {
  coverFrameSeconds?: number;
  themeMode?: string;
  browseSortMode?: string;
  browseGridView?: boolean;
  browseOnlyPlayable?: boolean;
  doubleTapSeekMs?: number;
  seekStepMs?: number;
  defaultSpeed?: number;
  rememberSpeed?: boolean;
  autoPlayNext?: boolean;
  autoHideControlsMs?: number;
  playerOrientation?: string;
}

export class AppSettings {
  static readonly DEFAULT_COVER_FRAME_SECONDS: number = 10;
  static readonly MIN_COVER_FRAME_SECONDS: number = 0;
  static readonly MAX_COVER_FRAME_SECONDS: number = 3600;
  static readonly DOUBLE_TAP_OPTIONS: number[] = [5000, 10000, 20000, 30000];
  static readonly SEEK_STEP_OPTIONS: number[] = [5000, 10000, 15000, 30000];
  static readonly AUTO_HIDE_OPTIONS: number[] = [2000, 4000, 6000, 8000];
  static readonly MIN_SPEED: number = 0.25;
  static readonly MAX_SPEED: number = 4;
  static readonly SPEED_STEP: number = 0.25;

  private path: string;
  private data: AppSettingsData;

  constructor(path: string) {
    this.path = path;
    this.data = AppSettings.normalize(undefined);
  }

  static normalize(raw: AppSettingsInput | undefined): AppSettingsData {
    const input: AppSettingsInput = raw === undefined ? {} : raw;
    return {
      coverFrameSeconds: AppSettings.intInRange(input.coverFrameSeconds,
        AppSettings.DEFAULT_COVER_FRAME_SECONDS, AppSettings.MIN_COVER_FRAME_SECONDS,
        AppSettings.MAX_COVER_FRAME_SECONDS),
      themeMode: AppSettings.pickTheme(input.themeMode),
      browseSortMode: AppSettings.pickSort(input.browseSortMode),
      browseGridView: input.browseGridView === undefined ? true : input.browseGridView,
      browseOnlyPlayable: input.browseOnlyPlayable === true,
      doubleTapSeekMs: AppSettings.pickNumber(input.doubleTapSeekMs,
        AppSettings.DOUBLE_TAP_OPTIONS, 10000),
      seekStepMs: AppSettings.pickNumber(input.seekStepMs, AppSettings.SEEK_STEP_OPTIONS, 10000),
      defaultSpeed: AppSettings.pickSpeed(input.defaultSpeed),
      rememberSpeed: input.rememberSpeed === true,
      autoPlayNext: input.autoPlayNext === undefined ? true : input.autoPlayNext,
      autoHideControlsMs: AppSettings.pickNumber(input.autoHideControlsMs,
        AppSettings.AUTO_HIDE_OPTIONS, 3000),
      playerOrientation: AppSettings.pickOrientation(input.playerOrientation)
    };
  }

  private static intInRange(value: number | undefined, fallback: number, min: number, max: number): number {
    if (value === undefined || !Number.isFinite(value)) {
      return fallback;
    }
    const n = Math.floor(value);
    return n < min || n > max ? fallback : n;
  }

  private static pickTheme(value: string | undefined): ThemeMode {
    return value === 'light' || value === 'dark' ? value : 'system';
  }

  private static pickSort(value: string | undefined): BrowseSort {
    return value === 'mtime' || value === 'size' ? value : 'name';
  }

  private static pickOrientation(value: string | undefined): PlayerOrientation {
    return value === 'landscape' || value === 'portrait' ? value : 'auto';
  }

  private static pickNumber(value: number | undefined, options: number[], fallback: number): number {
    if (value === undefined) {
      return fallback;
    }
    return options.includes(value) ? value : fallback;
  }

  private static pickSpeed(value: number | undefined): number {
    if (value === undefined || !Number.isFinite(value) || value < AppSettings.MIN_SPEED ||
      value > AppSettings.MAX_SPEED) {
      return 1;
    }
    return Math.round(value / AppSettings.SPEED_STEP) * AppSettings.SPEED_STEP;
  }

  load(): void {
    let raw: AppSettingsInput = {};
    try {
      raw = AtomicJsonFile.read<AppSettingsInput>(this.path, {});
    } catch (e) {
      raw = {};
    }
    this.data = AppSettings.normalize(raw);
  }

  save(): void {
    const slash = this.path.lastIndexOf('/');
    if (slash > 0) {
      AtomicJsonFile.ensureDir(this.path.substring(0, slash));
    }
    AtomicJsonFile.write(this.path, this.data);
  }

  getCoverFrameSeconds(): number { return this.data.coverFrameSeconds; }
  setCoverFrameSeconds(v: number): void {
    this.data.coverFrameSeconds = AppSettings.intInRange(v,
      AppSettings.DEFAULT_COVER_FRAME_SECONDS, AppSettings.MIN_COVER_FRAME_SECONDS,
      AppSettings.MAX_COVER_FRAME_SECONDS);
  }

  getThemeMode(): ThemeMode { return this.data.themeMode; }
  setThemeMode(v: ThemeMode): void { this.data.themeMode = v; }

  getBrowseSortMode(): BrowseSort { return this.data.browseSortMode; }
  setBrowseSortMode(v: BrowseSort): void { this.data.browseSortMode = v; }

  getBrowseGridView(): boolean { return this.data.browseGridView; }
  setBrowseGridView(v: boolean): void { this.data.browseGridView = v; }

  getBrowseOnlyPlayable(): boolean { return this.data.browseOnlyPlayable; }
  setBrowseOnlyPlayable(v: boolean): void { this.data.browseOnlyPlayable = v; }

  getDoubleTapSeekMs(): number { return this.data.doubleTapSeekMs; }
  setDoubleTapSeekMs(v: number): void {
    this.data.doubleTapSeekMs = AppSettings.pickNumber(v, AppSettings.DOUBLE_TAP_OPTIONS, 10000);
  }

  getSeekStepMs(): number { return this.data.seekStepMs; }
  setSeekStepMs(v: number): void {
    this.data.seekStepMs = AppSettings.pickNumber(v, AppSettings.SEEK_STEP_OPTIONS, 10000);
  }

  getDefaultSpeed(): number { return this.data.defaultSpeed; }
  setDefaultSpeed(v: number): void { this.data.defaultSpeed = AppSettings.pickSpeed(v); }

  getRememberSpeed(): boolean { return this.data.rememberSpeed; }
  setRememberSpeed(v: boolean): void { this.data.rememberSpeed = v; }

  getAutoPlayNext(): boolean { return this.data.autoPlayNext; }
  setAutoPlayNext(v: boolean): void { this.data.autoPlayNext = v; }

  getAutoHideControlsMs(): number { return this.data.autoHideControlsMs; }
  setAutoHideControlsMs(v: number): void {
    this.data.autoHideControlsMs = AppSettings.pickNumber(v, AppSettings.AUTO_HIDE_OPTIONS, 3000);
  }

  getPlayerOrientation(): PlayerOrientation { return this.data.playerOrientation; }
  setPlayerOrientation(v: PlayerOrientation): void { this.data.playerOrientation = v; }
}
```

- [ ] **Step 4: 运行测试确认通过**

Run: `UNIT_TEST_CMD`
Expected: `AppSettings` 4 条用例通过，其余套件不回归。

---

## Task 2: MediaKeys 与 WatchProgress

**Files:**
- Create: `entry/src/main/ets/common/MediaKeys.ets`
- Create: `entry/src/main/ets/utils/WatchProgress.ets`
- Create: `entry/src/test/MediaKeys.test.ets`
- Create: `entry/src/test/WatchProgress.test.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces:
  - `mediaKey(sourceId: string, path: string): string`
  - `metaKey(sourceId: string, path: string, size: number): string`
  - `ratioOf(positionMs: number, durationMs: number): number`
  - `remainingMs(positionMs: number, durationMs: number): number`
  - `isFinished(positionMs: number, durationMs: number): boolean`
  - `isContinueWatching(positionMs: number, durationMs: number): boolean`
  - `remainingLabel(positionMs: number, durationMs: number): string`

- [ ] **Step 1: 写失败测试**

`MediaKeys.test.ets`:

```ts
import { describe, it, expect } from '@ohos/hypium';
import { mediaKey, metaKey } from '../main/ets/common/MediaKeys';

export default function mediaKeysTest() {
  describe('MediaKeys', () => {
    it('separatesWithNul', 0, () => {
      expect(mediaKey('s', 'a/b.mkv')).assertEqual(`s${String.fromCharCode(0)}a/b.mkv`);
      expect(metaKey('s', 'a/b.mkv', 10))
        .assertEqual(`s${String.fromCharCode(0)}a/b.mkv${String.fromCharCode(0)}10`);
    });
  });
}
```

`WatchProgress.test.ets`:

```ts
import { describe, it, expect } from '@ohos/hypium';
import {
  ratioOf, remainingMs, isFinished, isContinueWatching, remainingLabel
} from '../main/ets/utils/WatchProgress';

export default function watchProgressTest() {
  describe('WatchProgress', () => {
    it('ratio', 0, () => {
      expect(ratioOf(250, 1000)).assertEqual(0.25);
      expect(ratioOf(-1, 1000)).assertEqual(0);
      expect(ratioOf(2000, 1000)).assertEqual(1);
      expect(ratioOf(1, 0)).assertEqual(0);
    });
    it('remaining', 0, () => {
      expect(remainingMs(250, 1000)).assertEqual(750);
      expect(remainingMs(2000, 1000)).assertEqual(0);
    });
    it('finishedAtMargin', 0, () => {
      expect(isFinished(970000, 1000000)).assertTrue();
      expect(isFinished(960000, 1000000)).assertTrue();
      expect(isFinished(900000, 1000000)).assertFalse();
      expect(isFinished(0, 0)).assertFalse();
    });
    it('continueWatching', 0, () => {
      expect(isContinueWatching(60000, 600000)).assertTrue();
      expect(isContinueWatching(5000, 600000)).assertFalse();
      expect(isContinueWatching(590000, 600000)).assertFalse();
    });
    it('labels', 0, () => {
      expect(remainingLabel(0, 1800000)).assertEqual('剩 30 分钟');
      expect(remainingLabel(0, 45000)).assertEqual('剩 45 秒');
      expect(remainingLabel(1799000, 1800000)).assertEqual('剩 1 秒');
    });
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `UNIT_TEST_CMD`
Expected: 模块不存在，编译失败。

- [ ] **Step 3: 实现**

`MediaKeys.ets`:

```ts
const SEP: string = String.fromCharCode(0);

export function mediaKey(sourceId: string, path: string): string {
  return `${sourceId}${SEP}${path}`;
}

export function metaKey(sourceId: string, path: string, size: number): string {
  return `${sourceId}${SEP}${path}${SEP}${size}`;
}
```

`WatchProgress.ets`:

```ts
import { Limits } from '../common/Constants';

export function ratioOf(positionMs: number, durationMs: number): number {
  if (durationMs <= 0) {
    return 0;
  }
  return Math.max(0, Math.min(1, positionMs / durationMs));
}

export function remainingMs(positionMs: number, durationMs: number): number {
  if (durationMs <= 0) {
    return 0;
  }
  return Math.max(0, durationMs - Math.max(0, positionMs));
}

export function isFinished(positionMs: number, durationMs: number): boolean {
  if (durationMs <= 0) {
    return false;
  }
  return remainingMs(positionMs, durationMs) <= Limits.RESUME_END_MARGIN_MS ||
    ratioOf(positionMs, durationMs) >= 0.95;
}

export function isContinueWatching(positionMs: number, durationMs: number): boolean {
  return positionMs >= Limits.RESUME_MIN_POS_MS && !isFinished(positionMs, durationMs);
}

export function remainingLabel(positionMs: number, durationMs: number): string {
  const rest = remainingMs(positionMs, durationMs);
  if (rest <= 0) {
    return '已看完';
  }
  const seconds = Math.ceil(rest / 1000);
  if (seconds < 60) {
    return `剩 ${seconds} 秒`;
  }
  const minutes = Math.ceil(seconds / 60);
  return `剩 ${minutes} 分钟`;
}
```

Register both in `List.test.ets`.

- [ ] **Step 4: 运行测试确认通过**

Run: `UNIT_TEST_CMD`
Expected: 新增用例通过。

---

## Task 3: MediaMetaStore、FrameExtractor.probe、缩略图元数据

**Files:**
- Create: `entry/src/main/ets/service/library/MediaMetaStore.ets`
- Create: `entry/src/test/MediaMetaStore.test.ets`
- Modify: `entry/src/main/ets/service/media/FrameExtractor.ets`
- Modify: `entry/src/main/ets/service/thumb/ThumbnailService.ets`
- Modify: `entry/src/main/ets/components/VideoCard.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces:
  - `export interface MediaMeta { durationMs: number; width?: number; height?: number; updatedAt: number; }`
  - `MediaMetaStore.get(sourceId, path, size): MediaMeta | undefined`
  - `MediaMetaStore.put(sourceId, path, size, meta): void`
  - `MediaMetaStore.remove/removeBySource`
  - `FrameExtractor.probe(target): Promise<MediaProbe>`，`MediaProbe { durationMs, width, height }`
  - `ThumbnailService.setMetaSink((item: MediaItem, meta: MediaProbe) => void): void`
  - `ThumbnailService.cachedPath(sourceId: string, path: string): Promise<string>`（返回 file URI 或 ''）
  - `ThumbnailService.remove(sourceId: string, path: string): Promise<void>`
  - `ThumbnailService.request(source, item, (uri: string, meta?: MediaProbe) => void)`

- [ ] **Step 1: 写失败测试**

`MediaMetaStore.test.ets`:

```ts
import { describe, it, expect } from '@ohos/hypium';
import { MediaMetaStore } from '../main/ets/service/library/MediaMetaStore';

export default function mediaMetaStoreTest() {
  describe('MediaMetaStore', () => {
    it('putGetBySize', 0, () => {
      const store = new MediaMetaStore('');
      store.put('s', 'a.mkv', 10, { durationMs: 1000, width: 1920, height: 1080, updatedAt: 1 });
      expect(store.get('s', 'a.mkv', 10)?.durationMs).assertEqual(1000);
      expect(store.get('s', 'a.mkv', 11) === undefined).assertTrue();
    });
    it('removeBySource', 0, () => {
      const store = new MediaMetaStore('');
      store.put('s', 'a', 1, { durationMs: 1, updatedAt: 1 });
      store.put('t', 'b', 1, { durationMs: 1, updatedAt: 1 });
      store.removeBySource('s');
      expect(store.get('s', 'a', 1) === undefined).assertTrue();
      expect(store.get('t', 'b', 1)?.durationMs).assertEqual(1);
    });
    it('capsEntries', 0, () => {
      const store = new MediaMetaStore('');
      for (let i = 0; i < 5002; i++) {
        store.put('s', `f${i}`, 1, { durationMs: 1, updatedAt: i });
      }
      expect(store.size()).assertEqual(5000);
      expect(store.get('s', 'f0', 1) === undefined).assertTrue();
      expect(store.get('s', 'f5001', 1)?.durationMs).assertEqual(1);
    });
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `UNIT_TEST_CMD`
Expected: 模块不存在。

- [ ] **Step 3: 实现 MediaMetaStore**

```ts
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { metaKey } from '../../common/MediaKeys';

export interface MediaMeta {
  durationMs: number;
  width?: number;
  height?: number;
  updatedAt: number;
}

export class MediaMetaStore {
  static readonly MAX_ENTRIES: number = 5000;
  private path: string;
  private data: Map<string, MediaMeta> = new Map();

  constructor(path: string) {
    this.path = path;
  }

  load(): void {
    this.data.clear();
    if (this.path === '') {
      return;
    }
    const raw = AtomicJsonFile.read<Record<string, MediaMeta>>(this.path, {});
    for (const key of Object.keys(raw)) {
      this.data.set(key, raw[key]);
    }
    this.trim();
  }

  save(): void {
    if (this.path === '') {
      return;
    }
    const dir = this.path.substring(0, this.path.lastIndexOf('/'));
    if (dir !== '') {
      AtomicJsonFile.ensureDir(dir);
    }
    const obj: Record<string, MediaMeta> = {};
    this.data.forEach((value: MediaMeta, key: string) => {
      obj[key] = value;
    });
    AtomicJsonFile.write(this.path, obj);
  }

  get(sourceId: string, path: string, size: number): MediaMeta | undefined {
    return this.data.get(metaKey(sourceId, path, size));
  }

  put(sourceId: string, path: string, size: number, meta: MediaMeta): void {
    const key = metaKey(sourceId, path, size);
    this.data.delete(key);
    this.data.set(key, meta);
    this.trim();
  }

  remove(sourceId: string, path: string, size: number): void {
    this.data.delete(metaKey(sourceId, path, size));
  }

  removeBySource(sourceId: string): void {
    const prefix = `${sourceId}${String.fromCharCode(0)}`;
    const keys: string[] = [];
    this.data.forEach((_v: MediaMeta, key: string) => {
      if (key.startsWith(prefix)) {
        keys.push(key);
      }
    });
    for (const key of keys) {
      this.data.delete(key);
    }
  }

  size(): number {
    return this.data.size;
  }

  private trim(): void {
    while (this.data.size > MediaMetaStore.MAX_ENTRIES) {
      const first = this.data.keys().next();
      if (first.done === true) {
        return;
      }
      this.data.delete(first.value);
    }
  }
}
```

- [ ] **Step 4: 扩展 FrameExtractor**

Add interface and `probe`, make `duration` delegate:

```ts
export interface MediaProbe {
  durationMs: number;
  width: number;
  height: number;
}

static async probe(target: PlaybackTarget): Promise<MediaProbe> {
  const extractor = await media.createAVMetadataExtractor();
  try {
    return await withTimeout((async (): Promise<MediaProbe> => {
      if (target.kind === TargetKind.HTTP) {
        await extractor.setUrlSource(target.url);
      } else {
        extractor.fdSrc = { fd: target.fd };
      }
      const meta = await extractor.fetchMetadata();
      const duration = meta.duration === undefined ? 0 : Number(meta.duration);
      const width = meta.videoWidth === undefined ? 0 : Number(meta.videoWidth);
      const height = meta.videoHeight === undefined ? 0 : Number(meta.videoHeight);
      return {
        durationMs: Number.isFinite(duration) ? duration : 0,
        width: Number.isFinite(width) ? width : 0,
        height: Number.isFinite(height) ? height : 0
      };
    })(), Limits.DURATION_TIMEOUT_MS, '读取元数据');
  } finally {
    try {
      await extractor.release();
    } catch (e) {
    }
  }
}

static async duration(target: PlaybackTarget): Promise<number> {
  return (await FrameExtractor.probe(target)).durationMs;
}
```

- [ ] **Step 5: 扩展 ThumbnailService**

Add types and fields:

```ts
export type ThumbReady = (uri: string, meta?: MediaProbe) => void;

interface ThumbResult {
  uri: string;
  meta: MediaProbe;
}
```

Change `pending` to `Map<string, ThumbReady[]>`, add:

```ts
private metaSink: ((item: MediaItem, meta: MediaProbe) => void) | undefined = undefined;
private suppressed: Set<string> = new Set();

setMetaSink(sink: (item: MediaItem, meta: MediaProbe) => void): void {
  this.metaSink = sink;
}

async cachedPath(sourceId: string, path: string): Promise<string> {
  const dir = this.dir();
  if (dir === '') {
    return '';
  }
  const hash = await sha1Hex(`v3|${sourceId}\u0000${path}`);
  const file = `${dir}/${hash}.jpg`;
  try {
    return fs.accessSync(file) ? fileUri.getUriFromPath(file) : '';
  } catch (e) {
    return '';
  }
}

async remove(sourceId: string, path: string): Promise<void> {
  const dir = this.dir();
  if (dir === '') {
    return;
  }
  const hash = await sha1Hex(`v3|${sourceId}\u0000${path}`);
  this.suppressed.add(hash);
  this.pending.delete(hash);
  const file = `${dir}/${hash}.jpg`;
  try {
    if (fs.accessSync(file)) {
      fs.unlinkSync(file);
    }
  } catch (e) {
  }
}
```

In `request(...)`, change signature to `onReady: ThumbReady` and delete suppression: `this.suppressed.delete(hash);` before enqueue.

Change `generate` to return `ThumbResult`; `generateStep` returns `ThumbResult`:

```ts
private async generate(job: QueueItem): Promise<ThumbResult> { ... }
private async generateStep(job: QueueItem, target: PlaybackTarget, state: JobState): Promise<ThumbResult> {
  let probe: MediaProbe = { durationMs: 0, width: 0, height: 0 };
  try {
    probe = await FrameExtractor.probe(target);
  } catch (e) {
  }
  const position = this.defaultPosition(probe.durationMs);
  const pm = await this.extractWithFallback(target, position, probe.durationMs);
  this.keep(state, pm);
  if (this.suppressed.has(job.hash)) {
    return { uri: '', meta: probe };
  }
  if (probe.durationMs > 0 && this.metaSink !== undefined) {
    this.metaSink(job.item, probe);
  }
  // ...pack/write...
  return { uri: fileUri.getUriFromPath(path), meta: probe };
}
```

`pump`:

```ts
let result: ThumbResult = { uri: '', meta: { durationMs: 0, width: 0, height: 0 } };
try {
  result = await this.generate(job);
} catch (e) {
}
this.resolve(job.hash, result.uri, result.meta);
```

`resolve(hash, uri, meta)` passes `meta` to callbacks.

- [ ] **Step 6: 更新 VideoCard 调用**

Add `@State localDurationMs: number = 0;` and change request callback:

```ts
AppContext.thumb.request(this.source, this.item, (path: string, meta?: MediaProbe) => {
  if (this.active) {
    this.localThumb = path;
    if (meta !== undefined && meta.durationMs > 0) {
      this.localDurationMs = meta.durationMs;
    }
  }
});
```

Duration badge condition becomes:

```ts
const duration = this.item.durationMs !== undefined && this.item.durationMs > 0
  ? this.item.durationMs : this.localDurationMs;
if (duration > 0) { Text(TimeFormat.duration(duration))... }
```

- [ ] **Step 7: 运行测试并编译**

Run: `UNIT_TEST_CMD`
Expected: `MediaMetaStore` 3 条用例通过；编译无错误。

---

## Task 4: 收藏、按片倍速、历史与封面辅助方法

**Files:**
- Create: `entry/src/main/ets/service/library/FavoritesStore.ets`
- Create: `entry/src/main/ets/service/play/PlaybackPrefsStore.ets`
- Create: `entry/src/test/FavoritesStore.test.ets`
- Create: `entry/src/test/PlaybackPrefsStore.test.ets`
- Modify: `entry/src/main/ets/service/play/HistoryStore.ets`
- Modify: `entry/src/main/ets/service/thumb/CoverService.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- `FavoriteEntry { sourceId; path; name; size; addedAt }`
- `FavoritesStore.list/has/add/remove/toggle/removeBySource/renamePath/size`
- `PlaybackPrefsStore.get(speed)/put/remove/removeBySource/renamePath/size`
- `HistoryStore.clear(): void`、`HistoryStore.renamePath(sourceId, oldPath, newPath, name): void`
- `CoverService.moveKey(oldKey, newKey): Promise<void>`

- [ ] **Step 1: 写失败测试**

`FavoritesStore.test.ets`:

```ts
import { describe, it, expect } from '@ohos/hypium';
import { FavoritesStore } from '../main/ets/service/library/FavoritesStore';

export default function favoritesStoreTest() {
  describe('FavoritesStore', () => {
    it('toggleAndDedupe', 0, () => {
      const store = new FavoritesStore('');
      const e = { sourceId: 's', path: 'a.mkv', name: 'a.mkv', size: 1, addedAt: 10 };
      expect(store.toggle(e)).assertTrue();
      expect(store.size()).assertEqual(1);
      expect(store.toggle(e)).assertFalse();
      expect(store.size()).assertEqual(0);
    });
    it('renameAndRemoveBySource', 0, () => {
      const store = new FavoritesStore('');
      store.add({ sourceId: 's', path: 'a.mkv', name: 'a.mkv', size: 1, addedAt: 10 });
      store.add({ sourceId: 't', path: 'b.mkv', name: 'b.mkv', size: 1, addedAt: 11 });
      store.renamePath('s', 'a.mkv', 'dir/b.mkv', 'b.mkv');
      expect(store.has('s', 'a.mkv')).assertFalse();
      expect(store.has('s', 'dir/b.mkv')).assertTrue();
      store.removeBySource('s');
      expect(store.size()).assertEqual(1);
    });
    it('sortsNewestFirst', 0, () => {
      const store = new FavoritesStore('');
      store.add({ sourceId: 's', path: 'old', name: 'old', size: 1, addedAt: 10 });
      store.add({ sourceId: 's', path: 'new', name: 'new', size: 1, addedAt: 20 });
      expect(store.list()[0].path).assertEqual('new');
    });
  });
}
```

`PlaybackPrefsStore.test.ets`:

```ts
import { describe, it, expect } from '@ohos/hypium';
import { PlaybackPrefsStore } from '../main/ets/service/play/PlaybackPrefsStore';

export default function playbackPrefsStoreTest() {
  describe('PlaybackPrefsStore', () => {
    it('clampsSpeed', 0, () => {
      const store = new PlaybackPrefsStore('');
      store.put('s', 'a', 9);
      expect(store.get('s', 'a')).assertEqual(4);
      store.put('s', 'b', 0.1);
      expect(store.get('s', 'b')).assertEqual(0.25);
      store.put('s', 'c', 1.3);
      expect(store.get('s', 'c')).assertEqual(1.25);
    });
    it('renamePath', 0, () => {
      const store = new PlaybackPrefsStore('');
      store.put('s', 'a', 1.5);
      store.renamePath('s', 'a', 'b');
      expect(store.get('s', 'a') === undefined).assertTrue();
      expect(store.get('s', 'b')).assertEqual(1.5);
    });
  });
}
```

Add imports/calls to `List.test.ets`.

- [ ] **Step 2: 运行测试确认失败**

Run: `UNIT_TEST_CMD`
Expected: 模块不存在。

- [ ] **Step 3: 实现 FavoritesStore**

```ts
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { mediaKey } from '../../common/MediaKeys';

export interface FavoriteEntry {
  sourceId: string;
  path: string;
  name: string;
  size: number;
  addedAt: number;
}

export class FavoritesStore {
  static readonly MAX_ENTRIES: number = 2000;
  private path: string;
  private data: Map<string, FavoriteEntry> = new Map();

  constructor(path: string) {
    this.path = path;
  }

  load(): void {
    this.data.clear();
    if (this.path === '') {
      return;
    }
    const raw = AtomicJsonFile.read<Record<string, FavoriteEntry>>(this.path, {});
    for (const key of Object.keys(raw)) {
      this.data.set(key, raw[key]);
    }
    this.trim();
  }

  save(): void {
    if (this.path === '') {
      return;
    }
    const dir = this.path.substring(0, this.path.lastIndexOf('/'));
    if (dir !== '') {
      AtomicJsonFile.ensureDir(dir);
    }
    const obj: Record<string, FavoriteEntry> = {};
    this.data.forEach((value: FavoriteEntry, key: string) => {
      obj[key] = value;
    });
    AtomicJsonFile.write(this.path, obj);
  }

  list(): FavoriteEntry[] {
    const out: FavoriteEntry[] = [];
    this.data.forEach((value: FavoriteEntry) => {
      out.push(value);
    });
    out.sort((a: FavoriteEntry, b: FavoriteEntry) => b.addedAt - a.addedAt);
    return out;
  }

  has(sourceId: string, path: string): boolean {
    return this.data.has(mediaKey(sourceId, path));
  }

  add(entry: FavoriteEntry): void {
    const key = mediaKey(entry.sourceId, entry.path);
    this.data.delete(key);
    this.data.set(key, entry);
    this.trim();
  }

  remove(sourceId: string, path: string): void {
    this.data.delete(mediaKey(sourceId, path));
  }

  toggle(entry: FavoriteEntry): boolean {
    const key = mediaKey(entry.sourceId, entry.path);
    if (this.data.has(key)) {
      this.data.delete(key);
      return false;
    }
    this.add(entry);
    return true;
  }

  removeBySource(sourceId: string): void {
    const prefix = `${sourceId}${String.fromCharCode(0)}`;
    const keys: string[] = [];
    this.data.forEach((_v: FavoriteEntry, key: string) => {
      if (key.startsWith(prefix)) {
        keys.push(key);
      }
    });
    for (const key of keys) {
      this.data.delete(key);
    }
  }

  renamePath(sourceId: string, oldPath: string, newPath: string, name: string): void {
    const oldKey = mediaKey(sourceId, oldPath);
    const entry = this.data.get(oldKey);
    if (entry === undefined) {
      return;
    }
    this.data.delete(oldKey);
    entry.path = newPath;
    entry.name = name;
    this.data.set(mediaKey(sourceId, newPath), entry);
  }

  size(): number {
    return this.data.size;
  }

  private trim(): void {
    if (this.data.size <= FavoritesStore.MAX_ENTRIES) {
      return;
    }
    const entries = this.list();
    const keep = new Set<string>();
    for (let i = 0; i < FavoritesStore.MAX_ENTRIES; i++) {
      keep.add(mediaKey(entries[i].sourceId, entries[i].path));
    }
    const stale: string[] = [];
    this.data.forEach((_v: FavoriteEntry, key: string) => {
      if (!keep.has(key)) {
        stale.push(key);
      }
    });
    for (const key of stale) {
      this.data.delete(key);
    }
  }
}
```

- [ ] **Step 4: 实现 PlaybackPrefsStore**

```ts
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { mediaKey } from '../../common/MediaKeys';
import { AppSettings } from '../library/AppSettings';

export interface PlaybackPref {
  speed: number;
  updatedAt: number;
}

export class PlaybackPrefsStore {
  static readonly MAX_ENTRIES: number = 2000;
  private path: string;
  private data: Map<string, PlaybackPref> = new Map();

  constructor(path: string) {
    this.path = path;
  }

  load(): void {
    this.data.clear();
    if (this.path === '') {
      return;
    }
    const raw = AtomicJsonFile.read<Record<string, PlaybackPref>>(this.path, {});
    for (const key of Object.keys(raw)) {
      this.data.set(key, raw[key]);
    }
    this.trim();
  }

  save(): void {
    if (this.path === '') {
      return;
    }
    const dir = this.path.substring(0, this.path.lastIndexOf('/'));
    if (dir !== '') {
      AtomicJsonFile.ensureDir(dir);
    }
    const obj: Record<string, PlaybackPref> = {};
    this.data.forEach((value: PlaybackPref, key: string) => {
      obj[key] = value;
    });
    AtomicJsonFile.write(this.path, obj);
  }

  get(sourceId: string, path: string): number | undefined {
    const pref = this.data.get(mediaKey(sourceId, path));
    return pref === undefined ? undefined : pref.speed;
  }

  put(sourceId: string, path: string, speed: number): void {
    const clamped = Math.min(AppSettings.MAX_SPEED,
      Math.max(AppSettings.MIN_SPEED, Math.round(speed / AppSettings.SPEED_STEP) *
        AppSettings.SPEED_STEP));
    const key = mediaKey(sourceId, path);
    this.data.delete(key);
    this.data.set(key, { speed: clamped, updatedAt: Date.now() });
    this.trim();
  }

  remove(sourceId: string, path: string): void {
    this.data.delete(mediaKey(sourceId, path));
  }

  removeBySource(sourceId: string): void {
    const prefix = `${sourceId}${String.fromCharCode(0)}`;
    const keys: string[] = [];
    this.data.forEach((_v: PlaybackPref, key: string) => {
      if (key.startsWith(prefix)) {
        keys.push(key);
      }
    });
    for (const key of keys) {
      this.data.delete(key);
    }
  }

  renamePath(sourceId: string, oldPath: string, newPath: string): void {
    const oldKey = mediaKey(sourceId, oldPath);
    const pref = this.data.get(oldKey);
    if (pref === undefined) {
      return;
    }
    this.data.delete(oldKey);
    this.data.set(mediaKey(sourceId, newPath), pref);
  }

  size(): number {
    return this.data.size;
  }

  private trim(): void {
    while (this.data.size > PlaybackPrefsStore.MAX_ENTRIES) {
      const first = this.data.keys().next();
      if (first.done === true) {
        return;
      }
      this.data.delete(first.value);
    }
  }
}
```

- [ ] **Step 5: 扩展 HistoryStore**

Add:

```ts
clear(): void {
  this.data.clear();
}

renamePath(sourceId: string, oldPath: string, newPath: string, name: string): void {
  const oldKey = HistoryStore.keyOf(sourceId, oldPath);
  const entry = this.data.get(oldKey);
  if (entry === undefined) {
    return;
  }
  this.data.delete(oldKey);
  entry.path = newPath;
  entry.name = name;
  this.data.set(HistoryStore.keyOf(sourceId, newPath), entry);
  this.trim();
}
```

- [ ] **Step 6: 扩展 CoverService**

Add:

```ts
async moveKey(oldKey: string, newKey: string): Promise<void> {
  if (oldKey === newKey) {
    return;
  }
  const meta = this.data.get(oldKey);
  if (meta === undefined) {
    return;
  }
  let coverPath = meta.coverPath;
  const dir = this.dir();
  try {
    if (fs.accessSync(meta.coverPath)) {
      const name = await sha1Hex(newKey);
      coverPath = `${dir}/${name}-${meta.updatedAt}.jpg`;
      fs.renameSync(meta.coverPath, coverPath);
    }
  } catch (e) {
    coverPath = meta.coverPath;
  }
  this.data.delete(oldKey);
  this.data.set(newKey, {
    coverPath: coverPath,
    coverTimeMs: meta.coverTimeMs,
    origin: meta.origin,
    updatedAt: meta.updatedAt
  });
  this.save();
}
```

- [ ] **Step 7: 运行测试**

Run: `UNIT_TEST_CMD`
Expected: 收藏与倍速用例通过，历史/封面编译无错误。

---

## Task 5: 队列持久化与重排

**Files:**
- Modify: `entry/src/main/ets/service/play/PlaybackQueue.ets`
- Create: `entry/src/main/ets/service/play/QueueStore.ets`
- Create: `entry/src/test/QueueStore.test.ets`
- Modify: `entry/src/test/PlaybackQueue.test.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- `QueueSnapshot { items: QueueItem[]; index: number }`
- `PlaybackQueue.snapshot()/restore(snapshot)/move(from,to)/insert(item,index)/removeBySource/removePath/renamePath/setChangeListener`
- `QueueStore.load(): QueueSnapshot`、`QueueStore.save(snapshot)`、`QueueStore.normalize(raw): QueueSnapshot`

- [ ] **Step 1: 写失败测试**

在 `PlaybackQueue.test.ets` 增加：

```ts
it('snapshotRestore', 0, () => {
  const queue = new PlaybackQueue();
  queue.set([q('a'), q('b'), q('c')], 1);
  const snap = queue.snapshot();
  const restored = new PlaybackQueue();
  restored.restore(snap);
  expect(restored.current()?.name).assertEqual('b');
  expect(restored.currentIndex()).assertEqual(1);
});

it('moveKeepsCurrent', 0, () => {
  const queue = new PlaybackQueue();
  queue.set([q('a'), q('b'), q('c')], 1);
  queue.move(1, 0);
  expect(queue.list().map((i: QueueItem) => i.name)).assertDeepEquals(['b', 'a', 'c']);
  expect(queue.current()?.name).assertEqual('b');
  expect(queue.currentIndex()).assertEqual(0);
});

it('removeBySourceAndPath', 0, () => {
  const queue = new PlaybackQueue();
  queue.set([
    { sourceId: 's', path: 'a', name: 'a', size: 1 },
    { sourceId: 't', path: 'b', name: 'b', size: 1 }
  ], 0);
  queue.removeBySource('t');
  expect(queue.list().length).assertEqual(1);
  queue.removePath('s', 'a');
  expect(queue.list().length).assertEqual(0);
});
```

`QueueStore.test.ets`:

```ts
import { describe, it, expect } from '@ohos/hypium';
import { QueueStore } from '../main/ets/service/play/QueueStore';

export default function queueStoreTest() {
  describe('QueueStore', () => {
    it('normalizesCorrupt', 0, () => {
      const snap = QueueStore.normalize(undefined);
      expect(snap.items.length).assertEqual(0);
      expect(snap.index).assertEqual(-1);
      const bad = QueueStore.normalize({ items: [{ sourceId: 1 }], index: 99 });
      expect(bad.items.length).assertEqual(0);
      expect(bad.index).assertEqual(-1);
    });
    it('clampsIndex', 0, () => {
      const snap = QueueStore.normalize({
        items: [
          { sourceId: 's', path: 'a', name: 'a', size: 1 },
          { sourceId: 's', path: 'b', name: 'b', size: 2 }
        ],
        index: 99
      });
      expect(snap.index).assertEqual(1);
      const neg = QueueStore.normalize({
        items: [{ sourceId: 's', path: 'a', name: 'a', size: 1 }], index: -5
      });
      expect(neg.index).assertEqual(-1);
    });
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `UNIT_TEST_CMD`
Expected: 方法/模块不存在。

- [ ] **Step 3: 实现 PlaybackQueue**

Add imports types and methods:

```ts
import { mediaKey } from '../../common/MediaKeys';

export interface QueueSnapshot {
  items: QueueItem[];
  index: number;
}

export class PlaybackQueue {
  private items: QueueItem[] = [];
  private index: number = -1;
  private listener: (() => void) | undefined = undefined;

  setChangeListener(listener: (() => void) | undefined): void {
    this.listener = listener;
  }

  private notify(): void {
    if (this.listener !== undefined) {
      this.listener();
    }
  }

  snapshot(): QueueSnapshot {
    return { items: this.items.slice(), index: this.index };
  }

  restore(snapshot: QueueSnapshot): void {
    this.items = snapshot.items.slice();
    if (this.items.length === 0) {
      this.index = -1;
      return;
    }
    this.index = Math.min(this.items.length - 1, Math.max(-1, snapshot.index));
  }

  move(from: number, to: number): void {
    if (from < 0 || from >= this.items.length || to < 0 || to >= this.items.length ||
      from === to) {
      return;
    }
    const current = this.current();
    const item = this.items[from];
    this.items.splice(from, 1);
    this.items.splice(to, 0, item);
    if (current !== undefined) {
      this.index = this.items.findIndex((i: QueueItem) =>
      i.sourceId === current.sourceId && i.path === current.path);
    }
    this.notify();
  }

  insert(item: QueueItem, index: number = -1): void {
    const at = index < 0 || index > this.items.length ? this.items.length : index;
    this.items.splice(at, 0, item);
    if (this.index < 0) {
      this.index = at;
    } else if (at <= this.index) {
      this.index += 1;
    }
    this.notify();
  }

  removeBySource(sourceId: string): void {
    const current = this.current();
    this.items = this.items.filter((i: QueueItem) => i.sourceId !== sourceId);
    this.reindexAfterFilter(current);
  }

  removePath(sourceId: string, path: string): void {
    const current = this.current();
    this.items = this.items.filter((i: QueueItem) => !(i.sourceId === sourceId && i.path === path));
    this.reindexAfterFilter(current);
  }

  renamePath(sourceId: string, oldPath: string, newPath: string, name: string): void {
    for (const item of this.items) {
      if (item.sourceId === sourceId && item.path === oldPath) {
        item.path = newPath;
        item.name = name;
      }
    }
    this.notify();
  }

  private reindexAfterFilter(current: QueueItem | undefined): void {
    if (current === undefined) {
      this.index = this.items.length === 0 ? -1 : Math.min(this.index, this.items.length - 1);
    } else {
      this.index = this.items.findIndex((i: QueueItem) =>
      i.sourceId === current.sourceId && i.path === current.path);
    }
    if (this.items.length === 0) {
      this.index = -1;
    }
    this.notify();
  }
}
```

Add `this.notify()` to `set`, `next`, `jump`, `remove`, `clear`. Do not notify in `restore` (startup). Note `mediaKey` import unused; remove it.

- [ ] **Step 4: 实现 QueueStore**

```ts
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { QueueItem, QueueSnapshot } from './PlaybackQueue';

interface QueueInput {
  items?: Object[];
  index?: number;
}

export class QueueStore {
  static readonly MAX_ITEMS: number = 20000;
  private path: string;

  constructor(path: string) {
    this.path = path;
  }

  load(): QueueSnapshot {
    if (this.path === '') {
      return { items: [], index: -1 };
    }
    try {
      return QueueStore.normalize(AtomicJsonFile.read<QueueInput>(this.path, {}));
    } catch (e) {
      return { items: [], index: -1 };
    }
  }

  save(snapshot: QueueSnapshot): void {
    if (this.path === '') {
      return;
    }
    const dir = this.path.substring(0, this.path.lastIndexOf('/'));
    if (dir !== '') {
      AtomicJsonFile.ensureDir(dir);
    }
    AtomicJsonFile.write(this.path, snapshot);
  }

  static normalize(raw: QueueInput | undefined): QueueSnapshot {
    const items: QueueItem[] = [];
    const source = raw === undefined || raw.items === undefined ? [] : raw.items;
    for (const entry of source) {
      const item = entry as Record<string, Object>;
      const sourceId = item.sourceId as string;
      const path = item.path as string;
      const name = item.name as string;
      const size = item.size as number;
      if (typeof sourceId !== 'string' || typeof path !== 'string' ||
        typeof name !== 'string' || typeof size !== 'number') {
        continue;
      }
      items.push({ sourceId: sourceId, path: path, name: name, size: size });
      if (items.length >= QueueStore.MAX_ITEMS) {
        break;
      }
    }
    if (items.length === 0) {
      return { items: [], index: -1 };
    }
    const rawIndex = raw === undefined || raw.index === undefined ? 0 : raw.index;
    const index = rawIndex < 0 ? -1 : Math.min(items.length - 1, Math.floor(rawIndex));
    return { items: items, index: index };
  }
}
```

- [ ] **Step 5: 运行测试**

Run: `UNIT_TEST_CMD`
Expected: PlaybackQueue 新用例与 QueueStore 用例通过。

---

## Task 6: 扫描策略与暂停标记

**Files:**
- Create: `entry/src/main/ets/service/library/ScanPolicy.ets`
- Create: `entry/src/test/ScanPolicy.test.ets`
- Modify: `entry/src/main/ets/service/library/RecentAddedScanner.ets`
- Modify: `entry/src/test/Scanner.test.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- `shouldScan(lastScanAt: number, baselineDone: boolean, now: number, force: boolean): boolean`
- `ScanToken.pause()/resume()/paused`
- `scanAll` 在目录之间等待暂停解除

- [ ] **Step 1: 写失败测试**

`ScanPolicy.test.ets`:

```ts
import { describe, it, expect } from '@ohos/hypium';
import { shouldScan } from '../main/ets/service/library/ScanPolicy';
import { Limits } from '../main/ets/common/Constants';

export default function scanPolicyTest() {
  describe('ScanPolicy', () => {
    const now = 1000000000;
    it('forceAlways', 0, () => {
      expect(shouldScan(now, true, now, true)).assertTrue();
      expect(shouldScan(now, false, now, true)).assertTrue();
    });
    it('incrementalWindow', 0, () => {
      expect(shouldScan(now - 1000, true, now, false)).assertFalse();
      expect(shouldScan(now - Limits.INCREMENTAL_MIN_INTERVAL_MS, true, now, false)).assertTrue();
    });
    it('partialRetryWindow', 0, () => {
      expect(shouldScan(now - 1000, false, now, false)).assertFalse();
      expect(shouldScan(now - 120000, false, now, false)).assertTrue();
      expect(shouldScan(0, false, now, false)).assertTrue();
    });
  });
}
```

在 `Scanner.test.ets` 增加：

```ts
it('tokenPauseState', 0, () => {
  const token = new ScanToken();
  expect(token.paused).assertFalse();
  token.pause();
  expect(token.paused).assertTrue();
  token.resume();
  expect(token.paused).assertFalse();
});
```

- [ ] **Step 2: 运行测试确认失败**

Run: `UNIT_TEST_CMD`

- [ ] **Step 3: 实现**

`ScanPolicy.ets`:

```ts
import { Limits } from '../../common/Constants';

export const PARTIAL_RETRY_MS: number = 120000;

export function shouldScan(lastScanAt: number, baselineDone: boolean, now: number,
  force: boolean): boolean {
  if (force) {
    return true;
  }
  if (!baselineDone) {
    return lastScanAt <= 0 || now - lastScanAt >= PARTIAL_RETRY_MS;
  }
  return lastScanAt <= 0 || now - lastScanAt >= Limits.INCREMENTAL_MIN_INTERVAL_MS;
}
```

`ScanToken`:

```ts
export class ScanToken {
  cancelled: boolean = false;
  private pauseFlag: boolean = false;

  cancel(): void {
    this.cancelled = true;
  }

  pause(): void {
    this.pauseFlag = true;
  }

  resume(): void {
    this.pauseFlag = false;
  }

  get paused(): boolean {
    return this.pauseFlag;
  }
}
```

In `scanAll` while loop, before `queue.shift()`:

```ts
while (token.paused && !token.cancelled) {
  await new Promise<void>((resolve) => setTimeout(resolve, 250));
}
if (token.cancelled) {
  break;
}
```

- [ ] **Step 4: 运行测试**

Run: `UNIT_TEST_CMD`
Expected: 扫描策略与 token 用例通过。

---

## Task 7: ScanCoordinator

**Files:**
- Create: `entry/src/main/ets/service/library/ScanCoordinator.ets`
- Modify: `entry/src/main/ets/common/AppContext.ets`

**Interfaces:**
- Consumes: `SourceStore`、`CredentialStore`、`RecentIndexStore`、`LocalHttpServer`、`MediaSourceFactory`、`mergeEntries`、`scanAll`、`shouldScan`
- Produces:
  - `new ScanCoordinator(sourceStore, credentials, indexStore, server, createSource?)`
  - `ensureScanned(force: boolean = false): Promise<void>`
  - `scanSourceNow(sourceId: string): Promise<void>`
  - `setPlaybackActive(active: boolean): void`
  - AppStorage 键：`scanRunning`、`scanCount`、`scanLabel`、`scanPartial`、`scanFailed`、`scanDoneToken`

- [ ] **Step 1: 实现协调器**

```ts
import { Source, ScanResult } from '../../model/Types';
import { MediaSource } from '../media/MediaSource';
import { MediaSourceFactory } from '../media/MediaSourceFactory';
import { LocalHttpServer } from '../http/LocalHttpServer';
import { SmbCredential } from '../smb/SmbClient';
import { SourceStore } from './SourceStore';
import { CredentialStore } from './CredentialStore';
import { RecentIndexStore } from './RecentIndexStore';
import { mergeEntries, MergeInput } from './RecentAddedIndex';
import { scanAll, ScanSource, ScanToken } from './RecentAddedScanner';
import { shouldScan } from './ScanPolicy';
import { AppContext } from '../../common/AppContext';

class MediaScanSource implements ScanSource {
  private source: MediaSource;

  constructor(source: MediaSource) {
    this.source = source;
  }

  list(path: string): Promise<import('../../model/Types').MediaItem[]> {
    return this.source.list(path);
  }
}

export type SourceFactory = (source: Source, cred: SmbCredential) => Promise<MediaSource>;

export class ScanCoordinator {
  private sourceStore: SourceStore;
  private credentials: CredentialStore;
  private indexStore: RecentIndexStore;
  private server: LocalHttpServer;
  private createSource: SourceFactory;
  private running: Promise<void> | undefined = undefined;
  private token: ScanToken | undefined = undefined;
  private playbackActive: boolean = false;

  constructor(sourceStore: SourceStore, credentials: CredentialStore,
    indexStore: RecentIndexStore, server: LocalHttpServer,
    createSource?: SourceFactory) {
    this.sourceStore = sourceStore;
    this.credentials = credentials;
    this.indexStore = indexStore;
    this.server = server;
    this.createSource = createSource === undefined
      ? (source: Source, cred: SmbCredential): Promise<MediaSource> =>
        MediaSourceFactory.create(source, this.server, cred)
      : createSource;
  }

  setPlaybackActive(active: boolean): void {
    this.playbackActive = active;
    if (this.token !== undefined) {
      if (active) {
        this.token.pause();
      } else {
        this.token.resume();
      }
    }
  }

  ensureScanned(force: boolean = false): Promise<void> {
    if (this.running !== undefined) {
      return this.running;
    }
    const run = this.run(force);
    this.running = run.then(() => {
      this.running = undefined;
    }).catch((err: Error) => {
      this.running = undefined;
      console.warn(`扫描失败: ${err.message}`);
    });
    return this.running;
  }

  async scanSourceNow(sourceId: string): Promise<void> {
    if (this.running !== undefined) {
      await this.running;
    }
    const source = this.sourceStore.get(sourceId);
    if (source === undefined || !source.enabled) {
      return;
    }
    const token = new ScanToken();
    this.token = token;
    this.publish(true, 0, source.label, false, false);
    try {
      await this.scanOne(source, token, (count: number) => {
        this.publish(true, count, source.label, false, false);
      });
    } finally {
      this.token = undefined;
      this.publish(false, 0, '', false, false);
      AppStorage.setOrCreate('scanDoneToken', Date.now());
    }
  }

  private async run(force: boolean): Promise<void> {
    const token = new ScanToken();
    this.token = token;
    let partial = false;
    let failed = false;
    this.publish(true, 0, '', false, false);
    try {
      const sources = this.sourceStore.list().filter((s: Source) => s.enabled);
      for (const source of sources) {
        if (token.cancelled) {
          break;
        }
        const current = this.sourceStore.get(source.id) ?? source;
        if (!shouldScan(current.lastScanAt, current.baselineDone, Date.now(), force)) {
          continue;
        }
        this.publish(true, 0, current.label, partial, failed);
        const outcome = await this.scanOne(current, token, (count: number) => {
          this.publish(true, count, current.label, partial, failed);
        });
        if (outcome === 'failed') {
          failed = true;
        } else if (outcome === 'partial') {
          partial = true;
        }
      }
    } finally {
      this.token = undefined;
      this.publish(false, 0, '', partial, failed);
      AppStorage.setOrCreate('scanDoneToken', Date.now());
    }
  }

  private async scanOne(source: Source, token: ScanToken,
    onProgress: (count: number) => void): Promise<string> {
    const credential = await this.credentials.get(source.id);
    const cred: SmbCredential = credential === undefined
      ? { user: '', password: '', domain: '' } : credential;
    let mediaSource: MediaSource;
    try {
      mediaSource = await this.createSource(source, cred);
    } catch (e) {
      this.markError(source.id);
      return 'failed';
    }
    if (token.cancelled) {
      return 'ok';
    }
    const loaded = this.indexStore.load(source.id);
    if (loaded.corrupted) {
      source.baselineDone = false;
      source.baselineAt = undefined;
      this.sourceStore.update(source);
    }
    const baselineMode = !source.baselineDone;
    const scanStart = Date.now();
    const result: ScanResult = await scanAll(new MediaScanSource(mediaSource), token, onProgress);
    if (token.cancelled) {
      return 'ok';
    }
    if (result.failed === true) {
      this.markError(source.id);
      return 'failed';
    }
    const partial = result.truncated || result.timedOut === true;
    const now = Date.now();
    const input: MergeInput = {
      sourceId: source.id,
      items: result.entries,
      scanStart: scanStart,
      baselineMode: baselineMode,
      partial: partial
    };
    const merged = mergeEntries(this.indexStore.load(source.id).entries, input, now);
    this.indexStore.save(source.id, merged);
    source.lastScanAt = now;
    if (!partial && baselineMode) {
      source.baselineDone = true;
      source.baselineAt = Math.max(now, scanStart + 1);
    }
    this.sourceStore.update(source);
    this.clearError(source.id);
    return partial ? 'partial' : 'ok';
  }

  private publish(running: boolean, count: number, label: string,
    partial: boolean, failed: boolean): void {
    AppStorage.setOrCreate('scanRunning', running);
    AppStorage.setOrCreate('scanCount', count);
    AppStorage.setOrCreate('scanLabel', label);
    AppStorage.setOrCreate('scanPartial', partial);
    AppStorage.setOrCreate('scanFailed', failed);
  }

  private markError(sourceId: string): void {
    const current: string[] = AppStorage.get<string[]>('sourceErrors') ?? [];
    if (!current.includes(sourceId)) {
      const next = current.slice();
      next.push(sourceId);
      AppStorage.setOrCreate('sourceErrors', next);
    }
  }

  private clearError(sourceId: string): void {
    const current: string[] = AppStorage.get<string[]>('sourceErrors') ?? [];
    if (current.includes(sourceId)) {
      AppStorage.setOrCreate('sourceErrors',
        current.filter((id: string) => id !== sourceId));
    }
  }
}
```

注意：如果 `AppContext` 的 import 造成循环（`ScanCoordinator` 不需要 AppContext，删除 `import { AppContext }`）。

- [ ] **Step 2: 装配 AppContext**

在 `AppContext` 增加字段与初始化：

```ts
static meta: MediaMetaStore = new MediaMetaStore('');
static favorites: FavoritesStore = new FavoritesStore('');
static playbackPrefs: PlaybackPrefsStore = new PlaybackPrefsStore('');
static queueStore: QueueStore = new QueueStore('');
static scan: ScanCoordinator = new ScanCoordinator(
  new SourceStore(''), new CredentialStore(), new RecentIndexStore(''), new LocalHttpServer());
static mutations: LibraryMutations = new LibraryMutations();
```

初始化顺序（`init` 内）：

```ts
AppContext.meta = new MediaMetaStore(`${files}/media-meta.json`);
AppContext.meta.load();
AppContext.favorites = new FavoritesStore(`${files}/favorites.json`);
AppContext.favorites.load();
AppContext.playbackPrefs = new PlaybackPrefsStore(`${files}/playback-prefs.json`);
AppContext.playbackPrefs.load();
AppContext.queueStore = new QueueStore(`${files}/queue.json`);
AppContext.queue = new PlaybackQueue();
AppContext.queue.restore(AppContext.queueStore.load());
AppContext.queue.setChangeListener(() => {
  AppContext.queueStore.save(AppContext.queue.snapshot());
});
AppContext.thumb.setMetaSink((item, meta) => {
  AppContext.meta.put(item.sourceId, item.path, item.size, {
    durationMs: meta.durationMs,
    width: meta.width > 0 ? meta.width : undefined,
    height: meta.height > 0 ? meta.height : undefined,
    updatedAt: Date.now()
  });
});
AppContext.scan = new ScanCoordinator(AppContext.sourceStore, AppContext.credentials,
  AppContext.recentIndex, AppContext.httpServer);
```

`LibraryMutations` 在 Task 10 实现；本任务先不引用，避免编译失败。若按顺序执行，Task 7 只加 meta/favorites/prefs/queue/scan 字段。

- [ ] **Step 3: 编译验证**

Run: `BUILD_CMD`
Expected: 编译通过（尚无调用方）。

---

## Task 8: 最近添加与搜索接入扫描

**Files:**
- Modify: `entry/src/main/ets/pages/RecentAddedPage.ets`
- Modify: `entry/src/main/ets/pages/SearchPage.ets`
- Modify: `entry/src/main/ets/entryability/EntryAbility.ets`

**Interfaces:**
- Consumes: `AppContext.scan.ensureScanned`
- Produces: AppStorage 状态消费

- [ ] **Step 1: 改造 RecentAddedPage**

- 删除字段 `token`、`scanGen`、`rebuildNeeded`、`PARTIAL_RETRY_MS`、`scan()`、`scanOne()`、`scheduleRebuild()`、`MediaScanSource`。
- 保留 `scanFailed/partial/scannedCount/scanning` 改为 StorageProp：

```ts
@StorageProp('scanRunning') scanning: boolean = false;
@StorageProp('scanCount') scannedCount: number = 0;
@StorageProp('scanLabel') scanLabel: string = '';
@StorageProp('scanPartial') partial: boolean = false;
@StorageProp('scanFailed') scanFailed: boolean = false;
@StorageProp('scanDoneToken') @Watch('onScanDone') scanDoneToken: number = 0;
```

- `aboutToAppear` 末尾改为 `AppContext.scan.ensureScanned(false);`
- `onScanDone()` 调 `this.reloadCache(); this.entries = this.entries.slice();`
- 下拉刷新 `onRefreshing` 改为 `AppContext.scan.ensureScanned(true);`
- 删除 `aboutToDisappear` 中的 `this.token.cancel();`；保留空实现或删除方法。
- 扫描提示文本用 `scanning/scanLabel/scannedCount`。
- 刷新按钮（若有）调用 `ensureScanned(true)`。

- [ ] **Step 2: 改造 SearchPage**

Add:

```ts
@StorageProp('scanRunning') scanning: boolean = false;
@StorageProp('scanCount') scanCount: number = 0;
@StorageProp('scanLabel') scanLabel: string = '';
@StorageProp('scanDoneToken') @Watch('onScanDone') scanDoneToken: number = 0;
```

`aboutToAppear`: `this.run(); AppContext.scan.ensureScanned(false);`
`onScanDone(): void { this.run(); }`
`run()` 的 hint：

```ts
if (this.scanning) {
  this.hint = `正在扫描：${this.scanLabel}（${this.scanCount}）`;
} else if (this.query.trim() !== '' && missing.length > 0) {
  this.hint = `有 ${missing.length} 个来源尚未扫描`;
} else {
  this.hint = '';
}
```

在 hint 下方增加按钮：

```ts
if (!this.scanning && missing.length > 0) {
  Button('立即扫描').fontSize(12).onClick(() => {
    AppContext.scan.ensureScanned(true);
  });
}
```

- [ ] **Step 3: EntryAbility 前台扫描**

`onForeground()` 末尾：

```ts
AppContext.scan.ensureScanned(false);
```

`onCreate` 之后 AppContext 已初始化。

- [ ] **Step 4: 编译验证**

Run: `BUILD_CMD`
Expected: 编译通过；最近添加页不再有本地扫描状态机。

- [ ] **Step 5: 设备回归（若设备可用）**

Run: 构建 ohosTest 后执行 `hdc shell aa test -b com.nxplayer.app -m entry_test -s unittest OpenHarmonyTestRunner -s timeout 300000`
Expected: Scanner 用例通过。

---

## Task 9: 文件写操作与本地权限

**Files:**
- Modify: `entry/src/main/ets/service/media/MediaSource.ets`
- Modify: `entry/src/main/ets/service/media/LocalSource.ets`
- Modify: `entry/src/main/ets/service/media/SmbSource.ets`
- Modify: `entry/src/main/ets/service/smb/SmbClient.ets`
- Modify: `entry/src/main/ets/service/smb/Libsmb2Adapter.ets`
- Modify: `entry/src/main/ets/service/smb/HybridSmbAdapter.ets`
- Modify: `entry/src/main/ets/components/SourceEditDialog.ets`
- Create: `entry/src/ohosTest/ets/test/LocalFileOps.test.ets`
- Modify: `entry/src/ohosTest/ets/test/List.test.ets`

**Interfaces:**
- `MediaSource.canWrite(): boolean`、`remove(path): Promise<void>`、`rename(path, newName): Promise<void>`
- `SmbClient.remove(path)`、`SmbClient.rename(path, newName)`

- [ ] **Step 1: 写失败设备测试**

```ts
import { describe, it, expect, beforeAll, afterAll } from '@ohos/hypium';
import { fileIo as fs } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { LocalSource } from '../../../main/ets/service/media/LocalSource';
import { Source } from '../../../main/ets/model/Types';

export default function localFileOpsTest() {
  describe('LocalFileOps', () => {
    let root = '';
    let source: LocalSource;

    beforeAll(() => {
      const ctx = globalThis.abilityContext as common.UIAbilityContext;
      root = `${ctx.cacheDir}/file-ops-test`;
      try { fs.mkdirSync(root, true); } catch (e) {}
      const item: Source = {
        id: 'test', type: 'local', label: 'test', localRootUri: root,
        enabled: true, createdAt: 0, lastScanAt: 0, baselineDone: false
      };
      source = new LocalSource(item);
    });

    afterAll(() => {
      try {
        if (fs.accessSync(root)) { fs.rmdirSync(root); }
      } catch (e) {}
    });

    it('renameAndRemove', 0, async () => {
      const fd = fs.openSync(`${root}/a.mkv`, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
      fs.closeSync(fd);
      await source.rename('a.mkv', 'b.mkv');
      expect((await source.stat('b.mkv')).name).assertEqual('b.mkv');
      await source.remove('b.mkv');
      let failed = false;
      try { await source.stat('b.mkv'); } catch (e) { failed = true; }
      expect(failed).assertTrue();
    });
  });
}
```

在 ohosTest 的 `List.test.ets` 注册。

- [ ] **Step 2: 运行确认失败**

Run: 构建 `entry@ohosTest` 并在设备执行
Expected: 编译失败，`rename` 不存在。

- [ ] **Step 3: 实现接口与适配器**

`MediaSource.ets` 增加：

```ts
canWrite(): boolean;
remove(path: string): Promise<void>;
rename(path: string, newName: string): Promise<void>;
```

`LocalSource`：

```ts
canWrite(): boolean {
  return true;
}

async remove(path: string): Promise<void> {
  fs.unlinkSync(this.uriOf(path));
}

async rename(path: string, newName: string): Promise<void> {
  const name = newName.trim();
  if (name === '' || name === '.' || name === '..' || name.includes('/') || name.includes('\\')) {
    throw new Error('文件名无效');
  }
  const slash = path.lastIndexOf('/');
  const parent = slash >= 0 ? path.substring(0, slash) : '';
  const newPath = parent === '' ? name : `${parent}/${name}`;
  fs.renameSync(this.uriOf(path), this.uriOf(newPath));
}
```

`SmbSource` 需要保存 client 并在构造时传入；当前构造函数已有 `client`。加：

```ts
canWrite(): boolean {
  return true;
}

async remove(path: string): Promise<void> {
  await this.client.remove(path);
}

async rename(path: string, newName: string): Promise<void> {
  await this.client.rename(path, newName);
}
```

`SmbClient.ets` 增加：

```ts
remove(path: string): Promise<void>;
rename(path: string, newName: string): Promise<void>;
```

`Libsmb2Adapter`：

```ts
async remove(path: string): Promise<void> {
  await this.requireClient().unlink(this.full(path));
}

async rename(path: string, newName: string): Promise<void> {
  const name = newName.trim();
  if (name === '' || name.includes('/') || name.includes('\\')) {
    throw new Error('文件名无效');
  }
  const slash = path.lastIndexOf('/');
  const parent = slash >= 0 ? path.substring(0, slash) : '';
  const newPath = parent === '' ? name : `${parent}/${name}`;
  await this.requireClient().rename(this.full(path), this.full(newPath));
}
```

`HybridSmbAdapter`：

```ts
async remove(path: string): Promise<void> {
  await this.meta.remove(path);
}

async rename(path: string, newName: string): Promise<void> {
  await this.meta.rename(path, newName);
}
```

- [ ] **Step 4: 本地来源申请写权限**

`SourceEditDialog.pickFolder`：

```ts
const mode = fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE |
  fileShare.OperationMode.CREATE_MODE | fileShare.OperationMode.DELETE_MODE |
  fileShare.OperationMode.RENAME_MODE;
await fileShare.persistPermission([{ uri: uris[0], operationMode: mode }]);
```

- [ ] **Step 5: 运行设备测试**

Expected: `LocalFileOps.renameAndRemove` 通过。

---

## Task 10: LibraryMutations 与来源删除

**Files:**
- Create: `entry/src/main/ets/service/library/LibraryMutations.ets`
- Modify: `entry/src/main/ets/common/AppContext.ets`
- Modify: `entry/src/main/ets/pages/SourcesPage.ets`
- Modify: `entry/src/main/ets/pages/SettingsPage.ets`

**Interfaces:**
- `LibraryMutations.onRemoved(sourceId: string, item: MediaItem): Promise<void>`
- `LibraryMutations.onRenamed(sourceId: string, oldItem: MediaItem, newPath: string, newName: string): Promise<void>`
- `LibraryMutations.removeSource(sourceId: string): Promise<void>`

- [ ] **Step 1: 实现 LibraryMutations**

Deps via constructor? Use `AppContext` to avoid passing 10 services; but import cycle risk. `AppContext` imports `LibraryMutations`, so `LibraryMutations` cannot import `AppContext`. Use constructor injection:

```ts
export class LibraryMutations {
  constructor(
    private history: HistoryStore,
    private progress: ProgressStore,
    private favorites: FavoritesStore,
    private queue: PlaybackQueue,
    private recentIndex: RecentIndexStore,
    private library: LibraryStore,
    private cover: CoverService,
    private thumb: ThumbnailService,
    private meta: MediaMetaStore,
    private sources: SourceStore,
    private credentials: CredentialStore,
    private prefs: PlaybackPrefsStore,
    private reloadSources: () => void
  ) {}
```
ArkTS constructor parameter properties? ArkTS may not support parameter properties. Use explicit fields and constructor assignments.

Methods:

```ts
async onRemoved(sourceId: string, item: MediaItem): Promise<void> {
  const key = mediaKey(sourceId, item.path);
  this.history.remove(sourceId, item.path);
  this.history.save();
  const progressKey = await ProgressStore.keyOf(sourceId, item.path, item.size);
  this.progress.remove(progressKey);
  this.progress.save();
  this.favorites.remove(sourceId, item.path);
  this.favorites.save();
  this.queue.removePath(sourceId, item.path);
  this.cover.restoreDefault(key);
  await this.thumb.remove(sourceId, item.path);
  this.meta.remove(sourceId, item.path, item.size);
  this.meta.save();
  this.prefs.remove(sourceId, item.path);
  this.prefs.save();
  const loaded = this.recentIndex.load(sourceId);
  if (!loaded.corrupted) {
    this.recentIndex.save(sourceId,
      loaded.entries.filter((e: RecentEntry) => e.key !== key));
  }
  this.library.invalidate(sourceId);
  this.bump();
}
```

Rename:

```ts
async onRenamed(sourceId: string, oldItem: MediaItem, newPath: string,
  newName: string): Promise<void> {
  const oldKey = mediaKey(sourceId, oldItem.path);
  const newKey = mediaKey(sourceId, newPath);
  this.history.renamePath(sourceId, oldItem.path, newPath, newName);
  this.history.save();
  const oldProgressKey = await ProgressStore.keyOf(sourceId, oldItem.path, oldItem.size);
  const newProgressKey = await ProgressStore.keyOf(sourceId, newPath, oldItem.size);
  const record = this.progress.get(oldProgressKey);
  if (record !== undefined) {
    this.progress.remove(oldProgressKey);
    this.progress.put(newProgressKey, record);
    this.progress.save();
  }
  this.favorites.renamePath(sourceId, oldItem.path, newPath, newName);
  this.favorites.save();
  this.queue.renamePath(sourceId, oldItem.path, newPath, newName);
  await this.cover.moveKey(oldKey, newKey);
  await this.thumb.remove(sourceId, oldItem.path);
  const meta = this.meta.get(sourceId, oldItem.path, oldItem.size);
  if (meta !== undefined) {
    this.meta.remove(sourceId, oldItem.path, oldItem.size);
    this.meta.put(sourceId, newPath, oldItem.size, meta);
    this.meta.save();
  }
  this.prefs.renamePath(sourceId, oldItem.path, newPath);
  this.prefs.save();
  const loaded = this.recentIndex.load(sourceId);
  if (!loaded.corrupted) {
    for (const entry of loaded.entries) {
      if (entry.key === oldKey) {
        entry.key = newKey;
        entry.path = newPath;
        entry.name = newName;
      }
    }
    this.recentIndex.save(sourceId, loaded.entries);
  }
  this.library.invalidate(sourceId);
  this.bump();
}
```

`removeSource`: move the body of `SourcesPage.deleteSource` / `SettingsPage.deleteSource` here, plus favorites/meta/queue/prefs; then `this.reloadSources()`.

`bump()`:

```ts
AppStorage.setOrCreate('libraryRefreshToken', Date.now());
AppStorage.setOrCreate('coverRefreshToken', Date.now());
AppStorage.setOrCreate('historyRefreshToken', Date.now());
AppStorage.setOrCreate('favoritesRefreshToken', Date.now());
```

- [ ] **Step 2: 装配 AppContext**

Construct after all stores:

```ts
AppContext.mutations = new LibraryMutations(
  AppContext.historyStore, AppContext.progressStore, AppContext.favorites,
  AppContext.queue, AppContext.recentIndex, AppContext.libraryStore,
  AppContext.cover, AppContext.thumb, AppContext.meta, AppContext.sourceStore,
  AppContext.credentials, AppContext.playbackPrefs,
  () => { AppStorage.setOrCreate('sourcesRefreshToken', Date.now()); }
);
```

Add `static mutations: LibraryMutations` field with placeholder? Constructor requires args; use a static initialized in init only, but strict property init requires a value. Define an empty constructor variant? Simpler: make `LibraryMutations` constructor take no args and use setter `configure(...)`; or declare `static mutations: LibraryMutations | undefined = undefined`. Then pages use `AppContext.mutations?.`? Avoid optional checks everywhere. Alternative: `LibraryMutations` uses a `configure` method and no-arg constructor with optional deps. That complicates.

Use `static mutations: LibraryMutations = new LibraryMutations();` with a no-arg constructor and `configure()` that assigns dependencies. Methods throw if not configured. This matches AppContext style. Implement:

```ts
export class LibraryMutations {
  private history: HistoryStore = new HistoryStore('');
  ...
  configure(history: HistoryStore, ...): void { ... }
}
```

- [ ] **Step 3: 页面改用共享服务**

- `SourcesPage.deleteSource` 改为 `AppContext.mutations.removeSource(id)`，删除重复清理代码。
- `SettingsPage.deleteSource` 同样。
- 删除前使用确认对话框（在 Task 12）。
- 来源添加成功后：`AppContext.scan.scanSourceNow(source.id);`。

- [ ] **Step 4: 编译**

Run: `BUILD_CMD`
Expected: 编译通过。

---

## Task 11: 浏览页文件操作 UI

**Files:**
- Create: `entry/src/main/ets/components/FileActionsSheet.ets`
- Create: `entry/src/main/ets/components/RenameDialog.ets`
- Modify: `entry/src/main/ets/components/VideoCard.ets`
- Modify: `entry/src/main/ets/pages/BrowsePage.ets`
- Modify: `entry/src/main/ets/components/DetailsSheet.ets`

**Interfaces:**
- `FileActionsSheet` props：`item: MediaItem`、`isFavorite: boolean`、`canWrite: boolean`、`onPlay/onInfo/onRename/onDelete/onToggleFavorite/onEnqueue/onCopyPath/onShare/onClose`
- `RenameDialog` props：`show: boolean`（`@Link`）、`initialName: string`、`onConfirm(name: string): Promise<void>`

- [ ] **Step 1: 组件实现**

`FileActionsSheet`：半屏遮罩 + 列按钮（播放、详情、重命名、删除、设为封面、收藏/取消收藏、加入队列、复制路径、分享、取消）。`canWrite` 为 false 时禁用重命名/删除。使用 `Button`，红色删除。

`RenameDialog`：TextInput 预填当前名称（不含扩展名？保留完整名称），校验同 Task 9，错误文本，确认按钮 `await onConfirm`，失败显示错误。

`VideoCard` 增加：

```ts
@Prop selectable: boolean = false;
@Prop selected: boolean = false;
onLongPress: () => void = () => {};
```

Column 增加 `.gesture(LongPressGesture({ repeat: false }).onAction(() => this.onLongPress()))`；在封面 Stack 上选中标记：

```ts
if (this.selectable) {
  Text(this.selected ? '✓' : '').fontSize(14).fontColor(Color.White)
    .width(22).height(22).textAlign(TextAlign.Center)
    .backgroundColor(this.selected ? '#2a7' : '#66000000')
    .borderRadius(11).position({ x: 6, y: 6 })
}
```

点击逻辑由父页面传入的 `onOpen` 决定（多选时切换选择）。

- [ ] **Step 2: BrowsePage 集成**

状态：

```ts
@State selecting: boolean = false;
@State selected: string[] = [];
@State actionsItem: MediaItem | undefined = undefined;
@State renameItem: MediaItem | undefined = undefined;
@State renameVisible: boolean = false;
@StorageLink('libraryRefreshToken') @Watch('onLibraryChanged') libraryToken: number = 0;
private progressByKey: Map<string, HistoryEntry> = new Map();
```

`load()` 后：`this.fillDurations(); this.rebuildProgress();`
`onLibraryChanged()`: `this.reload();`

`open(item)`：

```ts
if (this.selecting) {
  this.toggleSelected(item);
  return;
}
```

`toggleSelected(item)` 用 `mediaKey` 增删 `selected`。

长按：

```ts
private openActions(item: MediaItem): void {
  if (this.selecting) {
    this.toggleSelected(item);
    return;
  }
  this.actionsItem = item;
}
```

删除：

```ts
private async deleteItems(items: MediaItem[]): Promise<void> {
  const title = items.length === 1 ? `删除“${items[0].name}”？` : `删除 ${items.length} 个文件？`;
  const res = await this.getUIContext().getPromptAction().showDialog({
    title: '删除文件',
    message: `${title}此操作不可撤销。`,
    buttons: [{ text: '取消', color: '#666666' }, { text: '删除', color: '#c33' }]
  });
  if (res.index !== 1) {
    return;
  }
  const source = await this.ensureSource(AppContext.sourceStore.get(this.params.sourceId)!);
  let ok = 0;
  let fail = 0;
  for (const item of items) {
    try {
      await source.remove(item.path);
      await AppContext.mutations.onRemoved(item.sourceId, item);
      ok++;
    } catch (e) {
      fail++;
    }
  }
  this.selected = [];
  this.selecting = false;
  this.getUIContext().getPromptAction().showToast({
    message: fail === 0 ? `已删除 ${ok} 项` : `成功 ${ok} 项，失败 ${fail} 项`
  });
  await this.load(false);
}
```

重命名：

```ts
private async rename(item: MediaItem, newName: string): Promise<void> {
  const source = await this.ensureSource(...);
  await source.rename(item.path, newName);
  const slash = item.path.lastIndexOf('/');
  const parent = slash >= 0 ? item.path.substring(0, slash) : '';
  const newPath = parent === '' ? newName : `${parent}/${newName}`;
  await AppContext.mutations.onRenamed(item.sourceId, item, newPath, newName);
  this.renameVisible = false;
  this.renameItem = undefined;
  await this.load(false);
}
```

收藏/队列/复制/分享/封面/详情 callback 实现；详情打开 `MediaInfoSheet`（Task 15 实现后接入）。

Header：增加「多选」按钮；多选时显示「已选 N 项 / 取消」。
底部操作条（当 `selecting`）固定：

```ts
Row({ space: 12 }) {
  Button('收藏').onClick(() => this.favoriteSelected())
  Button('删除').backgroundColor('#c33').onClick(() => this.deleteSelected())
  Button('取消').onClick(() => this.exitSelecting())
}
```

`favoriteSelected` 对尚未收藏的逐条 `favorites.add`，保存，toast。

传给 VideoCard：`selectable: this.selecting`, `selected: this.selected.includes(mediaKey(...))`, `onLongPress: () => this.openActions(item)`, `progressRatio`, `progressLabel`, `cachedThumbUri: ''`。

列表视图同样长按与多选。

- [ ] **Step 3: 复制/分享**

复制路径：`pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, item.path))`。
分享：仅 `source.type === 'local'`；拼 URI后：

```ts
const data = new systemShare.SharedData({ utd: 'general.file', uri: uri, title: item.name });
new systemShare.ShareController(data).show(ctx, {}).catch((err: Error) => {
  this.getUIContext().getPromptAction().showToast({ message: '无法打开分享面板' });
});
```

- [ ] **Step 4: 编译**

Run: `BUILD_CMD`
Expected: 编译通过。

---

## Task 12: 来源设置闭环

**Files:**
- Modify: `entry/src/main/ets/pages/SettingsPage.ets`
- Modify: `entry/src/main/ets/pages/SourcesPage.ets`
- Create: `entry/src/main/ets/service/smb/SmbProbe.ets`

**Interfaces:**
- `SmbProbe.test(server: SmbServer, user: string, password: string): Promise<void>`
- 设置页编辑凭据、测试连接、启用/禁用、删除确认、本地重新授权

- [ ] **Step 1: 抽出 SmbProbe**

```ts
import { SmbServer, Source } from '../../model/Types';
import { SmbCredential } from './SmbClient';
import { Libsmb2Adapter } from './Libsmb2Adapter';

export class SmbProbe {
  static async test(server: SmbServer, user: string, password: string): Promise<void> {
    const credential: SmbCredential = { user: user, password: password, domain: '' };
    const source: Source = {
      id: 'probe', type: 'smb', label: 'probe', smb: server, enabled: true,
      createdAt: 0, lastScanAt: 0, baselineDone: false
    };
    const client = new Libsmb2Adapter(credential);
    try {
      await client.connect(source);
      await client.list('');
    } finally {
      try {
        await client.disconnect();
      } catch (e) {
      }
    }
  }
}
```

`SourcesPage.saveSmb` 改用 `SmbProbe.test`，删除本地重复实现。

- [ ] **Step 2: SettingsPage 改造**

- 保留来源级：显示名称、账号、密码、域、测试连接、保存。
- SMB 身份字段只读展示：`主机/端口/共享/根路径` + 提示文案「如需更换请删除来源后重新添加」。
- 密码输入框 placeholder `已保存，留空不修改`；保存时仅当非空才 `credentials.put`。
- 启用/禁用：一个 `Toggle`，调用 `sourceStore.setEnabled` 并刷新。
- 删除：`showDialog` 确认后调用 `AppContext.mutations.removeSource`。
- 本地来源：显示路径，提供「重新授权写入」按钮：

```ts
const options = new picker.DocumentSelectOptions();
options.selectMode = picker.DocumentSelectMode.FOLDER;
const uris = await new picker.DocumentViewPicker(context).select(options);
if (uris[0] !== source.localRootUri) {
  toast('请选择同一文件夹');
  return;
}
await fileShare.persistPermission([{ uri: uris[0], operationMode: allModes }]);
toast('写入权限已更新');
```

- [ ] **Step 3: 来源删除确认与自动扫描**

`SourcesPage` 删除按钮改为先确认再调用共享服务；添加成功后 `AppContext.scan.scanSourceNow(source.id)`。

- [ ] **Step 4: 编译**

Run: `BUILD_CMD`

---

## Task 13: 播放器全屏、方向、OSD 与缓冲

**Files:**
- Create: `entry/src/main/ets/service/play/PlayerWindowService.ets`
- Create: `entry/src/main/ets/components/PlayerOsd.ets`
- Modify: `entry/src/main/ets/service/play/PlayerEngine.ets`
- Modify: `entry/src/main/ets/pages/PlayerPage.ets`

**Interfaces:**
- `PlayerWindowService.attach(ctx)/applyOrientation(mode)/restore()`
- `PlayerCallbacks.onBuffering(buffering: boolean)`、`onVideoSize(width,height)`
- `PlayerOsd` props: `mode: 'seek'|'brightness'|'volume'|'speed'|'none'`, `text: string`, `percent: number`

- [ ] **Step 1: PlayerWindowService**

```ts
import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { PlayerOrientation } from '../library/AppSettings';

export class PlayerWindowService {
  private win: window.Window | undefined = undefined;

  async attach(ctx: common.UIAbilityContext): Promise<void> {
    try {
      this.win = await window.getLastWindow(ctx);
      await this.win.setWindowLayoutFullScreen(true);
      await this.win.setWindowSystemBarEnable([]);
    } catch (e) {
      console.warn(`进入全屏失败: ${(e as Error).message}`);
    }
  }

  async applyOrientation(mode: PlayerOrientation): Promise<void> {
    if (this.win === undefined) {
      return;
    }
    const orientation = mode === 'landscape'
      ? window.Orientation.AUTO_ROTATION_LANDSCAPE
      : mode === 'portrait'
        ? window.Orientation.AUTO_ROTATION_PORTRAIT
        : window.Orientation.AUTO_ROTATION;
    try {
      await this.win.setPreferredOrientation(orientation);
    } catch (e) {
      console.warn(`设置方向失败: ${(e as Error).message}`);
    }
  }

  async restore(): Promise<void> {
    if (this.win === undefined) {
      return;
    }
    try {
      await this.win.setWindowSystemBarEnable(['status', 'navigation']);
      await this.win.setWindowLayoutFullScreen(false);
      await this.win.setPreferredOrientation(window.Orientation.AUTO_ROTATION);
    } catch (e) {
      console.warn(`恢复窗口失败: ${(e as Error).message}`);
    }
    this.win = undefined;
  }
}
```

- [ ] **Step 2: PlayerEngine 缓冲/尺寸/completed 重播**

`PlayerCallbacks` 增加可选方法：

```ts
onBuffering?: (buffering: boolean) => void;
onVideoSize?: (width: number, height: number) => void;
```

`prepare` 内注册：

```ts
player.on('bufferingUpdate', (info: media.BufferingInfoType) => {
  if (callbacks.onBuffering === undefined) {
    return;
  }
  if (info === media.BufferingInfoType.BUFFERING_START) {
    callbacks.onBuffering(true);
  } else if (info === media.BufferingInfoType.BUFFERING_END) {
    callbacks.onBuffering(false);
  }
});
player.on('videoSizeChange', (width: number, height: number) => {
  if (callbacks.onVideoSize !== undefined) {
    callbacks.onVideoSize(width, height);
  }
});
```

Wrap each `player.on` in try/catch for SDK variance (log). `play()` when state `completed`：

```ts
if (state === 'completed') {
  player.seek(0).then(() => player.play()).catch(...);
  return;
}
```

- [ ] **Step 3: PlayerOsd 组件**

暗色半透明圆角浮层，居中：

```ts
@Component
export struct PlayerOsd {
  @Prop mode: string = 'none';
  @Prop text: string = '';
  @Prop percent: number = -1;

  build() {
    if (this.mode !== 'none') {
      Column({ space: 6 }) {
        Text(this.symbol()).fontSize(30).fontColor(Color.White)
        if (this.percent >= 0) {
          Text(`${Math.round(this.percent)}%`).fontSize(16).fontColor(Color.White)
        }
        if (this.text !== '') {
          Text(this.text).fontSize(14).fontColor(Color.White)
        }
      }
      .padding({ left: 20, right: 20, top: 14, bottom: 14 })
      .backgroundColor('#B3000000')
      .borderRadius(12)
    }
  }

  private symbol(): string {
    return this.mode === 'seek' ? '⇢' : this.mode === 'brightness' ? '☀'
      : this.mode === 'volume' ? '🔊' : '×2';
  }
}
```

（图标字符可在 Task 14 用 SVG 替换，功能不变。）

- [ ] **Step 4: PlayerPage 接入**

状态：

```ts
@State osdMode: string = 'none';
@State osdText: string = '';
@State osdPercent: number = -1;
@State buffering: boolean = false;
@State orientationMode: PlayerOrientation = 'auto';
@State videoWidth: number = 0;
@State videoHeight: number = 0;
private osdTimer: number = -1;
private windowService: PlayerWindowService = new PlayerWindowService();
```

`aboutToAppear`：`this.orientationMode = AppContext.settings.getPlayerOrientation(); this.windowService.attach(AppContext.ctx!)...`，然后 `startPlayback()`。
`aboutToDisappear`：`this.windowService.restore();` 与现有清理并列。

`showOsd(mode, text, percent, holdMs=600)`：

```ts
private showOsd(mode: string, text: string, percent: number, holdMs: number = 600): void {
  this.osdMode = mode;
  this.osdText = text;
  this.osdPercent = percent;
  if (this.osdTimer >= 0) {
    clearTimeout(this.osdTimer);
  }
  this.osdTimer = setTimeout(() => {
    this.osdTimer = -1;
    this.osdMode = 'none';
  }, holdMs);
}
```

手势：
- `onTouchMove` seek 分支：`this.showOsd('seek', `${TimeFormat.duration(this.positionMs)}  ${delta}`, -1, 900)`，delta 用 `+`/`-` 秒。
- 亮度：`showOsd('brightness','',this.brightnessLevel*100)`；在 `adjustBrightness` 后调用。
- 音量：`showOsd('volume','',this.volume.current()*100)`。
- 双击：`const step=AppContext.settings.getDoubleTapSeekMs(); this.jump(point.x < width/2 ? -step : step); this.showOsd('seek', `${step/1000} 秒`, -1)`.
- 长按开始：`showOsd('speed','2.0× 松开恢复',-1,60000)`; 松开恢复时 `showOsd('speed',`${this.speed}×`, -1)`.

`startAfterPrepared`: after resume seek, apply speed:

```ts
const remembered = AppContext.settings.getRememberSpeed()
  ? AppContext.playbackPrefs.get(this.params.sourceId, this.params.path) : undefined;
this.speed = remembered === undefined ? AppContext.settings.getDefaultSpeed() : remembered;
if (this.speed !== 1) { this.engine.setSpeed(this.speed); }
```

`onSpeed` callback: set `this.speed`, engine, if rememberSpeed `playbackPrefs.put(...); save();`.

Auto-hide: replace 3000 with `AppContext.settings.getAutoHideControlsMs()`.
Buffering: callbacks `onBuffering: (b)=>this.buffering=b`, `onVideoSize: (w,h)=>...`; also set `buffering=true` on prepared until 'playing' state? In `onState('prepared')` set true; in 'playing' set false.
Scan pause: in `onState('playing')` `AppContext.scan.setPlaybackActive(true)`; in paused/completed/error/released and aboutToDisappear `setPlaybackActive(false)`. Do not set false on transient pause? If user pauses, scanning can resume; okay. On buffering start, scan may compete; SMB already loaded; fine.
UI: add `if (this.buffering) LoadingProgress().width(36).height(36)` centered in Stack; add `PlayerOsd(...)` above controls when `osdMode !== 'none'`.
Direction button in more menu or controls: add to PlayerControls prop `onOrientation`; cycle:
```ts
private cycleOrientation(): void {
  const modes: PlayerOrientation[] = ['auto','landscape','portrait'];
  const next = modes[(modes.indexOf(this.orientationMode)+1)%3];
  this.orientationMode = next;
  AppContext.settings.setPlayerOrientation(next);
  AppContext.settings.save();
  this.windowService.applyOrientation(next);
  this.showOsd('speed', next === 'auto' ? '方向：自动' : next === 'landscape' ? '方向：锁定横屏' : '方向：锁定竖屏', -1);
}
```
Call `applyOrientation` after attach in aboutToAppear.

- [ ] **Step 5: 编译**

Run: `BUILD_CMD`

---

## Task 14: 播放控件重做、倍速、队列重排

**Files:**
- Create: `entry/src/main/ets/components/SpeedDialog.ets`
- Create: `entry/src/main/resources/base/media/ic_*.svg`
- Modify: `entry/src/main/ets/components/PlayerControls.ets`
- Modify: `entry/src/main/ets/pages/PlayerPage.ets`

**Interfaces:**
- `PlayerControls` 新 props：`seekStepMs`、`remainingMode`、`buffering`、`orientationLabel`、`hasPrev`、`hasNext`
- 新 callbacks：`onPrev/onNext/onSeekBy(deltaMs)/onToggleTimeMode/onOrientation`
- `SpeedDialog` props：`show: @Link boolean`、`current: number`、`onPick(speed)`

- [ ] **Step 1: 图标资源**

Add SVGs (24×24, white fill) under `entry/src/main/resources/base/media/`:
`ic_back.svg`, `ic_lock.svg`, `ic_unlock.svg`, `ic_play.svg`, `ic_pause.svg`,
`ic_rewind.svg`, `ic_forward.svg`, `ic_prev.svg`, `ic_next.svg`, `ic_speed.svg`,
`ic_aspect.svg`, `ic_orientation.svg`, `ic_more.svg`, `ic_close.svg`, `ic_check.svg`.
All simple paths; no external assets.

- [ ] **Step 2: 重写 PlayerControls**

Properties:

```ts
@Prop seekStepMs: number = 10000;
@Prop remainingMode: boolean = false;
@Prop buffering: boolean = false;
@Prop orientationLabel: string = '自动';
@Prop hasPrev: boolean = false;
@Prop hasNext: boolean = false;
@Prop locked: boolean = false;
@Prop currentSpeed: number = 1;
@Prop previewUris: string[] = [];
@Prop previewIntervalMs: number = 0;
@Prop previewCount: number = 0;
onPrev/onNext/onSeekBy/onToggleTimeMode/onOrientation...
```

Layout:

```ts
Column() {
  if (this.locked) { Button('解锁')... } else {
    Row() { Image($r('app.media.ic_back'))... Text(title)... Image(ic_lock)... }
    Blank()
    if (scrubbing && preview...) { preview }
    Row({ space: 8 }) {
      Text(position)
      Slider(...)
      Text(remainingMode ? `-${duration - position}` : duration)
        .onClick(() => this.onToggleTimeMode())
    }
    Row({ space: 20 }) {
      iconButton($r('app.media.ic_prev'), this.hasPrev, () => this.onPrev())
      iconButton($r('app.media.ic_rewind'), true, () => this.onSeekBy(-this.seekStepMs))
      iconButton(playing ? ic_pause : ic_play, true, ()=>this.onTogglePlay())
      iconButton(ic_forward, true, ()=>this.onSeekBy(this.seekStepMs))
      iconButton(ic_next, this.hasNext, ()=>this.onNext())
    }
    Row({ space: 16 }) {
      iconButton(ic_lock, true, ()=>this.onLock())
      Button(speedLabel)... // 或 ic_speed + 文本
      iconButton(ic_aspect, true, ()=>this.onScale())
      Button(`方向：${orientationLabel}`)...
      iconButton(ic_more, true, ()=>this.onMore())
    }
  }
}
```

`iconButton` 用 `@Builder`：

```ts
@Builder
private iconButton(icon: Resource, enabled: boolean, action: () => void) {
  Button({ type: ButtonType.Circle }) {
    Image(icon).width(24).height(24).fillColor(Color.White)
  }
  .width(44).height(44).backgroundColor('#33FFFFFF')
  .enabled(enabled)
  .opacity(enabled ? 1 : 0.35)
  .accessibilityText('')
  .onClick(action)
}
```

长按快进按钮连续累加：在 PlayerPage 里用 `onSeekBy` 与一个 `repeatTimer`；或者 PlayerControls Button `.gesture(LongPressGesture({repeat:true}).onAction(...))`。简单实现：在 PlayerPage 的 `onSeekBy` 中只跳一次；长按连续放到 Task 14 Step 4。

- [ ] **Step 3: SpeedDialog**

Slider 0.25–4，步进 0.25 + 常用倍速按钮 + 取消/确定。

- [ ] **Step 4: PlayerPage 接线**

- `seekStepMs` from settings.
- `onSeekBy(delta)` → `this.jump(delta)`.
- prev/next：`AppContext.queue`; prev needs new method `previous()` in PlaybackQueue:

```ts
previous(): QueueItem | undefined {
  if (this.index <= 0) return undefined;
  this.index -= 1;
  this.notify();
  return this.items[this.index];
}
```
Add to queue + tests.
- `playPrev`/`playNext` in PlayerPage mirroring advanceNext.
- `onOrientation` cycles.
- `remainingMode` state toggles.
- Speed menu opens `SpeedDialog`; custom speed sets.
- Queue sheet: add up/down/clear buttons; calls `queue.move(index,index-1/1)`; refresh list.
- More menu adds 视频信息/收藏/设置 (navigate routes) — info sheet in Task 15.
- `autoPlayNext` setting gates the completed handler.
- Auto-hide setting already in Task 13.

- [ ] **Step 5: 编译**

Run: `BUILD_CMD`

---

## Task 15: 视频信息面板

**Files:**
- Create: `entry/src/main/ets/components/MediaInfoSheet.ets`
- Modify: `entry/src/main/ets/pages/PlayerPage.ets`
- Modify: `entry/src/main/ets/pages/BrowsePage.ets`
- Modify: `entry/src/main/ets/components/DetailsSheet.ets`

**Interfaces:**
- `MediaInfoSheet` props：`title: string`、`sourceLabel: string`、`path: string`、`size: number`、`durationMs: number`、`width: number`、`height: number`、`container: string`、`videoCodec: string`、`audioCodec: string`、`onCopyPath/onClose`
- `ContainerProbe` result already available via `CompatDecision.probe`

- [ ] **Step 1: 组件实现**

展示行：名称、来源、路径、容器、视频编码、音频编码、分辨率、帧率（无则隐藏）、码率、时长、大小。复制路径按钮。关闭按钮。

- [ ] **Step 2: 接入播放器**

`@State infoVisible: boolean = false; @State infoText...` 在 more 菜单打开：
- `AppContext.compat.check(this.source, item)` 取 `decision.probe`。
- duration from engine, width/height from `videoSize` or meta.
- bitrate = size*8 / durationSeconds.

- [ ] **Step 3: 接入浏览页与最近详情**

浏览长按「详情」：`AppContext.compat.check` + meta → 打开同一组件。
`DetailsSheet` 增加「加入收藏」「视频信息」按钮，回调由 RecentAddedPage 实现。

- [ ] **Step 4: 编译**

Run: `BUILD_CMD`

---

## Task 16: 首页聚合

**Files:**
- Create: `entry/src/main/ets/components/ContinueCard.ets`
- Create: `entry/src/main/ets/components/LibraryRow.ets`
- Modify: `entry/src/main/ets/pages/SourcesPage.ets`
- Modify: `entry/src/main/ets/common/NavigationRoutes.ets`
- Modify: `entry/src/main/ets/pages/Index.ets`

**Interfaces:**
- `ContinueCard` props: `entry: HistoryEntry`、`onOpen: () => void`
- `LibraryRow` props: `name/path/sourceLabel/progressRatio/progressLabel/coverUri/thumbUri/onOpen/onRemove`

- [ ] **Step 1: ContinueCard**

- aboutToAppear: `coverUri = AppContext.cover.coverUri(mediaKey(...)); thumbUri = await AppContext.thumb.cachedPath(...)`.
- build: Stack 220×124 封面/缩略图/占位 + 底部进度条；名称；`remainingLabel`。
- 进度条用 `Progress({ value: ratio*100, total: 100, type: ProgressType.Linear })`。

- [ ] **Step 2: SourcesPage 首页区块**

状态：

```ts
@State continueEntries: HistoryEntry[] = [];
@State recentEntries: RecentEntry[] = [];
@StorageProp('scanRunning') scanRunning: boolean = false;
@StorageProp('scanLabel') scanLabel: string = '';
@StorageProp('scanCount') scanCount: number = 0;
@StorageProp('scanDoneToken') @Watch('onScanDone') scanDoneToken: number = 0;
@StorageLink('libraryRefreshToken') @Watch('onLibraryChanged') libraryToken: number = 0;
@StorageLink('sourcesRefreshToken') @Watch('onSourcesRefresh') sourcesToken: number = 0;
```

`aboutToAppear`: sources；`loadHome()`；`AppContext.scan.ensureScanned(false);`
`onShown`: `this.sources = AppContext.sourceStore.list(); this.loadHome();`
`loadHome()`:
- enabled sources map.
- history list filter: enabled source && isContinueWatching; take 10.
- recent: for each enabled source `indexStore.load(id)` (store instance from AppContext.recentIndex), collect non-missing/hidden, sort by modified/firstSeen desc, take 8.
`openContinue(entry)`: build queue from `continueEntries` playable; `AppContext.queue.set(list, index)`; push player.
`openRecent(entry)`: same as RecentAddedPage.openEntry but simpler: build queue from recentEntries playable.

UI order: top actions (搜索/收藏/历史/设置/添加), scan status row, Continue horizontal List, Recent grid (use VideoCard with cachedThumbUri and no source), Sources list.

- [ ] **Step 3: 路由**

`NavigationRoutes` add `FAVORITES = 'favorites'`, `SETTINGS_GENERAL = 'settingsGeneral'`.
`Index.pageMap` register `FavoritesPage`, `GlobalSettingsPage` (created in Task 17/19; add stubs if needed).

- [ ] **Step 4: 编译**

Run: `BUILD_CMD`

---

## Task 17: 历史页与收藏页

**Files:**
- Modify: `entry/src/main/ets/pages/HistoryPage.ets`
- Create: `entry/src/main/ets/pages/FavoritesPage.ets`
- Modify: `entry/src/main/ets/pages/Index.ets`

**Interfaces:**
- `FavoritesPage` uses `AppContext.favorites`

- [ ] **Step 1: HistoryPage**

- 使用 `LibraryRow` 显示缩略图、进度条、`remainingLabel`、更新时间。
- 顶部「清空」按钮：确认后 `AppContext.historyStore.clear(); save(); reload();`
- 监听 `historyRefreshToken` 与 `onShown` 刷新。
- 删除单条保留，确认可加。

- [ ] **Step 2: FavoritesPage**

- 列表来自 `AppContext.favorites.list()`，过滤来源存在；`LibraryRow` 显示来源名、进度。
- 顶部「全部播放」：构建可播放队列并 push Player。
- 单条移除：`favorites.remove; save; reload`。
- 监听 `favoritesRefreshToken`。
- 空状态。

- [ ] **Step 3: 路由注册**

`Index.pageMap` 增加 `FavoritesPage`。

- [ ] **Step 4: 编译**

Run: `BUILD_CMD`

---

## Task 18: 浏览页时长/进度与偏好持久化

**Files:**
- Modify: `entry/src/main/ets/pages/BrowsePage.ets`
- Modify: `entry/src/main/ets/components/VideoCard.ets`

**Interfaces:**
- Uses `MediaMetaStore`、`HistoryStore`、`AppSettings`
- `VideoCard` props：`progressRatio`、`progressLabel`、`cachedThumbUri`

- [ ] **Step 1: 扩展 VideoCard**

Add props:

```ts
@Prop progressRatio: number = 0;
@Prop progressLabel: string = '';
@Prop cachedThumbUri: string = '';
```

Image order: cover → cachedThumbUri → localThumb → placeholder.
Under subtitle, add:

```ts
if (this.progressRatio > 0) {
  Progress({ value: this.progressRatio * 100, total: 100, type: ProgressType.Linear })
    .width('100%').height(3).color('#2a7').backgroundColor('#33FFFFFF')
  Text(this.progressLabel).fontSize(10).fontColor('#888').width('100%')
}
```

- [ ] **Step 2: BrowsePage**

`aboutToAppear`：

```ts
this.sortMode = AppContext.settings.getBrowseSortMode();
this.grid = AppContext.settings.getBrowseGridView();
this.onlyPlayable = AppContext.settings.getBrowseOnlyPlayable();
```

排序/视图/仅可播切换时写入 settings + save。
`load()` 成功后 `fillDurations()`、`rebuildProgress()`。
`fillDurations()`: 对每个文件读 meta，填充 `item.durationMs`。
`rebuildProgress()`: 用 history list 建 map。
传给 VideoCard 的 `progressRatio`/`progressLabel`。
`cachedThumbUri`: 空（浏览页继续用 source 实时生成）。

- [ ] **Step 3: 编译**

Run: `BUILD_CMD`

---

## Task 19: 主题与全局设置中心

**Files:**
- Create: `entry/src/main/ets/service/theme/AppTheme.ets`
- Create: `entry/src/main/ets/service/theme/ThemeService.ets`
- Create: `entry/src/main/ets/pages/GlobalSettingsPage.ets`
- Create: `entry/src/test/ThemeResolve.test.ets`
- Modify: `entry/src/main/ets/entryability/EntryAbility.ets`
- Modify: `entry/src/main/ets/common/NavigationRoutes.ets`
- Modify: `entry/src/main/ets/pages/Index.ets`
- Modify: `entry/src/main/ets/pages/SettingsPage.ets`
- Modify: 主要页面与组件颜色

**Interfaces:**
- `ThemeColors`、`AppTheme.colors(dark)`
- `AppTheme.isDark(mode, systemDark): boolean`
- `ThemeService.apply(ctx, mode, systemDark)`

- [ ] **Step 1: 写失败测试**

```ts
import { describe, it, expect } from '@ohos/hypium';
import { AppTheme } from '../main/ets/service/theme/AppTheme';

export default function themeResolveTest() {
  describe('ThemeResolve', () => {
    it('resolvesMode', 0, () => {
      expect(AppTheme.isDark('system', true)).assertTrue();
      expect(AppTheme.isDark('system', false)).assertFalse();
      expect(AppTheme.isDark('dark', false)).assertTrue();
      expect(AppTheme.isDark('light', true)).assertFalse();
    });
    it('colorsDiffer', 0, () => {
      expect(AppTheme.colors(true).background === AppTheme.colors(false).background).assertFalse();
    });
  });
}
```

- [ ] **Step 2: 实现**

`AppTheme`：

```ts
import { ThemeMode } from '../library/AppSettings';

export interface ThemeColors {
  background: string;
  surface: string;
  surfaceAlt: string;
  textPrimary: string;
  textSecondary: string;
  divider: string;
  accent: string;
  danger: string;
  inputBg: string;
}

export class AppTheme {
  static isDark(mode: ThemeMode, systemDark: boolean): boolean {
    return mode === 'dark' || (mode === 'system' && systemDark);
  }

  static colors(dark: boolean): ThemeColors {
    if (dark) {
      return {
        background: '#121212', surface: '#1E1E1E', surfaceAlt: '#252525',
        textPrimary: '#F2F2F2', textSecondary: '#9E9E9E', divider: '#333333',
        accent: '#2A7', danger: '#E5534B', inputBg: '#2A2A2A'
      };
    }
    return {
      background: '#FFFFFF', surface: '#FFFFFF', surfaceAlt: '#F5F5F5',
      textPrimary: '#1A1A1A', textSecondary: '#888888', divider: '#E5E5E5',
      accent: '#2A7', danger: '#C33', inputBg: '#F2F2F2'
    };
  }
}
```

`ThemeService`：

```ts
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { ThemeMode } from '../library/AppSettings';
import { AppTheme } from './AppTheme';

export class ThemeService {
  static systemDark(ctx: common.UIAbilityContext): boolean {
    return ctx.configuration.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }

  static apply(ctx: common.UIAbilityContext, mode: ThemeMode, systemDark: boolean): void {
    const dark = AppTheme.isDark(mode, systemDark);
    AppStorage.setOrCreate('isDark', dark);
    try {
      ctx.getApplicationContext().setColorMode(
        mode === 'dark' ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
          : mode === 'light' ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
            : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (e) {
      console.warn(`应用主题失败: ${(e as Error).message}`);
    }
  }
}
```

`EntryAbility`:
- onCreate: after `AppContext.init`, call `ThemeService.apply(this.context, AppContext.settings.getThemeMode(), ThemeService.systemDark(this.context));`
- override `onConfigurationUpdate(newConfig: Configuration): void` → reapply.
- onForeground: apply + scan.

- [ ] **Step 3: GlobalSettingsPage**

Sections with builders:
- 播放：双击间隔（Select 5/10/20/30）、快进步长（5/10/15/30）、默认倍速（Select 0.5/0.75/1/1.25/1.5/2/3/4）、按片记忆（Toggle）、自动连播（Toggle）、自动隐藏（2/4/6/8 秒）、默认方向（自动/横屏/竖屏）。
- 外观：主题三选。
- 存储：缓存大小 + 清理（move from SettingsPage），默认封面时间（move）。
- 关于：版本。
Each change: set + save + apply theme if needed.

- [ ] **Step 4: 主题覆盖**

For each listed page/component:
1. Add `@StorageProp('isDark') isDark: boolean = false;`
2. In `build()` start: `const c = AppTheme.colors(this.isDark);` (ArkUI allows local const in build? It allows statements in build? Typically build only UI syntax; local const may not be allowed in build. Use a getter `private colors(): ThemeColors { return AppTheme.colors(this.isDark); }` and reference `this.colors().background`.)
3. Replace hardcoded colors:
   - page background → `.backgroundColor(this.colors().background)`
   - text default → `.fontColor(this.colors().textPrimary)`
   - secondary `#888/#666/#aaa` → `textSecondary`
   - divider `#e5e5e5` → `divider`
   - input/buttons `#f2f2f2` → `surfaceAlt` or `inputBg`
   - danger `#c33` → `danger`
   - card placeholder `#eeeeee` → `surfaceAlt`
   - overlay colors stay.
4. Dialog backgrounds `Color.White` → `this.colors().surface`.
Cover: SourcesPage, BrowsePage, RecentAddedPage, SearchPage, HistoryPage, FavoritesPage, SettingsPage, GlobalSettingsPage, VideoCard, EmptyState, DetailsSheet, SourceEditDialog, CoverPickerDialog, FileActionsSheet, MediaInfoSheet, RenameDialog, ContinueCard, LibraryRow. Player/PlayerControls/PlayerOsd stay dark.

- [ ] **Step 5: 路由与入口**

- Add `SETTINGS_GENERAL` route and page in `Index`.
- Home gear button pushes it.
- Player more menu adds "设置" pushing it.
- `SettingsPage` 移除缓存/封面时间区块与相关方法（`clearCache`/`saveCoverSeconds`/`cacheSize`/`coverSecondsText`），保留来源级。
- `SettingsPage` 顶部加「全局设置」按钮。

- [ ] **Step 6: 运行测试与编译**

Run: `UNIT_TEST_CMD` + `BUILD_CMD`
Expected: ThemeResolve 用例通过；构建成功。

---

## Task 20: 回归、构建与真机走查

**Files:**
- Modify: `docs/验收记录.md`
- Test: 现有与新增测试

- [ ] **Step 1: 全量单元测试**

Run: `UNIT_TEST_CMD`
Expected: 全部 suite 通过（含新增 9 个）。

- [ ] **Step 2: 构建 HAP**

Run: `BUILD_CMD`
Expected: 生成 `entry/build/default/outputs/default/entry-default-signed.hap`。

- [ ] **Step 3: 安装并执行设备测试**

Run:
```bash
"/c/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe" install -r entry/build/default/outputs/default/entry-default-signed.hap
```
Expected: `install success`。
设备测试：构建 `entry@ohosTest` 后执行 README 中的 `aa test` 命令，预期 `LocalFileOps` 与现有套件全部通过。

- [ ] **Step 4: 真机走查清单**

逐项验证并截图：
1. 播放页全屏、方向三态、返回恢复；
2. 横滑/亮度/音量/双击/长按 OSD；
3. 缓冲加载圈；
4. 本地与 SMB 删除/重命名/多选；
5. 来源编辑密码、测试连接、禁用/启用、删除确认、重新授权；
6. 首页继续观看/最近添加/扫描状态；
7. 历史缩略图/进度/清空；
8. 收藏添加/移除/全部播放；
9. 队列重排/重启恢复；
10. 倍速自定义/按片记忆/双击间隔；
11. 控件横竖屏布局、上一集/下一集、更多菜单；
12. 视频信息面板；
13. 深浅主题切换、重启保持。
Expected: 无阻断问题；记录偏差与已知限制。

- [ ] **Step 5: 更新验收记录**

在 `docs/验收记录.md` 追加第二轮章节，列出用例、证据、偏差与未验证项。

---

## 自检结果

- **Spec 覆盖**：F1→Task 13；F2→Task 13；F3→Task 9/10/11；F4→Task 12；F5→Task 16；F6→Task 3/18；F7→Task 6/7/8；F8→Task 4/5/11/12/17；F9→Task 13/14；F10→Task 14；F11→Task 15；F12→Task 1/19。
- **占位符**：无 TBD/TODO；所有新增服务均有签名与关键实现；UI 任务给出精确状态、回调与布局片段。
- **类型一致性**：`MediaMeta`、`MediaProbe`、`FavoriteEntry`、`QueueSnapshot`、`PlayerOrientation`、`ThemeMode` 在首次定义的任务中被后续任务一致引用。
- **未覆盖**：分享 API 在个别设备可能不可用，代码已按 best-effort 处理；SMB 写操作依赖服务器 ACL，无法在无 NAS 的自动化中覆盖，列入真机走查。
