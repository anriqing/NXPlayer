# External Subtitles, Multi-Track & Gesture Guide Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add external subtitle support (SRT/ASS/SSA/VTT with matching, styles, offset, persistence), multi-audio and embedded-subtitle track switching, a first-run gesture guide, and a reorganized player action bar/more menu.

**Architecture:** External subtitles are parsed in pure ArkTS utilities and rendered by an ArkUI overlay driven by a 100 ms position timer; audio/subtitle tracks come from AVPlayer `getTrackDescription`/`selectTrack` wrapped in `PlayerEngine` and restored in a bounded step before resume-seek/play; UI entries move into a scrollable chip row plus grouped more menu, with a reusable gesture guide overlay.

**Tech Stack:** ArkTS / ArkUI, HarmonyOS API 26 (min API 24), AVPlayer, `@kit.MediaKit`, `@kit.CoreFileKit`, `@ohos/hypium` local and device tests.

**Spec:** `docs/superpowers/specs/2026-12-16-subtitles-tracks-gesture-guide-design.md`

## Global Constraints

- Target SDK API 26; compatible SDK 6.1.1(24); use only APIs available since API 12–24 (do not use `getCurrentTrack`, which is API 26).
- Playback page stays dark; do not redesign its visual language.
- Local tests (`entry/src/test`) must stay pure logic with no `@ohos`/`@kit` imports; device API/file IO tests go in `entry/src/ohosTest/ets/test`.
- Local test command: `export PATH="/c/Program Files/Huawei/DevEco Studio/tools/node:/c/Program Files/Huawei/DevEco Studio/jbr/bin:$PATH" && export DEVECO_SDK_HOME="C:/Program Files/Huawei/DevEco Studio/sdk" && "/c/Program Files/Huawei/DevEco Studio/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default -p product=default test --no-daemon`.
- Build command: same env with `--mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon`.
- ohosTest build command: same env with `--mode module -p module=entry@ohosTest -p product=default -p buildMode=debug assembleHap --no-daemon`.
- Device integration test command: `hdc shell aa test -b com.nxplayer.app -m entry_test -s unittest OpenHarmonyTestRunner -s timeout 300000`.
- Do not commit unless the user asks.
- Exact constants: `SUBTITLE_MAX_BYTES = 2 * 1024 * 1024`, `SUBTITLE_PREFS_MAX_ENTRIES = 1000`, subtitle timer `100 ms`, track-restore budget `1200 ms`, offset range `±60000` step `500`, default font `medium`.

## Review Focus

- Malformed/large/mixed-encoding subtitle files and overlapping bilingual cues: must skip bad entries without throwing and never stall playback — pinned in Task 1 tests (`parseSubtitle` malformed/overlap, `detectSubtitleEncoding` GBK fallback) and Task 9 `decodeSubtitle` device test.
- Saved external/local subtitle disappears or fails to parse on next play: must clear preference, fall back to auto-match once with the exact toast, and manual failure must leave the previous selection/preference untouched — pinned in Task 5 decision tests and Task 11 integration steps.
- Restoring a saved audio track fails, hangs, or file has a changed track layout: must never block resume-seek/`play()`, must skip restore and fall back to default track — pinned in Task 3 `restorableAudioTrack` tests and Task 12 timeout/error guards + Task 16 device check.
- Changing subtitle style in settings while the player page stays on the navigation stack: overlay must refresh immediately on return and auto-hide must resume — pinned in Task 11 `refreshSubtitleStyle` + Task 13 `settingsRevision` emission, verified in Task 16 device walkthrough.
- Old `settings.json` / `subtitle-prefs.json` with missing or invalid fields: must normalize to defaults without losing existing preferences — pinned in Task 4 `AppSettings` tests and Task 6 `SubtitlePrefsStore` device test.

---

### Task 1: Pure subtitle parser and encoding detection

**Files:**
- Create: `entry/src/main/ets/utils/SubtitleParser.ets`
- Create: `entry/src/test/SubtitleParser.test.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces: `interface SubtitleCue { startMs: number; endMs: number; text: string }`
- Produces: `type SubtitleEncoding = 'utf-8' | 'utf-16le' | 'utf-16be' | 'gb18030'`
- Produces: `detectSubtitleEncoding(bytes: Uint8Array): SubtitleEncoding`
- Produces: `parseSubtitle(text: string, ext: string): SubtitleCue[]`
- Produces: `activeCuesAt(cues: SubtitleCue[], timeMs: number): string`

- [ ] **Step 1: Write failing tests**

In `SubtitleParser.test.ets` use hypium (`describe/it/expect`) covering:
- SRT: `parseSubtitle('1\r\n00:00:01,500 --> 00:00:03,000\r\n<i>你好</i>\r\n世界\r\n', 'srt')` → one cue `{startMs:1500,endMs:3000,text:'你好\n世界'}`; out-of-order cues sorted; dot millisecond separator accepted; cue with no index accepted.
- VTT: header `WEBVTT`, `NOTE` block ignored, cue id line ignored, settings after timestamp ignored, `00:05.000 --> 00:07.000` parsed as 5000–7000.
- ASS/SSA: `[Events]` with reordered `Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text`, dialogue containing commas in text, `{\an8}顶部\N第二行` → `顶部\n第二行`; `0:00:01.50` → 1500 ms.
- `detectSubtitleEncoding`: UTF-8 BOM → `utf-8`; UTF-16LE BOM `FF FE` → `utf-16le`; UTF-16BE BOM `FE FF` → `utf-16be`; valid UTF-8 bytes with Chinese → `utf-8`; invalid UTF-8 bytes (e.g. `[0xD6,0xD0,0xCE,0xC4]`) → `gb18030`.
- `parseSubtitle('garbage', 'srt')` returns `[]` without throwing; empty input returns `[]`.
- `activeCuesAt`: returns cue active at exact start, `''` at exact `endMs`, joins two overlapping cues with `\n` (max 4), `''` outside range.

- [ ] **Step 2: Run local tests**

Run the local test command. Expected: FAIL because `utils/SubtitleParser` does not exist.

- [ ] **Step 3: Implement `utils/SubtitleParser.ets`**

Rules from SPEC A2/A4:
- `detectSubtitleEncoding` checks BOM first, then validates strict UTF-8 byte sequences (including multi-byte continuation bytes and overlong/surrogate rejection); else returns `'gb18030'`.
- `parseSubtitle` dispatches on `ext.toLowerCase()`: `srt`/`vtt` share a timestamp-cue parser handling both comma/dot milliseconds and optional `HH:`; strip `<...>` tags; `ass`/`ssa` parse `[Events]` using `Format:` column order and split dialogue fields with the last field keeping commas; remove `{...}`, convert `\N`/`\n` to newline and `\h` to space; trim text; drop entries with `endMs <= startMs` or empty text; stable sort by `startMs`.
- `activeCuesAt` binary-searches the last index with `startMs <= timeMs`, walks backwards while cues can still overlap is not required; collect from that index forward while `startMs <= timeMs` (at most 4 cues whose `endMs > timeMs`), join texts with `\n`.

- [ ] **Step 4: Register and run tests**

Add `import subtitleParserTest from './SubtitleParser.test';` and `subtitleParserTest();` to `entry/src/test/List.test.ets`. Run local tests; expected PASS.

---

### Task 2: Subtitle file matching

**Files:**
- Create: `entry/src/main/ets/utils/SubtitleMatch.ets`
- Create: `entry/src/test/SubtitleMatch.test.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces: `isSubtitleFile(name: string): boolean`
- Produces: `subtitleCandidates(videoName: string, files: string[]): string[]`

- [ ] **Step 1: Write failing tests**

Assertions:
- `isSubtitleFile` true for `.SRT`, `.ass`, `.ssa`, `.vtt`; false for `.mkv`, `.txt`, `srt` without dot.
- `subtitleCandidates('Movie.mkv', ['Movie.en.srt', 'Movie.srt', 'Movie.zh.srt', 'Movie2.srt', 'Other.srt', 'Movie.chs.ass'])` → `['Movie.srt', 'Movie.chs.ass', 'Movie.zh.srt', 'Movie.en.srt']`; exact first, then Chinese-tag candidates sorted naturally, then other prefix matches; `Movie2.srt` and `Other.srt` excluded.
- Matching is case-insensitive on base names; separators `.` `_` `-` and space accepted; unrelated prefix not accepted.
- Non-subtitle files passed in `files` are filtered out.

- [ ] **Step 2: Run local tests to confirm failure.**

- [ ] **Step 3: Implement `SubtitleMatch.ets`**

`videoBase` = video name without last extension; candidate base = filename without last extension; prefix check on lowercased bases; Chinese tag regex `/(^|[._\- ])(zh|chs|cht|chi|sc|tc|gb|简体|繁体|中字)/` or base ends with those tokens; sort with `naturalCompare` from `utils/NaturalCompare`.

- [ ] **Step 4: Register and run tests; expected PASS.**

---

### Task 3: Track mapper and audio restore selection

**Files:**
- Create: `entry/src/main/ets/service/play/TrackMapper.ets`
- Create: `entry/src/test/TrackMapper.test.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces `TrackOption`, `MediaTracks` (exact fields from SPEC B1)
- Produces: `mapTracks(descriptions: TrackDescription[], selected: number[]): MediaTracks` where `type TrackDescription = { [key: string]: Object }`
- Produces: `codecLabel(mime: string): string`
- Produces: `restorableAudioTrack(pref: { trackIndex: number; language?: string; name?: string } | undefined, tracks: MediaTracks): number | undefined`
- Consumes: `media.MediaDescriptionKey` string values (`'track_index'`, `'track_type'`, `'codec_mime'`, `'language'`, `'track_name'`, `'channel_count'`, `'sample_rate'`) — use literal keys in this pure file; `PlayerEngine` passes `media.MediaDescription[]` cast as `TrackDescription[]`.

- [ ] **Step 1: Write failing tests**

- map descriptions with track types `0` (audio), `1` (video), `2` (subtitle), skip video; audio tracks include index/mime/language/name/channels; subtitle tracks mapped; `selected` marks matching indexes; unknown selected index tolerated.
- name fallback: `track_name` → `language` → `音轨 1`/`字幕 1`.
- `codecLabel`: `'audio/mp4a-latm'→'AAC'`, `'audio/ac-3'→'AC3'`, `'audio/eac3'→'EAC3'`, `'audio/opus'→'OPUS'`, unknown `'audio/xyz'→'XYZ'`.
- `restorableAudioTrack` returns undefined when pref undefined, when only one track, when index not present, when pref name/language both present and neither matches the target track; returns index when matches.

- [ ] **Step 2: Run tests to confirm failure.**

- [ ] **Step 3: Implement `TrackMapper.ets`**

Read numeric `track_index`/`track_type`, string values defensively (`typeof value === 'string' ? value : ''`); `selected` array may be empty; do not import `@kit.MediaKit`.

- [ ] **Step 4: Register and run tests; expected PASS.**

---

### Task 4: AppSettings subtitle style, auto-load and guide flag

**Files:**
- Modify: `entry/src/main/ets/service/library/AppSettings.ets`
- Modify: `entry/src/test/AppSettings.test.ets`

**Interfaces:**
- Produces types: `SubtitleFontScale = 'small' | 'medium' | 'large' | 'xlarge'`, `SubtitleColor = 'white' | 'yellow'`, `SubtitleBackground = 'none' | 'translucent' | 'black'`, `SubtitleBottomGap = 'low' | 'medium' | 'high'`
- Produces getters/setters: `getSubtitleFontScale()/setSubtitleFontScale(v)`, `getSubtitleColor()/setSubtitleColor(v)`, `getSubtitleOutline()/setSubtitleOutline(v)`, `getSubtitleBackground()/setSubtitleBackground(v)`, `getSubtitleBottomGap()/setSubtitleBottomGap(v)`, `getAutoLoadSubtitle()/setAutoLoadSubtitle(v)`, `getGestureGuideSeen()/setGestureGuideSeen(v)`.
- AppSettingsData adds fields: `subtitleFontScale`, `subtitleColor`, `subtitleOutline`, `subtitleBackground`, `subtitleBottomGap`, `autoLoadSubtitle`, `gestureGuideSeen`.

- [ ] **Step 1: Add tests** in existing `AppSettings.test.ets`:
  - `AppSettings.normalize(undefined)` defaults: font `medium`, color `white`, outline `true`, background `translucent`, gap `medium`, autoLoad `true`, guideSeen `false`.
  - Invalid values (`font:'huge'`, `color:'red'`, `background:'solid'`, `gap:'top'`) normalize to defaults.
  - Old JSON without new fields keeps existing fields (e.g. `doubleTapSeekMs`) and adds defaults.
  - Setter/getter round trip for every new field.

- [ ] **Step 2: Run local tests; expected FAIL.**

- [ ] **Step 3: Implement fields, input type additions, normalize pick helpers and accessors** in `AppSettings.ets` following existing `pickTheme`/`pickOrientation` style.

- [ ] **Step 4: Run local tests; expected PASS.**

---

### Task 5: Subtitle preference types and start decision logic

**Files:**
- Create: `entry/src/main/ets/service/subtitle/SubtitleTypes.ets`
- Create: `entry/src/main/ets/utils/SubtitleDecision.ets`
- Create: `entry/src/test/SubtitleDecision.test.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces (in `SubtitleTypes.ets`):
  ```ts
  export type SubtitleChoice =
    | { kind: 'auto' }
    | { kind: 'off' }
    | { kind: 'embedded'; trackIndex: number }
    | { kind: 'external'; path: string }
    | { kind: 'localFile'; fileId: string; label: string };
  export interface AudioChoice { trackIndex: number; language?: string; name?: string; }
  export interface SubtitlePreference {
    subtitle: SubtitleChoice; offsetMs: number; audio?: AudioChoice; updatedAt: number;
  }
  export const SUBTITLE_OFFSET_MIN_MS = -60000;
  export const SUBTITLE_OFFSET_MAX_MS = 60000;
  export const SUBTITLE_OFFSET_STEP_MS = 500;
  export function clampOffset(ms: number): number;
  ```
- Produces (in `SubtitleDecision.ets`):
  ```ts
  export interface SubtitleStartInput {
    pref: SubtitlePreference | undefined;
    candidates: string[];
    autoLoad: boolean;
    embeddedAvailable: boolean;
    localFileExists: boolean;
  }
  export interface SubtitleStartDecision {
    action: 'off' | 'autoExternal' | 'external' | 'localFile' | 'embedded';
    externalPath?: string;
    trackIndex?: number;
    clearPref: boolean;
    toast?: string;
  }
  export function decideSubtitleStart(input: SubtitleStartInput): SubtitleStartDecision;
  ```
- Consumes: `SubtitleChoice`, `SubtitlePreference` from Task 5 types.

- [ ] **Step 1: Write failing tests** matching SPEC A6:
  - no pref + autoLoad + candidates `['a.srt']` → `{action:'autoExternal', externalPath:'a.srt', clearPref:false}`; no candidates → `action:'off', clearPref:false, no toast`.
  - no pref + autoLoad=false → `off`, no toast.
  - pref off → `off`, clearPref false (never auto-match).
  - pref external `'a.srt'` present in candidates → `external`, externalPath `'a.srt'`, clearPref false, no toast.
  - pref external missing, candidates `['b.srt']` → `autoExternal` `'b.srt'`, clearPref true, toast `'上次选择的字幕不可用，已自动匹配同名字幕'`.
  - pref external missing, no candidates → `off`, clearPref true, toast `'上次选择的字幕不可用，已关闭字幕'`.
  - pref localFile exists=true → `localFile`; exists=false behaves like external-missing fallback.
  - pref embedded embeddedAvailable=true → `embedded` trackIndex; false with candidates → `autoExternal` + same toast, clearPref true; false no candidates → `off` + closed toast.
  - `clampOffset` clamps -70000→-60000, 70000→60000, rounds to 500? (clamp only; rounding applied by caller).

- [ ] **Step 2: Run local tests; expected FAIL.**

- [ ] **Step 3: Implement `SubtitleTypes.ets` and `decideSubtitleStart`** exactly per A6; `localFile` action returns `clearPref:false` and caller resolves the copy path from `pref.subtitle.fileId`; autoLoad false with stale explicit pref still honors the pref (do not override explicit selection).

- [ ] **Step 4: Register and run tests; expected PASS.**

---

### Task 6: SubtitlePrefsStore, AppContext and Limits

**Files:**
- Create: `entry/src/main/ets/service/subtitle/SubtitlePrefsStore.ets`
- Create: `entry/src/ohosTest/ets/test/SubtitlePrefsStore.test.ets`
- Modify: `entry/src/ohosTest/ets/test/List.test.ets`
- Modify: `entry/src/main/ets/common/AppContext.ets`
- Modify: `entry/src/main/ets/common/Constants.ets`

**Interfaces:**
- Produces `class SubtitlePrefsStore`:
  - `constructor(path: string)`; `load(): void`; `save(): void`
  - `get(sourceId: string, path: string, size: number): SubtitlePreference | undefined`
  - `put(sourceId: string, path: string, size: number, pref: SubtitlePreference): void` (sets `updatedAt = Date.now()` if 0, enforces max 1000 entries evicting oldest `updatedAt`, saves in-memory; call `save()` separately or inside `put`? Decide: `put` mutates memory only following `ProgressStore`/`Favorites` patterns; call `save()` explicitly. `load()` tolerates corrupt JSON as empty.)
  - `remove(sourceId: string, path: string, size: number): void`
  - internal key `${sourceId}|${path}|${size}`.
- `Limits.SUBTITLE_MAX_BYTES = 2 * 1024 * 1024`, `Limits.SUBTITLE_PREFS_MAX_ENTRIES = 1000`.
- `AppContext.subtitlePrefs: SubtitlePrefsStore = new SubtitlePrefsStore('')`; in `init()` `AppContext.subtitlePrefs = new SubtitlePrefsStore(`${files}/subtitle-prefs.json`); AppContext.subtitlePrefs.load();`.

- [ ] **Step 1: Write ohosTest** using `abilityDelegatorRegistry.getAbilityDelegator().getAppContext().filesDir` like `AtomicJsonFile.test.ets`: put/get round trip, overwrite, remove, size change yields separate key/undefined, corrupt file loads empty, 1001 entries prunes to 1000 keeping newest by `updatedAt`, reload from disk persists.

- [ ] **Step 2: Build `entry@ohosTest` / run local compile check; expected FAIL until store exists.** (Use README ohosTest build flow if defined; otherwise `assembleHap` + hdc device test.)

- [ ] **Step 3: Implement `SubtitlePrefsStore` with `AtomicJsonFile.read/write` and `ensureDir`**, then wire `Constants` and `AppContext`.

- [ ] **Step 4: Run device integration test (after building ohosTest HAP) or at minimum confirm build + local tests PASS.**

---

### Task 7: List sibling subtitle files on local and SMB sources

**Files:**
- Modify: `entry/src/main/ets/service/media/MediaSource.ets`
- Modify: `entry/src/main/ets/service/media/LocalSource.ets`
- Modify: `entry/src/main/ets/service/media/SmbSource.ets`
- Modify: `entry/src/ohosTest/ets/test/LocalFileOps.test.ets` (or new `LocalSubtitleList.test.ets` + `List.test.ets`)

**Interfaces:**
- Adds to `MediaSource`: `listSubtitleFiles(dirPath: string): Promise<string[]>`
- `LocalSource`: list `this.pathOf(dirPath)` with `fs.listFileSync`, keep files (stat isDirectory false) where `isSubtitleFile(name)`, sort with `naturalCompare`.
- `SmbSource`: `this.client.list(dirPath)` keep `!entry.isDir && isSubtitleFile(entry.name)`, map `entry.name`, sort with `naturalCompare`.

- [ ] **Step 1: Add device test for `LocalSource.listSubtitleFiles`** using existing `LocalFileOps.test.ets` pattern: create temp dir with `a.srt`, `a.ass`, `a.txt`, `b.mkv`, `A.SRT`; expect only subtitle files sorted.
- [ ] **Step 2: Implement interface and both sources** (import `isSubtitleFile` from `utils/SubtitleMatch`, `naturalCompare`).
- [ ] **Step 3: Build (all call sites compile) and run local tests + device test; expected PASS.**

---

### Task 8: PlayerEngine track APIs and real-device probe

**Files:**
- Modify: `entry/src/main/ets/service/play/PlayerEngine.ets`
- Create: `docs/spike/2026-12-16-track-probe.md` (append results)

**Interfaces:**
- Produces on `PlayerEngine`:
  - `async getTracks(callbacks?: { onSubtitleUpdate?: (info: { startTime?: number; duration?: number; text?: string }) => void }): Promise<MediaTracks>` — internally `getTrackDescription()` + `getSelectedTracks()` (catch → empty selected), map via `mapTracks(descriptions as TrackDescription[], selected)`. Called only in `prepared`/`playing`/`paused`; catches and returns empty `{audio:[],subtitles:[]}` on failure.
  - `async selectTrack(index: number): Promise<boolean>` — returns true on resolve, false on rejection (logs warn), checks state in `prepared|playing|paused`.
  - `async deselectTrack(index: number): Promise<boolean>`
  - `registerSubtitleListener(cb: (info: { startTime?: number; duration?: number; text?: string }) => void): void` / `clearSubtitleListener(): void` — calls `player.on('subtitleUpdate', cb)` / `player.off('subtitleUpdate')` guarded try/catch; `release()` calls `clearSubtitleListener()`.
- Note: plan naming matches SPEC `onSubtitleUpdate/offSubtitleUpdate`; use those exact names instead of register/clear to match spec: `onSubtitleUpdate(cb: SubtitleUpdateListener): void`, `offSubtitleUpdate(): void`; export `type SubtitleUpdateListener = (info: { startTime?: number; duration?: number; text?: string }) => void`.

- [ ] **Step 1: Implement track methods in `PlayerEngine.ets`** using `media.MediaType` filtering only inside `TrackMapper` (pure); ensure `getTracks` never throws; subscribe subtitle listener after player creation is allowed (on('subtitleUpdate') can be registered any time after create; guard errors).
- [ ] **Step 2: Build to verify compile; existing local tests PASS.**
- [ ] **Step 3: P0/P1 real-device probe** (HOP-AL10 API 26 and PCE-W30 API 24):
  - Generate samples with `D:\01.Tools\ffmpeg\ffmpeg.exe` into a local scratch folder:
    - `tracks_probe.mkv`: 360p testsrc 60 s + 2 AAC sine audio tracks + SRT subtitle + ASS subtitle (`-map 0:v -map 1:a -map 2:a -map 3 -map 4 -c:v libx264 -c:a aac -c:s copy`).
    - `tracks_probe.mp4`: same video/audio + `mov_text` subtitle.
  - Copy samples to a device local folder that the app can add as a source; add temporary `console.info` logs in `getTracks`/`selectTrack`/subtitle listener, build and install, play the samples, capture `hdc hilog` output.
  - Record in `docs/spike/2026-12-16-track-probe.md`: subtitle tracks listed (index/language/name/mime); whether `selectTrack(subtitleIndex)` succeeds; whether `subtitleUpdate` fires with `startTime/duration/text`; whether system-rendered subtitle appears on screen; whether `selectTrack(audioIndex)` works in `prepared`, `playing`, `paused` and preserves position. Conclude path 1 / 2 / 3 from SPEC B3 and audio restore feasibility. Remove temporary logs after recording.
- [ ] **Step 4: Build again after removing temporary logs; existing tests PASS.**

---

### Task 9: Subtitle decoder, layout helper and overlay component

**Files:**
- Create: `entry/src/main/ets/service/subtitle/SubtitleCodec.ets`
- Create: `entry/src/main/ets/utils/SubtitleLayout.ets`
- Create: `entry/src/test/SubtitleLayout.test.ets`
- Create: `entry/src/ohosTest/ets/test/SubtitleCodec.test.ets`
- Modify: `entry/src/test/List.test.ets`
- Modify: `entry/src/ohosTest/ets/test/List.test.ets`
- Create: `entry/src/main/ets/components/SubtitleOverlay.ets`

**Interfaces:**
- `SubtitleCodec.decodeSubtitle(bytes: ArrayBuffer): string` — uses `detectSubtitleEncoding(new Uint8Array(bytes))` from Task 1 and `util.TextDecoder.create(encoding, { fatal: false })`; strip leading BOM (`\uFEFF`) after decoding; throws `Error('无法识别字幕编码')` only if decoder creation throws.
- `utils/SubtitleLayout.ets`:
  - `subtitleFontVp(scale: SubtitleFontScale): number` → 16 / 20 / 26 / 32.
  - `subtitleBottomVp(gap: SubtitleBottomGap, controlsVisible: boolean, locked: boolean): number` → base 40/88/136; `controlsVisible && !locked ? Math.max(base, 180) : base`.
- `SubtitleOverlay` component props:
  - `@Prop text: string = ''`, `@Prop fontVp: number = 20`, `@Prop colorValue: SubtitleColor = 'white'`, `@Prop outline: boolean = true`, `@Prop background: SubtitleBackground = 'translucent'`, `@Prop bottomVp: number = 40`.
  - Renders nothing when `text === ''`; `Column` with `Text(text)`, center aligned, max width `'90%'`, `fontSize(this.fontVp)`, color `#FFFFFFFF` or `#FFFFE066`, `textShadow` when outline (`{ radius: 2, color: '#E6000000', offsetX: 0, offsetY: 1 }`), background colors `none` transparent / `translucent #80000000` / `black #CC000000` with `padding({left:4,right:4,top:2,bottom:2})` and `borderRadius(4)`, positioned with `.position({ bottom: this.bottomVp, left: '5%' })` inside a parent full-screen Stack, `hitTestBehavior(HitTestMode.None)`.

- [ ] **Step 1: Write local `SubtitleLayout.test.ets`** asserting font sizes 16/20/26/32 and bottom 40/88/136, and controlsVisible && !locked returns max(base,180) while locked returns base.
- [ ] **Step 2: Write ohosTest `SubtitleCodec.test.ets`** decoding UTF-8 with BOM, UTF-8 Chinese, UTF-16LE/BE BOM Chinese, GBK bytes `[0x76,0xF8,0xB7,0xA8]` → `'方案'`? Use known GBK bytes for `你好` = `[0xC4,0xE3,0xBA,0xC3]` → decode `'你好'`.
- [ ] **Step 3: Implement files; run local tests + build; expected PASS. Device test when device suite is run.**

---

### Task 10: SubtitleSheet and AudioTrackSheet components

**Files:**
- Create: `entry/src/main/ets/components/SubtitleSheet.ets`
- Create: `entry/src/main/ets/components/AudioTrackSheet.ets`

**Interfaces:**
- `SubtitleSheet` props/callbacks (all `@Prop` primitives; parent conditionally renders):
  - `embeddedTracks: TrackOption[] = []`, `externalCandidates: string[] = []`, `activeKind: string = 'off'` (`'off'|'auto'|'embedded'|'external'|'localFile'`), `activePath: string = ''`, `activeTrackIndex: number = -1`, `activeLocalLabel: string = ''`, `offsetMs: number = 0`, `embeddedSystemRendered: boolean = false`, `embeddedSupported: boolean = true`.
  - callbacks: `onPickOff`, `onPickEmbedded(index: number)`, `onPickExternal(path: string)`, `onPickLocalFile()`, `onOffsetDelta(delta: number)`, `onOffsetReset()`, `onOpenStyleSettings()`, `onClose()`.
  - Layout per SPEC A5: title row; 「字幕轨道」 section with `关闭` row, embedded rows (when supported; show grey hint when `embeddedSupported === false`), external candidate rows, 「未发现同名字幕…」 hint when both empty and supported, 「选择其他字幕文件…」 button; 「字幕设置」 section with offset buttons `−0.5s` / `+0.0s` / `+0.5s` / `归零`, note about system-rendered embedded subtitles when `embeddedSystemRendered` and activeKind is embedded, 「字幕样式…」 button. Use `AppTheme.colors(true)` dark sheet styling similar to `ChapterSheet` (width `'90%'`, dark `#CC111111`, padding 20, borderRadius 12, scrollable column max height `'80%'`).
- `AudioTrackSheet` props/callbacks: `tracks: TrackOption[] = []`, `activeIndex: number = -1`, `onPick(index: number)`, `onClose()`. Shows each audio track label `显示名 · 编码 · N 声道` with active highlight; empty state not reached because entry hidden for single track.

- [ ] **Step 1: Implement both components with exact props/callbacks above.**
- [ ] **Step 2: Build and run local tests; expected PASS (compile check).**

---

### Task 11: PlayerPage external subtitle integration

**Files:**
- Modify: `entry/src/main/ets/pages/PlayerPage.ets`
- Modify: `entry/src/main/ets/common/AppContext.ets` (already has subtitlePrefs)

**Interfaces:**
- Consumes: `SubtitleParser`, `SubtitleMatch`, `SubtitleCodec`, `SubtitleLayout`, `SubtitleOverlay`, `SubtitleSheet`, `SubtitleDecision`, `SubtitlePrefsStore`, `AppSettings` new getters, `MediaSource.listSubtitleFiles/readRange`, `AppContext.subtitlePrefs`.
- Produces (private to PlayerPage): states `@State subtitleText`, `@State subtitleFontScale`, `@State subtitleColor`, `@State subtitleOutline`, `@State subtitleBackground`, `@State subtitleBottomGap`, `@State subtitleSheetVisible`, `@State subtitleActiveKind`, `@State subtitleActivePath`, `@State subtitleActiveTrackIndex`, `@State subtitleActiveLocalLabel`, `@State subtitleOffsetMs`, `@State externalCandidates`, `@State embeddedSubtitleTracks`, `@State subtitleEmbeddedSystemRendered`; private fields `subtitleCues`, `subtitleExternalPath`, `subtitleTimer`, `subtitleCurrentText`, `subtitleCandidates`, `subtitleLoadEpoch`.
  - `private async loadSiblingSubtitles(): Promise<void>` — list dir of video path (`dir` = parent path or `''`), candidates via `subtitleCandidates(videoName, files)`, resolve to full relative paths `${dir}/${name}` (or `name` when `dir === ''`); store `externalCandidates`.
  - `private async applySubtitleStart(): Promise<void>` — reads pref via `AppContext.subtitlePrefs.get(params.sourceId, params.path, fileSize)`, `localFileExists` via `fs.accessSync` on `${AppContext.ctx.filesDir}/subtitles/${fileId}`, calls `decideSubtitleStart({pref, candidates, autoLoad: settings.getAutoLoadSubtitle(), embeddedAvailable: probeResult !== 'unsupported' && savedTrackExists, localFileExists})`; clears pref via `remove + save` when `decision.clearPref`; toast once when `decision.toast`. When `decision.action === 'embedded'`, return without touching external state and let Task 12 own embedded selection (if Task 12 later finds the track unavailable it clears the pref and calls `applySubtitleStart()` again). Otherwise load chosen source (`localFile` resolves copy path from `pref.subtitle.fileId`):
    - external/autoExternal: `readSubtitleFile(path)` using `source.stat` size check `> Limits.SUBTITLE_MAX_BYTES` → error; `source.readRange(path, 0, size)` → `decodeSubtitle` → `parseSubtitle(text, ext)`; empty cues → error.
    - on load/parse failure: if decision.action was `'autoExternal'`: toast `字幕加载失败：${name}`, keep no subtitle, leave pref untouched; if `'external'`: remove pref + save, retry `decideSubtitleStart` with pref undefined once (fallback auto), toast per decision or `字幕加载失败`; if `'localFile'`: copy path read via `fs` and decode/parse, missing handled as existing decision.
    - success: set active kind/path, cues, offset = pref?.offsetMs ?? 0; persist pref only when action was `external` / `localFile` (embedded handled Task 12); `autoExternal` does not write pref. Start `subtitleTimer` (`setInterval(..., 100)` updating from `engine.position() - offsetMs` into `subtitleText`, skip while `isDragging`, stop when disposed/no cues) and call immediate refresh.
  - `private stopSubtitleTimer(): void` — clear interval and reset `subtitleCurrentText`/`subtitleText` appropriately on close/switch.
  - `private refreshSubtitleStyle(): void` — read all style getters from `AppContext.settings` into states; called in `aboutToAppear`, `onSettingsRevision` (`@StorageProp('settingsRevision') @Watch('onSettingsRevision') settingsRevision: number = 0`), and `NavDestination.onShown`.
  - `private openSubtitleSheet(): void` / `closeSubtitleSheet(): void` — open sets `subtitleSheetVisible = true`, calls `controlsMenuOpen = true` and clears controls timer; close restores `controlsMenuOpen = false`, `scheduleControlsHide()` when `showControls && !locked`.
  - Handlers for sheet callbacks per A5/A6: pick off writes `{kind:'off'}` pref; pick external loads and only on success writes `{kind:'external', path}`; pick embedded delegated to Task 12; offset buttons adjust `subtitleOffsetMs = clampOffset(offsetMs + delta)` and save pref; style settings button closes sheet, `clearControlsTimer`, calls `openGlobalSettings()`; on return `onShown` refreshes style and reschedules hide.
- `aboutToAppear` loads sibling subtitles after `stat()`/before/parallel with playback; call `applySubtitleStart` once `fileSize`/`source` ready and after track restore completes (or on prepared). Wire `SubtitleOverlay` in the Stack above `PlayerControls` (below sheets), with `bottomVp = subtitleBottomVp(gap, showControls, locked)`, hidden when `isDragging || subtitleText === ''`.
- Cleanup in `aboutToDisappear` and before retry/switch: `stopSubtitleTimer()`, increment `subtitleLoadEpoch` to drop in-flight loads, close sheets.

- [ ] **Step 1: Add the states/fields and style refresh mechanism; build to verify compile.**
- [ ] **Step 2: Implement sibling listing, decision/apply pipeline, timers and overlay rendering; build; local tests PASS.**
- [ ] **Step 3: Wire SubtitleSheet and handlers; build; local tests PASS.**
- [ ] **Step 4: Manual code check against SPEC A1–A6/A4 settings refresh; no leftover timers on disappear.**

---

### Task 12: Track restore, audio switching and embedded subtitles

**Files:**
- Modify: `entry/src/main/ets/pages/PlayerPage.ets`
- Modify: `entry/src/main/ets/components/SubtitleSheet.ets` (if embeddedSupported prop wiring needed)

**Interfaces:**
- Consumes: `PlayerEngine.getTracks/selectTrack/deselectTrack/onSubtitleUpdate/offSubtitleUpdate`, `TrackMapper.mapTracks/restorableAudioTrack`, `AudioTrackSheet`, `SubtitleSheet`, `SubtitleDecision`, `SubtitlePrefsStore`.
- Produces private:
  - `@State audioTracks: TrackOption[]`, `@State audioActiveIndex: number`, `@State audioSheetVisible`, `@State embeddedSubtitleSupported: boolean = true`, `@State currentTracksLoaded: boolean = false`.
  - `private async restoreTracksForStart(): Promise<void>` — starts after `prepared`, wraps `getTracks` + audio restore in `Promise.race` with 1200 ms timeout (`new Promise<void>(resolve => setTimeout(resolve, 1200))`), never throws: calls `getTracks()` to fill `audioTracks`/`embeddedSubtitleTracks`; reads pref via `AppContext.subtitlePrefs.get`; if audio pref matches, `eligible = restorableAudioTrack(pref.audio, tracks)` then `await engine.selectTrack(eligible)` and update `audioActiveIndex` on success; embedded subtitle: if probe path 1/2 and saved pref `embedded` matches an embedded track, `await engine.selectTrack(track.index)` and set active embedded state; on failure leave default. If probe recorded `selectTrack` unsupported in `prepared`, schedule best-effort restore on first `playing` state instead (single attempt via flag).
  - Insert `await this.restoreTracksForStart();` at top of `startAfterPrepared(pending)` before the resume-seek block (SPEC B4), keeping existing `autoPlayScheduled` guard.
  - `private openAudioSheet()/closeAudioSheet()` and `onPickAudio(index)`: calls `engine.selectTrack(index)`; on true update `audioActiveIndex`, save `{kind existing, audio:{trackIndex, language, name}}` preserving subtitle choice/offset (creating default `{kind:'auto'}` if no pref), toast `已切换音轨：${label}`; on false toast `切换音轨失败，该轨道可能不受支持` keeping selection.
  - Embedded subtitle selection in `onPickEmbedded(index)` / off: if `!embeddedSubtitleSupported` ignore; call `engine.selectTrack(index)`; on success stop external timer/clear cues, set active kind embedded, set track selection pref; if probe path 1 register `engine.onSubtitleUpdate` listener mapping `{startTime,duration,text}` into an `embeddedCue = { text, untilMs }` shown by overlay while `engine.position() < untilMs` (also handle empty `text` clearing), driven by same 100 ms timer; if probe path 2 set `embeddedSubtitleSystemRendered = true`, show instruction text, hide offset/style controls for embedded; if select fails revert and toast. Off for embedded: clear overlay/listener/if path 2 call `deselectTrack` and if false toast `重新打开视频以关闭内封字幕`; persist `{kind:'off'}` (or `'auto'`? use `'off'`).
  - `TrackProbeResult` constant in PlayerPage or `service/play/TrackSupport.ets` (`'selfRender' | 'systemRender' | 'unsupported'`) chosen from Task 8 probe results; when `'unsupported'`: `embeddedSubtitleSupported = false` passed to SubtitleSheet and no embedded selection offered.
- Cleanup `engine.offSubtitleUpdate()` in release/disappear already handled by engine release; clear local embedded listener state on switch.

- [ ] **Step 1: Add `TrackSupport.ets` constant based on Task 8 probe conclusion and state wiring.**
- [ ] **Step 2: Implement `restoreTracksForStart` + insert into `startAfterPrepared` with 1200 ms budget; build.**
- [ ] **Step 3: Implement AudioTrackSheet wiring, switching, toasts and preference persistence; build.**
- [ ] **Step 4: Implement embedded subtitle selection per probe path (1/2/3) and system-render hint; build.**
- [ ] **Step 5: Run local tests and build; review B3/B4/SPEC A6 against code.**

---

### Task 13: GlobalSettingsPage subtitle, guide reset and style revision emission

**Files:**
- Modify: `entry/src/main/ets/pages/GlobalSettingsPage.ets`

**Interfaces:**
- Consumes: `AppSettings` new getters/setters from Task 4.
- Produces: after every setting save call `AppStorage.setOrCreate('settingsRevision', Date.now())` (centralize in existing `savePlayback()` plus theme/cache not required, but subtitle setters must call it).
- New states for subtitle style fields and guide reset; 「字幕」 section with rows:
  - `自动加载同名字幕` Toggle
  - `字幕字号` Select `小/中/大/特大`
  - `字幕颜色` Select `白色/黄色`
  - `字幕描边` Toggle
  - `字幕背景` Select `无/半透明/黑色`
  - `字幕底部边距` Select `标准/较高/高`
  - hint text `内封字幕显示效果以系统为准`
- 「引导」 section: label row `手势引导` + `重看` button that sets `AppContext.settings.setGestureGuideSeen(false); save();` and toast `下次进入播放页将显示手势引导`; also emit `settingsRevision`.

- [ ] **Step 1: Implement state loading in `aboutToAppear`, save handlers, UI rows and revision emission; build.**
- [ ] **Step 2: Confirm existing settings behavior unchanged; build + local tests PASS.**

---

### Task 14: PlayerControls chip row and PlayerPage more-menu regrouping

**Files:**
- Modify: `entry/src/main/ets/components/PlayerControls.ets`
- Modify: `entry/src/main/ets/pages/PlayerPage.ets`

**Interfaces:**
- `PlayerControls` adds `@Prop subtitleLabel: string = '关'`, `@Prop audioLabel: string = ''`, `@Prop hasAudioTracks: boolean = false`; callbacks `onSubtitle: () => void`, `onAudioTrack: () => void`.
- Replace bottom secondary row (`倍速/比例/方向` + Blank + `N 秒` text) with a horizontal `Scroll` (`.scrollable(ScrollDirection.Horizontal)`, `.scrollBar(BarState.Off)`, height ~44) containing chips in order:
  1. `Button(\`字幕 ${this.subtitleLabel}\`)` → `this.onSubtitle()`
  2. `if (this.hasAudioTracks) Button(\`音轨 ${this.audioLabel}\`)` → `this.onAudioTrack()`
  3. existing `倍速 ...` menu button (keep `bindMenu` + `menuOptions`)
  4. existing `比例 ...` menu button
  5. existing `方向 ...` menu button
  All chips `fontSize(12)`, `backgroundColor('#33FFFFFF')`, `fontColor(Color.White)`, spacing via `Row({ space: 10 })`. Remove trailing `N 秒` label.
- `PlayerPage` passes:
  - `subtitleLabel` computed from active kind/path/track (`关` / `外挂` or source filename / embedded language or `内封`), `audioLabel` from active audio track `name || language || \`音轨 ${index+1}\``, `hasAudioTracks: audioTracks.length > 1`, `onSubtitle: () => this.openSubtitleSheet()`, `onAudioTrack: () => this.openAudioSheet()`.
- Regroup `showMore` panel buttons into sections with `Text` headers (`播放`, `画面与工具`, `其他`) using existing button styling and same callbacks:
  - 播放: 从头播放; 下一集 (if HasNext); 播放队列 (if queue non-empty); 章节; 跳转到时间; 逐帧模式/退出逐帧; 手势引导 (Task 15 callback).
  - 画面与工具: 截图; 生成 GIF（3 秒）; 用当前画面作封面; 回到封面帧; 视频信息.
  - 其他: 收藏/取消收藏; 全局设置; 关闭.
- Ensure opening sheets via chips uses existing `controlsMenuOpen = true` / `clearControlsTimer` and closing reschedules auto-hide.

- [ ] **Step 1: Update PlayerControls props/layout; build.**
- [ ] **Step 2: Wire PlayerPage labels/callbacks and regroup more menu (leave 手势引导 button wired to Task 15 placeholder callback that does nothing or is added in Task 15 — use `onGestureGuide` state added in Task 15; in this task add button with callback `() => { this.showMore = false; }` then Task 15 connects it).**
- [ ] **Step 3: Build + local tests PASS.**

---

### Task 15: GestureGuide overlay, first-run trigger and more-menu/settings integration

**Files:**
- Create: `entry/src/main/ets/components/GestureGuide.ets`
- Modify: `entry/src/main/ets/pages/PlayerPage.ets`

**Interfaces:**
- `GestureGuide` component: `onDismiss: () => void`; renders full-screen scrim `#99000000` blocking touches, centered dark card (`width 92%` max `380vp`, `#E6111111`, borderRadius 14, padding 18), title `播放手势`, seven rows as SPEC C1, footer hint `可随时在 更多 → 手势引导 或 设置中重看`, button `知道了` calling `onDismiss`; include `hitTestBehavior` default blocking underneath.
- `PlayerPage`:
  - `@State showGestureGuide: boolean = false`, `private guideTriggeredThisPage: boolean = false`.
  - In `onState('playing')` or first successful `prepared` after `startAfterPrepared` completes (choose: when `playing` first becomes true and `!guideTriggeredThisPage`): set `guideTriggeredThisPage = true`; if `!AppContext.settings.getGestureGuideSeen()` set `showGestureGuide = true`, `clearControlsTimer()`, `showControls = true`.
  - `private dismissGestureGuide(): void` — hides overlay, sets `gestureGuideSeen = true` + save, and if `showControls && !locked` reschedules auto-hide.
  - When guide visible: `handleSurfaceTouch` returns immediately; OSD hidden; auto-hide suspended (reuse `controlsMenuOpen` or check `showGestureGuide` in `scheduleControlsHide`/`touchControls`); add `NavDestination().onBackPress(() => { if (this.showGestureGuide) { this.dismissGestureGuide(); return true; } if (this.subtitleSheetVisible || this.audioSheetVisible) { this.closeSubtitleSheet(); this.closeAudioSheet(); return true; } return false; })` so back dismisses guide/sheets before popping the page.
  - More menu 手势引导 button: `this.showMore = false; this.showGestureGuide = true; this.clearControlsTimer();`.
  - Wire `if (this.showGestureGuide) { GestureGuide({ onDismiss: () => this.dismissGestureGuide() }) }` topmost in Stack.

- [ ] **Step 1: Implement `GestureGuide.ets`; build.**
- [ ] **Step 2: Add trigger, suspension guards, manual open via more menu and dismiss persistence; build + local tests PASS.**
- [ ] **Step 3: Code review against SPEC C1 (first-run only after successful playback, restart of auto-hide after dismiss, back handling).**

---

### Task 16: Full verification and acceptance record

**Files:**
- Modify: `docs/验收记录.md`
- Modify: `docs/spike/2026-12-16-track-probe.md` (if probe results not already final)

- [ ] **Step 1: Run all local unit tests** using local test command; expected all suites including new `SubtitleParser`, `SubtitleMatch`, `TrackMapper`, `SubtitleDecision`, `SubtitleLayout`, `AppSettings` pass.
- [ ] **Step 2: Build debug HAP and ohosTest HAP**, install on HOP-AL10 (API 26) and run device integration suite (`hdc shell aa test -b com.nxplayer.app -m entry_test -s unittest OpenHarmonyTestRunner -s timeout 300000`); expected `SubtitleCodec`, `SubtitlePrefsStore`, `LocalSubtitleList` pass and existing suites remain green. Re-run key checks on PCE-W30 (API 24) if connected.
- [ ] **Step 3: Real-device walkthrough of SPEC §10.2 items 1–13**: local UTF-8/GBK/UTF-16 SRT, ASS, multi-candidate auto pick, offset persistence, style live refresh after settings return, SMB subtitle, multi-audio switching, embedded subtitle per probe path, first-run guide/dismiss/reopen/reset, chip row scrolling, more-menu regressions. Record pass/fail and any deviation in `docs/验收记录.md`.
- [ ] **Step 4: Confirm no leftover temporary probe logs, no unregistered test suites, and working tree contains only intended files. Report results; do not commit unless user asks.**
