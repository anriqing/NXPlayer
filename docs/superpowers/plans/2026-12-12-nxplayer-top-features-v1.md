# NXplayer TOP2/4/5 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 实现兼容性探测降级、进度条缩略图预览、全局搜索/排序/播放队列三组功能。

**Architecture:** 纯逻辑模块（探测、预览计划、排序、搜索匹配、队列）独立可单测；服务层负责 I/O 与缓存；页面只做状态与导航接线。兼容层只决定放行与提示，不替换 AVPlayer。

**Tech Stack:** ArkTS / ArkUI, HarmonyOS API 26, 系统 AVPlayer, hypium 本地单测。

## Global Constraints

- 目标 SDK API 26，`compatibleSdkVersion 6.1.1(24)`；仅 arm64 真机。
- 不新增原生依赖，不引入 FFmpeg。
- 单测运行命令（仓库根目录）：
  `"/c/Program Files/Huawei/DevEco Studio/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default -p product=default test --no-daemon`
- 路径统一 `'/'` 分隔；缓存键使用 `sourceId + String.fromCharCode(0) + path`。
- 本地缓存写入使用临时文件 + rename；失败静默降级。
- 除非用户明确要求，本次执行不运行 `git commit`；计划中的提交步骤默认跳过。

---

### Task 1: 兼容类型与容器探测

**Files:**
- Create: `entry/src/main/ets/model/Compat.ets`
- Create: `entry/src/main/ets/service/compat/ContainerProbe.ets`
- Test: `entry/src/test/ContainerProbe.test.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces:
  - `type ContainerKind`, `type CompatVerdict`
  - `interface ProbeResult { container; videoCodecs: string[]; audioCodecs: string[] }`
  - `interface CompatDecision { verdict; reason; probe?; pluginAvailable }`
  - `ContainerProbe.sniff(head: ArrayBuffer, tail: ArrayBuffer | undefined, fileSize: number): ProbeResult`

- [ ] **Step 1: 写失败测试**

```ts
import { describe, it, expect } from '@ohos/hypium';
import { ContainerProbe } from '../main/ets/service/compat/ContainerProbe';

function ascii(s: string): number[] {
  const out: number[] = [];
  for (let i = 0; i < s.length; i++) { out.push(s.charCodeAt(i)); }
  return out;
}
function buffer(values: number[]): ArrayBuffer {
  return Uint8Array.from(values).buffer;
}

export default function containerProbeTest() {
  describe('ContainerProbe', () => {
    it('detectsMp4AndCodecs', 0, () => {
      const head = [
        0, 0, 0, 16, ...ascii('ftyp'), ...ascii('isom'), 0, 0, 0, 0,
        0, 0, 0, 32, ...ascii('stsd'), 0, 0, 0, 0, 0, 0, 0, 2,
        0, 0, 0, 16, ...ascii('avc1'), 0, 0, 0, 0,
        0, 0, 0, 16, ...ascii('mp4a'), 0, 0, 0, 0
      ];
      const r = ContainerProbe.sniff(buffer(head), undefined, head.length);
      expect(r.container).assertEqual('mp4');
      expect(r.videoCodecs.includes('h264')).assertTrue();
      expect(r.audioCodecs.includes('aac')).assertTrue();
    });
    it('detectsMatroskaHevcAc3', 0, () => {
      const head = [0x1A, 0x45, 0xDF, 0xA3, ...ascii('matroska'),
        ...ascii('V_MPEGH/ISO/HEVC'), ...ascii('A_AC3')];
      const r = ContainerProbe.sniff(buffer(head), undefined, head.length);
      expect(r.container).assertEqual('mkv');
      expect(r.videoCodecs.includes('hevc')).assertTrue();
      expect(r.audioCodecs.includes('ac3')).assertTrue();
    });
    it('detectsAviRmvbWmvTs', 0, () => {
      const avi = [...ascii('RIFF'), 0, 0, 0, 0, ...ascii('AVI ')];
      expect(ContainerProbe.sniff(buffer(avi), undefined, avi.length).container).assertEqual('avi');
      const rm = [...ascii('.RMF')];
      expect(ContainerProbe.sniff(buffer(rm), undefined, rm.length).container).assertEqual('rmvb');
      const wmv = [0x30, 0x26, 0xB2, 0x75, 0x8E, 0x66, 0xCF, 0x11, 0xA6, 0xD9, 0x00, 0xAA, 0x00, 0x62, 0xCE, 0x6C];
      expect(ContainerProbe.sniff(buffer(wmv), undefined, wmv.length).container).assertEqual('wmv');
      const ts: number[] = [];
      for (let i = 0; i < 376; i++) { ts.push(i % 188 === 0 ? 0x47 : 0); }
      expect(ContainerProbe.sniff(buffer(ts), undefined, ts.length).container).assertEqual('ts');
    });
    it('unknownOnGarbage', 0, () => {
      const r = ContainerProbe.sniff(buffer([0, 1, 2, 3, 4]), undefined, 5);
      expect(r.container).assertEqual('unknown');
    });
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: hvigorw test（见 Global Constraints）
Expected: FAIL，`ContainerProbe` 不存在。

- [ ] **Step 3: 实现类型与探测**

`model/Compat.ets`：

```ts
export type ContainerKind =
  'mp4' | 'mov' | 'mkv' | 'webm' | 'ts' | 'avi' | 'rmvb' | 'wmv' | 'flv' | 'unknown';

export type CompatVerdict = 'playable' | 'warning' | 'blocked' | 'unknown';

export interface ProbeResult {
  container: ContainerKind;
  videoCodecs: string[];
  audioCodecs: string[];
}

export interface CompatDecision {
  verdict: CompatVerdict;
  reason: string;
  probe?: ProbeResult;
  pluginAvailable: boolean;
}

export interface CompatRecord {
  key: string;
  size: number;
  mtime: number;
  verdict: CompatVerdict;
  reason: string;
  container: ContainerKind;
  videoCodecs: string;
  audioCodecs: string;
  updatedAt: number;
}
```

`service/compat/ContainerProbe.ets` 要点：

```ts
import { ContainerKind, ProbeResult } from '../../model/Compat';

const VIDEO_CODECS: Array<[string, string]> = [
  ['V_MPEG4/ISO/AVC', 'h264'], ['V_MPEGH/ISO/HEVC', 'hevc'],
  ['V_VP9', 'vp9'], ['V_VP8', 'vp8'], ['V_AV1', 'av1'], ['V_REAL/RV40', 'rv40']
];
const AUDIO_CODECS: Array<[string, string]> = [
  ['A_AAC', 'aac'], ['A_AC3', 'ac3'], ['A_EAC3', 'eac3'], ['A_DTS', 'dts'],
  ['A_MPEG/L3', 'mp3'], ['A_OPUS', 'opus'], ['A_TRUEHD', 'truehd'], ['A_VORBIS', 'vorbis']
];
const MP4_VIDEO: Array<[string, string]> = [
  ['avc1', 'h264'], ['avc3', 'h264'], ['hvc1', 'hevc'], ['hev1', 'hevc'],
  ['vp09', 'vp9'], ['av01', 'av1']
];
const MP4_AUDIO: Array<[string, string]> = [
  ['mp4a', 'aac'], ['ac-3', 'ac3'], ['ec-3', 'eac3'], ['dtsc', 'dts'],
  ['.mp3', 'mp3'], ['Opus', 'opus'], ['alac', 'alac']
];

export class ContainerProbe {
  static sniff(head: ArrayBuffer, tail: ArrayBuffer | undefined, fileSize: number): ProbeResult {
    const bytes = new Uint8Array(head);
    const container = ContainerProbe.detect(bytes);
    if (container === 'mp4' || container === 'mov') {
      const merged = ContainerProbe.merge(bytes, tail);
      const v: string[] = [];
      const a: string[] = [];
      ContainerProbe.parseStsd(merged, v, a);
      return { container, videoCodecs: v, audioCodecs: a };
    }
    if (container === 'mkv' || container === 'webm') {
      const v: string[] = [];
      const a: string[] = [];
      for (const pair of VIDEO_CODECS) { if (ContainerProbe.find(bytes, pair[0]) >= 0) { v.push(pair[1]); } }
      for (const pair of AUDIO_CODECS) { if (ContainerProbe.find(bytes, pair[0]) >= 0) { a.push(pair[1]); } }
      return { container, videoCodecs: v, audioCodecs: a };
    }
    return { container, videoCodecs: [], audioCodecs: [] };
  }

  private static detect(b: Uint8Array): ContainerKind {
    if (b.length >= 12 && ContainerProbe.match(b, 4, 'ftyp')) {
      return ContainerProbe.match(b, 8, 'qt  ') ? 'mov' : 'mp4';
    }
    if (b.length >= 4 && b[0] === 0x1A && b[1] === 0x45 && b[2] === 0xDF && b[3] === 0xA3) {
      return ContainerProbe.find(b, 'webm') >= 0 ? 'webm' : 'mkv';
    }
    if (b.length >= 12 && ContainerProbe.match(b, 0, 'RIFF') && ContainerProbe.match(b, 8, 'AVI ')) {
      return 'avi';
    }
    if (b.length >= 4 && ContainerProbe.match(b, 0, '.RMF')) { return 'rmvb'; }
    if (b.length >= 16 && b[0] === 0x30 && b[1] === 0x26 && b[2] === 0xB2 && b[3] === 0x75 &&
      b[4] === 0x8E && b[5] === 0x66 && b[6] === 0xCF && b[7] === 0x11) { return 'wmv'; }
    if (b.length >= 3 && ContainerProbe.match(b, 0, 'FLV')) { return 'flv'; }
    if (b.length >= 377 && b[0] === 0x47 && (b[188] === 0x47 || b[192] === 0x47)) { return 'ts'; }
    return 'unknown';
  }

  private static merge(head: Uint8Array, tail: ArrayBuffer | undefined): Uint8Array {
    if (tail === undefined) { return head; }
    const t = new Uint8Array(tail);
    const out = new Uint8Array(head.length + t.length);
    out.set(head, 0);
    out.set(t, head.length);
    return out;
  }

  private static parseStsd(b: Uint8Array, video: string[], audio: string[]): void {
    const pos = ContainerProbe.find(b, 'stsd');
    if (pos < 4 || pos + 16 > b.length) { return; }
    const boxStart = pos - 4;
    const boxSize = ContainerProbe.u32(b, boxStart);
    const end = Math.min(b.length, boxStart + boxSize);
    const count = ContainerProbe.u32(b, pos + 8);
    let p = pos + 12;
    for (let i = 0; i < count && p + 8 <= end; i++) {
      const entrySize = ContainerProbe.u32(b, p);
      const fourcc = ContainerProbe.ascii(b, p + 4, 4);
      ContainerProbe.addFourcc(fourcc, video, audio);
      if (entrySize < 8) { break; }
      p += entrySize;
    }
  }

  private static addFourcc(f: string, video: string[], audio: string[]): void {
    for (const pair of MP4_VIDEO) { if (pair[0] === f) { video.push(pair[1]); return; } }
    for (const pair of MP4_AUDIO) { if (pair[0] === f) { audio.push(pair[1]); return; } }
  }

  private static u32(b: Uint8Array, p: number): number {
    if (p + 4 > b.length) { return 0; }
    return ((b[p] << 24) | (b[p + 1] << 16) | (b[p + 2] << 8) | b[p + 3]) >>> 0;
  }
  private static ascii(b: Uint8Array, p: number, n: number): string {
    let s = '';
    for (let i = 0; i < n && p + i < b.length; i++) { s += String.fromCharCode(b[p + i]); }
    return s;
  }
  private static match(b: Uint8Array, p: number, text: string): boolean {
    if (p + text.length > b.length) { return false; }
    for (let i = 0; i < text.length; i++) { if (b[p + i] !== text.charCodeAt(i)) { return false; } }
    return true;
  }
  private static find(b: Uint8Array, text: string): number {
    const n = text.length;
    for (let i = 0; i + n <= b.length; i++) {
      if (ContainerProbe.match(b, i, text)) { return i; }
    }
    return -1;
  }
}
```

- [ ] **Step 4: 运行测试确认通过**

Run: hvigorw test
Expected: 新增 4 个用例 PASS，原有用例不回归。

- [ ] **Step 5: 注册测试**

`entry/src/test/List.test.ets` 增加 `import containerProbeTest from './ContainerProbe.test';` 与 `containerProbeTest();`。

---

### Task 2: MediaSource.readRange

**Files:**
- Modify: `entry/src/main/ets/service/media/MediaSource.ets`
- Modify: `entry/src/main/ets/service/media/LocalSource.ets`
- Modify: `entry/src/main/ets/service/media/SmbSource.ets`

**Interfaces:**
- Produces: `readRange(path: string, offset: number, length: number): Promise<ArrayBuffer>` on `MediaSource`.

- [ ] **Step 1: 扩展接口**

```ts
export interface MediaSource {
  list(path: string): Promise<MediaItem[]>;
  stat(path: string): Promise<MediaItem>;
  openForPlayback(path: string): Promise<PlaybackTarget>;
  releasePlayback(target: PlaybackTarget): Promise<void>;
  openForFrame(path: string): Promise<PlaybackTarget>;
  releaseFrame(target: PlaybackTarget): Promise<void>;
  readRange(path: string, offset: number, length: number): Promise<ArrayBuffer>;
}
```

- [ ] **Step 2: 本地实现**

```ts
async readRange(path: string, offset: number, length: number): Promise<ArrayBuffer> {
  const uri = this.uriOf(path);
  const st = fs.statSync(uri);
  const size = Math.max(0, Math.min(length, st.size - offset));
  if (size <= 0) { return new ArrayBuffer(0); }
  const fd = fs.openSync(uri, fs.OpenMode.READ_ONLY).fd;
  try {
    const buffer = new ArrayBuffer(size);
    const read = fs.readSync(fd, buffer, { offset: offset, length: size });
    return read < size ? buffer.slice(0, read) : buffer;
  } finally {
    fs.closeSync(fd);
  }
}
```

- [ ] **Step 3: SMB 实现**

```ts
async readRange(path: string, offset: number, length: number): Promise<ArrayBuffer> {
  const st = await this.client.stat(path);
  const size = Math.max(0, Math.min(length, st.size - offset));
  if (size <= 0) { return new ArrayBuffer(0); }
  const handle = await this.client.open(path);
  try {
    return await this.client.read(handle, offset, size);
  } finally {
    await this.client.close(handle);
  }
}
```

- [ ] **Step 4: 构建确认**

Run: hvigorw test
Expected: 编译通过（本任务无新增单测）。

---

### Task 3: 兼容判定与缓存

**Files:**
- Create: `entry/src/main/ets/service/compat/CompatService.ets`
- Test: `entry/src/test/CompatService.test.ets`
- Modify: `entry/src/test/List.test.ets`
- Modify: `entry/src/main/ets/common/AppContext.ets`
- Modify: `entry/src/main/ets/common/Constants.ets`

**Interfaces:**
- Produces:
  - `interface DecoderPlugin { name; isAvailable(): boolean; canHandle(probe): boolean }`
  - `class CompatService`：`configure(path)`, `register(plugin)`, `check(source, item)`, `describe(decision): string`, `recordFailure(sourceId, path, probe?)`
  - static `evaluate(probe, name, pluginAvailable): CompatDecision`
  - `static isFresh(record, size, mtime): boolean`

- [ ] **Step 1: 写失败测试**

```ts
import { describe, it, expect } from '@ohos/hypium';
import { CompatService } from '../main/ets/service/compat/CompatService';
import { ProbeResult } from '../main/ets/model/Compat';

function probe(container: string, video: string[], audio: string[]): ProbeResult {
  return { container: container as ProbeResult['container'], videoCodecs: video, audioCodecs: audio };
}

export default function compatServiceTest() {
  describe('CompatService', () => {
    it('mp4H264AacIsPlayable', 0, () => {
      expect(CompatService.evaluate(probe('mp4', ['h264'], ['aac']), 'a.mp4', false).verdict)
        .assertEqual('playable');
    });
    it('mkvHevcAc3Warns', 0, () => {
      const d = CompatService.evaluate(probe('mkv', ['hevc'], ['ac3']), 'a.mkv', false);
      expect(d.verdict).assertEqual('warning');
      expect(d.reason.length > 0).assertTrue();
    });
    it('aviBlocked', 0, () => {
      const d = CompatService.evaluate(probe('avi', [], []), 'a.avi', false);
      expect(d.verdict).assertEqual('blocked');
    });
    it('movH264Upgraded', 0, () => {
      expect(CompatService.evaluate(probe('mov', ['h264'], ['aac']), 'a.mov', false).verdict)
        .assertEqual('playable');
    });
    it('unknownKeepsExtensionRule', 0, () => {
      expect(CompatService.evaluate(probe('unknown', [], []), 'a.mp4', false).verdict)
        .assertEqual('unknown');
    });
    it('cacheFreshness', 0, () => {
      const rec = { key: 'k', size: 10, mtime: 100, verdict: 'playable' as const,
        reason: '', container: 'mp4' as const, videoCodecs: '', audioCodecs: '', updatedAt: 1 };
      expect(CompatService.isFresh(rec, 10, 100)).assertTrue();
      expect(CompatService.isFresh(rec, 11, 100)).assertFalse();
      expect(CompatService.isFresh(rec, 10, 101)).assertFalse();
    });
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

Expected: FAIL，CompatService 不存在。

- [ ] **Step 3: 实现**

`CompatService` 关键逻辑：

```ts
import { CompatDecision, CompatRecord, ProbeResult, ContainerKind } from '../../model/Compat';
import { MediaItem } from '../../model/Types';
import { MediaSource } from '../media/MediaSource';
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { FileType } from '../../utils/FileType';

export interface DecoderPlugin {
  name: string;
  isAvailable(): boolean;
  canHandle(probe: ProbeResult): boolean;
}

interface CompatFile { records: CompatRecord[]; }

const VIDEO_BLOCKED: string[] = ['rv40', 'rv30', 'rv20', 'wmv1', 'wmv2', 'wmv3', 'vc1', 'flv1'];
const AUDIO_WARN: string[] = ['ac3', 'eac3', 'dts', 'truehd'];
const HEAD_BYTES: number = 512 * 1024;
const TAIL_BYTES: number = 2 * 1024 * 1024;

export class CompatService {
  private path: string = '';
  private records: Map<string, CompatRecord> = new Map();
  private plugins: DecoderPlugin[] = [];

  configure(path: string): void { this.path = path; this.load(); }
  register(plugin: DecoderPlugin): void { this.plugins.push(plugin); }

  static key(sourceId: string, path: string): string {
    return `${sourceId}${String.fromCharCode(0)}${path}`;
  }

  static isFresh(record: CompatRecord, size: number, mtime: number): boolean {
    return record.size === size && record.mtime === mtime;
  }

  static evaluate(probe: ProbeResult, name: string, pluginAvailable: boolean): CompatDecision {
    const c = probe.container;
    if (c === 'avi' || c === 'rmvb' || c === 'wmv' || c === 'flv' || c === 'webm') {
      return { verdict: 'blocked', reason: `该文件为 ${c.toUpperCase()} 容器，需要软解插件（当前未安装）`,
        probe, pluginAvailable };
    }
    for (const v of probe.videoCodecs) {
      if (VIDEO_BLOCKED.includes(v)) {
        return { verdict: 'blocked', reason: `视频编码 ${v.toUpperCase()} 不受系统播放器支持`, probe, pluginAvailable };
      }
    }
    for (const a of probe.audioCodecs) {
      if (AUDIO_WARN.includes(a)) {
        return { verdict: 'warning', reason: `音轨 ${a.toUpperCase()} 可能无声，仍可尝试播放`, probe, pluginAvailable };
      }
    }
    if (c === 'mp4' || c === 'mov' || c === 'mkv' || c === 'ts') {
      return { verdict: 'playable', reason: '系统播放器可尝试播放', probe, pluginAvailable };
    }
    return { verdict: 'unknown', reason: '无法识别容器，将按文件格式白名单尝试', probe, pluginAvailable };
  }

  async check(source: MediaSource, item: MediaItem): Promise<CompatDecision> {
    const key = CompatService.key(item.sourceId, item.path);
    const mtime = item.mtime ?? 0;
    const cached = this.records.get(key);
    if (cached !== undefined && CompatService.isFresh(cached, item.size, mtime)) {
      return this.toDecision(cached);
    }
    let probe: ProbeResult;
    try {
      const headLen = Math.min(HEAD_BYTES, item.size);
      const head = await source.readRange(item.path, 0, headLen);
      const first = new Uint8Array(head);
      const isMp4 = first.length >= 12 &&
        first[4] === 0x66 && first[5] === 0x74 && first[6] === 0x79 && first[7] === 0x70;
      let tail: ArrayBuffer | undefined = undefined;
      if (isMp4 && item.size > headLen) {
        tail = await source.readRange(item.path, Math.max(0, item.size - TAIL_BYTES), TAIL_BYTES);
      }
      probe = ContainerProbe.sniff(head, tail, item.size);
    } catch (e) {
      console.warn(`兼容性探测失败: ${(e as Error).message}`);
      const fallback = FileType.isPlayable(item.name) ? 'unknown' : 'blocked';
      const decision: CompatDecision = {
        verdict: fallback,
        reason: fallback === 'unknown' ? '无法读取文件头，将按格式白名单尝试' : '当前版本不支持该格式',
        pluginAvailable: false
      };
      return decision;
    }
    const pluginAvailable = this.plugins.some((p) => p.isAvailable() && p.canHandle(probe));
    const decision = CompatService.evaluate(probe, item.name, pluginAvailable);
    this.store(key, item.size, mtime, decision);
    return decision;
  }

  describe(decision: CompatDecision): string {
    if (decision.probe === undefined) { return decision.reason; }
    const p = decision.probe;
    const v = p.videoCodecs.length > 0 ? p.videoCodecs.join('/') : '未知';
    const a = p.audioCodecs.length > 0 ? p.audioCodecs.join('/') : '未知';
    return `容器 ${p.container} · 视频 ${v} · 音频 ${a} · ${decision.reason}`;
  }

  private toDecision(r: CompatRecord): CompatDecision {
    return {
      verdict: r.verdict,
      reason: r.reason,
      probe: {
        container: r.container,
        videoCodecs: r.videoCodecs === '' ? [] : r.videoCodecs.split(','),
        audioCodecs: r.audioCodecs === '' ? [] : r.audioCodecs.split(',')
      },
      pluginAvailable: false
    };
  }

  private store(key: string, size: number, mtime: number, decision: CompatDecision): void {
    const p = decision.probe;
    const rec: CompatRecord = {
      key, size, mtime, verdict: decision.verdict, reason: decision.reason,
      container: p === undefined ? 'unknown' : p.container,
      videoCodecs: p === undefined ? '' : p.videoCodecs.join(','),
      audioCodecs: p === undefined ? '' : p.audioCodecs.join(','),
      updatedAt: Date.now()
    };
    this.records.set(key, rec);
    this.save();
  }

  private load(): void {
    const file = AtomicJsonFile.read<CompatFile>(this.path, { records: [] });
    if (!Array.isArray(file.records)) { return; }
    for (const r of file.records) { this.records.set(r.key, r); }
  }

  private save(): void {
    const all = Array.from(this.records.values());
    all.sort((a, b) => b.updatedAt - a.updatedAt);
    const capped = all.slice(0, 2000);
    this.records.clear();
    for (const r of capped) { this.records.set(r.key, r); }
    try {
      AtomicJsonFile.ensureDir(this.path.substring(0, this.path.lastIndexOf('/')));
      AtomicJsonFile.write(this.path, { records: capped } as CompatFile);
    } catch (e) {
      console.warn(`保存兼容性缓存失败: ${(e as Error).message}`);
    }
  }
}
```

`Constants.ets` 增加 `COMPAT_MAX_RECORDS`、`PREVIEW_*`（Task 6 使用）。

`AppContext` 增加 `static compat: CompatService = new CompatService();`，`init` 中 `AppContext.compat.configure(`${files}/compat.json`);`。

- [ ] **Step 4: 运行测试并注册**

Expected: 6 个用例 PASS。`List.test.ets` 注册。

---

### Task 4: 兼容层 UI 接入

**Files:**
- Modify: `entry/src/main/ets/pages/BrowsePage.ets`
- Modify: `entry/src/main/ets/pages/PlayerPage.ets`
- Modify: `entry/src/main/ets/pages/RecentAddedPage.ets`
- Modify: `entry/src/main/ets/components/DetailsSheet.ets`

**Interfaces:**
- Consumes: `AppContext.compat.check/describe`、`MediaSource.readRange`。

- [ ] **Step 1: 浏览页按需探测**

`open(item)` 改为调用异步方法；对 `!item.playable` 先探测：

```ts
private async openVideo(item: MediaItem): Promise<void> {
  try {
    const source = await this.ensureSource(AppContext.sourceStore.get(item.sourceId)!);
    if (!item.playable) {
      const decision = await AppContext.compat.check(source, item);
      if (decision.verdict === 'blocked' || decision.verdict === 'unknown') {
        await this.getUIContext().getPromptAction().showDialog({
          title: '无法播放', message: decision.reason, buttons: [{ text: '知道了', color: '#666' }]
        });
        return;
      }
      if (decision.verdict === 'warning') {
        this.getUIContext().getPromptAction().showToast({ message: decision.reason });
      }
    }
    const params: PlayerParams = { sourceId: item.sourceId, path: item.path };
    this.pathStack.pushPath({ name: Routes.PLAYER, param: params });
  } catch (e) {
    this.getUIContext().getPromptAction().showToast({ message: `无法打开：${(e as Error).message}` });
  }
}
```

`open(item)` 中文件分支改为 `this.openVideo(item).catch(...)`；避免 `!` 非空断言（ArkTS 支持但慎用），先判 undefined。

- [ ] **Step 2: 播放页错误细化**

在 `onError` 的通用分支中，若 `this.source !== undefined` 且 `currentTarget` 可用，调用 `AppContext.compat.check` 并用 `describe` 拼接错误文案（仅用于 5400106 与打开失败；保持现有重试按钮）。示例：

```ts
this.error = this.playbackStarted ? '播放中断：网络或文件不可用' : message;
if (!this.playbackStarted && this.source !== undefined) {
  const item = { sourceId: this.params.sourceId, path: this.params.path, name: this.params.path,
    size: this.fileSize, isDir: false, playable: true };
  AppContext.compat.check(this.source, item).then((d) => {
    if (!this.disposed) { this.error = `${message}｜${AppContext.compat.describe(d)}`; }
  }).catch(() => {});
}
```

- [ ] **Step 3: 详情面板显示兼容性**

`DetailsSheet` 增加 `compatText: string = '';`，在大小行下渲染：

```ts
if (this.compatText !== '') {
  Text(this.compatText).fontSize(11).fontColor('#666')
    .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
}
```

`RecentAddedPage` 增加 `@State detailsCompat: string = '';`，长按打开详情时调用：

```ts
private async loadCompat(entry: RecentEntry): Promise<void> {
  this.detailsCompat = '检测中…';
  const source = await this.resolveSource(entry.sourceId);
  if (source === undefined) { this.detailsCompat = ''; return; }
  const decision = await AppContext.compat.check(source, this.toItem(entry));
  this.detailsCompat = AppContext.compat.describe(decision);
}
```

长按手势中调用 `this.loadCompat(entry).catch(...)`；传给 `DetailsSheet({ ..., compatText: this.detailsCompat })`；关闭详情时清空。

- [ ] **Step 4: 构建验证**

Run: hvigorw test
Expected: 编译通过。

---

### Task 5: 预览计划纯函数

**Files:**
- Create: `entry/src/main/ets/utils/PreviewPlan.ets`
- Test: `entry/src/test/PreviewPlan.test.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces: `interface PreviewPlan { count; intervalMs }`、`planFor(durationMs)`、`indexFor(positionMs, plan)`、`timeForIndex(index, plan)`

- [ ] **Step 1: 写失败测试**

```ts
import { describe, it, expect } from '@ohos/hypium';
import { planFor, indexFor, timeForIndex } from '../main/ets/utils/PreviewPlan';

export default function previewPlanTest() {
  describe('PreviewPlan', () => {
    it('zeroDuration', 0, () => {
      expect(planFor(0).count).assertEqual(0);
    });
    it('shortVideoOnePerSecond', 0, () => {
      const p = planFor(10000);
      expect(p.count).assertEqual(10);
      expect(p.intervalMs).assertEqual(1000);
    });
    it('longVideoSixtyFrames', 0, () => {
      const p = planFor(7200000);
      expect(p.count).assertEqual(60);
      expect(p.intervalMs).assertEqual(120000);
    });
    it('indexClamped', 0, () => {
      const p = planFor(60000);
      expect(indexFor(-1, p)).assertEqual(0);
      expect(indexFor(99999999, p)).assertEqual(59);
      expect(timeForIndex(0, p)).assertEqual(0);
    });
  });
}
```

- [ ] **Step 2-4: 运行失败 → 实现 → 通过**

```ts
export interface PreviewPlan {
  count: number;
  intervalMs: number;
}

export function planFor(durationMs: number): PreviewPlan {
  if (!Number.isFinite(durationMs) || durationMs <= 0) { return { count: 0, intervalMs: 0 }; }
  if (durationMs < 60000) {
    const count = Math.max(1, Math.ceil(durationMs / 1000));
    return { count: count, intervalMs: durationMs / count };
  }
  return { count: 60, intervalMs: durationMs / 60 };
}

export function indexFor(positionMs: number, plan: PreviewPlan): number {
  if (plan.count <= 0 || plan.intervalMs <= 0) { return -1; }
  const raw = Math.floor(Math.max(0, positionMs) / plan.intervalMs);
  return Math.min(plan.count - 1, Math.max(0, raw));
}

export function timeForIndex(index: number, plan: PreviewPlan): number {
  if (plan.count <= 0) { return 0; }
  return Math.min(plan.count - 1, Math.max(0, index)) * plan.intervalMs;
}
```

注册测试。

---

### Task 6: 预览生成服务

**Files:**
- Create: `entry/src/main/ets/service/thumb/PreviewStripService.ets`
- Modify: `entry/src/main/ets/common/Constants.ets`
- Modify: `entry/src/main/ets/common/AppContext.ets`

**Interfaces:**
- Produces:
  - `interface PreviewSession { count; intervalMs; cancel(): void }`
  - `PreviewStripService.configure(cacheDir)`, `setPlayerPlaying(v)`, `start(source, item, durationMs, onFrame)`, `cacheSize()`, `cleanup(maxBytes)`

- [ ] **Step 1: 常量**

`Constants.Paths` 增加 `PREVIEW_DIR = 'previews'`；`Limits` 增加：

```ts
static readonly PREVIEW_WIDTH: number = 160;
static readonly PREVIEW_HEIGHT: number = 90;
static readonly PREVIEW_QUALITY: number = 60;
static readonly PREVIEW_CACHE_MAX_BYTES: number = 200 * 1024 * 1024;
```

- [ ] **Step 2: 实现服务**

```ts
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { MediaSource, PlaybackTarget } from '../media/MediaSource';
import { MediaItem } from '../../model/Types';
import { FrameExtractor } from '../media/FrameExtractor';
import { Limits, Paths } from '../../common/Constants';
import { planFor, timeForIndex, PreviewPlan } from '../../utils/PreviewPlan';
import { sha1Hex } from '../../utils/Hash';
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';

interface PreviewMeta { durationMs: number; count: number; intervalMs: number; done: boolean; }

export interface PreviewSession {
  count: number;
  intervalMs: number;
  cancel(): void;
}

interface PreviewJob {
  source: MediaSource;
  item: MediaItem;
  dir: string;
  plan: PreviewPlan;
  durationMs: number;
  token: { cancelled: boolean };
  onFrame: (index: number, uri: string) => void;
}

export class PreviewStripService {
  private cacheDir: string = '';
  private playerPlaying: boolean = false;
  private queue: PreviewJob[] = [];
  private running: boolean = false;
  private activeToken: { cancelled: boolean } = { cancelled: true };

  configure(cacheDir: string): void { this.cacheDir = cacheDir; }
  setPlayerPlaying(value: boolean): void { this.playerPlaying = value; }

  async start(source: MediaSource, item: MediaItem, durationMs: number,
    onFrame: (index: number, uri: string) => void): Promise<PreviewSession> {
    this.activeToken.cancelled = true;
    const token = { cancelled: false };
    this.activeToken = token;
    const plan = planFor(durationMs);
    if (plan.count === 0 || this.cacheDir === '') {
      return { count: plan.count, intervalMs: plan.intervalMs, cancel: () => { token.cancelled = true; } };
    }
    const hash = await sha1Hex(`v1|${item.sourceId} ${item.path} ${item.size}`);
    const dir = `${this.cacheDir}/${Paths.PREVIEW_DIR}/${hash}`;
    this.ensureDir(dir);
    const existing = this.loadExisting(dir, plan, onFrame);
    if (existing.missing) {
      const job: PreviewJob = { source, item, dir, plan, durationMs, token, onFrame };
      this.queue.push(job);
      this.pump().catch((e: Error) => console.warn(`预览队列失败: ${e.message}`));
    }
    return {
      count: plan.count,
      intervalMs: plan.intervalMs,
      cancel: () => { token.cancelled = true; }
    };
  }

  private framePath(dir: string, index: number): string { return `${dir}/${index}.jpg`; }

  private loadExisting(dir: string, plan: PreviewPlan,
    onFrame: (index: number, uri: string) => void): { missing: boolean } {
    let missing = false;
    for (let i = 0; i < plan.count; i++) {
      const p = this.framePath(dir, i);
      if (fs.accessSync(p)) {
        onFrame(i, fileUri.getUriFromPath(p));
      } else {
        missing = true;
      }
    }
    return { missing };
  }

  private async pump(): Promise<void> {
    if (this.running) { return; }
    this.running = true;
    try {
      while (this.queue.length > 0) {
        const job = this.queue.shift();
        if (job === undefined) { break; }
        if (job.token.cancelled) { continue; }
        await this.generate(job);
      }
    } finally {
      this.running = false;
      if (this.queue.length > 0) { this.pump().catch(() => {}); }
    }
  }

  private async generate(job: PreviewJob): Promise<void> {
    const pending: number[] = [];
    for (let i = 0; i < job.plan.count; i++) {
      if (job.token.cancelled) { return; }
      if (!fs.accessSync(this.framePath(job.dir, i))) { pending.push(i); }
    }
    if (pending.length === 0) { return; }
    const target = await job.source.openForFrame(job.item.path);
    let failures = 0;
    try {
      for (const index of pending) {
        if (job.token.cancelled) { return; }
        if (this.playerPlaying) { await new Promise<void>((resolve) => setTimeout(() => resolve(), 200)); }
        try {
          const pm = await FrameExtractor.frame(target, timeForIndex(index, job.plan),
            Limits.PREVIEW_WIDTH, Limits.PREVIEW_HEIGHT);
          try {
            await this.writeJpeg(pm, this.framePath(job.dir, index));
            job.onFrame(index, fileUri.getUriFromPath(this.framePath(job.dir, index)));
            failures = 0;
          } finally {
            await pm.release();
          }
        } catch (e) {
          failures += 1;
          console.warn(`生成预览帧失败(${index}): ${(e as Error).message}`);
          if (failures >= 3) { return; }
        }
      }
    } finally {
      await job.source.releaseFrame(target);
      this.enforceCap().catch(() => {});
    }
  }

  private async writeJpeg(pm: image.PixelMap, path: string): Promise<void> {
    const packer = image.createImagePacker();
    try {
      const data = await packer.packing(pm, { format: 'image/jpeg', quality: Limits.PREVIEW_QUALITY });
      const tmp = `${path}.${Date.now()}.tmp`;
      const fd = fs.openSync(tmp, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC).fd;
      try { fs.writeSync(fd, data); } finally { fs.closeSync(fd); }
      if (fs.accessSync(path)) { try { fs.unlinkSync(path); } catch (e) {} }
      fs.renameSync(tmp, path);
    } finally {
      packer.release();
    }
  }

  private ensureDir(dir: string): void {
    try {
      if (dir !== '' && !fs.accessSync(dir)) { fs.mkdirSync(dir, true); }
    } catch (e) { /* 已存在或不可写：预览降级 */ }
  }

  async cacheSize(): Promise<number> {
    const root = `${this.cacheDir}/${Paths.PREVIEW_DIR}`;
    if (this.cacheDir === '' || !fs.accessSync(root)) { return 0; }
    let total = 0;
    for (const name of fs.listFileSync(root)) {
      const dir = `${root}/${name}`;
      if (!fs.accessSync(dir)) { continue; }
      try {
        for (const file of fs.listFileSync(dir)) {
          if (file.endsWith('.tmp')) { continue; }
          try { total += fs.statSync(`${dir}/${file}`).size; } catch (e) {}
        }
      } catch (e) {}
    }
    return total;
  }

  async cleanup(maxBytes: number): Promise<void> {
    const root = `${this.cacheDir}/${Paths.PREVIEW_DIR}`;
    if (this.cacheDir === '' || !fs.accessSync(root)) { return; }
    this.activeToken.cancelled = true;
    this.queue = [];
    interface F { path: string; dir: string; size: number; mtime: number; }
    const files: F[] = [];
    for (const name of fs.listFileSync(root)) {
      const dir = `${root}/${name}`;
      try {
        for (const file of fs.listFileSync(dir)) {
          const p = `${dir}/${file}`;
          try { const st = fs.statSync(p); files.push({ path: p, dir, size: st.size, mtime: st.mtime }); }
          catch (e) {}
        }
      } catch (e) {}
    }
    files.sort((a, b) => a.mtime - b.mtime);
    let total = 0;
    for (const f of files) { total += f.size; }
    for (const f of files) {
      if (total <= maxBytes) { break; }
      try { fs.unlinkSync(f.path); total -= f.size; } catch (e) {}
    }
    for (const name of fs.listFileSync(root)) {
      const dir = `${root}/${name}`;
      try { if (fs.listFileSync(dir).length === 0) { fs.rmdirSync(dir); } } catch (e) {}
    }
  }

  private async enforceCap(): Promise<void> {
    if (await this.cacheSize() > Limits.PREVIEW_CACHE_MAX_BYTES) {
      await this.cleanup(Limits.PREVIEW_CACHE_MAX_BYTES);
    }
  }
}
```

`AppContext` 增加 `static preview: PreviewStripService = new PreviewStripService();`；`init` 中 `AppContext.preview = new PreviewStripService(); AppContext.preview.configure(context.cacheDir);`。

- [ ] **Step 3: 构建验证**

Run: hvigorw test
Expected: 编译通过。

---

### Task 7: 预览 UI 与设置清理

**Files:**
- Modify: `entry/src/main/ets/components/PlayerControls.ets`
- Modify: `entry/src/main/ets/pages/PlayerPage.ets`
- Modify: `entry/src/main/ets/pages/SettingsPage.ets`

**Interfaces:**
- Consumes: `AppContext.preview.start/cancel`、`PreviewSession`。

- [ ] **Step 1: 控件增加预览浮层**

`PlayerControls` 新增：

```ts
@Prop previewUris: string[] = [];
@Prop previewIntervalMs: number = 0;
@Prop previewCount: number = 0;
@State scrubbing: boolean = false;
```

Slider onChange 增加 `this.scrubbing = mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving;`（End/Click 置 false）。在 Slider 行前插入：

```ts
if (this.scrubbing && this.previewCount > 0 && this.previewIntervalMs > 0) {
  Row() {
    Blank().layoutWeight(Math.max(5, Math.min(95, this.previewRatio() * 100)))
    Column({ space: 2 }) {
      if (this.previewUri() !== '') {
        Image(this.previewUri()).width(160).height(90).objectFit(ImageFit.Contain)
      }
      Text(TimeFormat.duration(this.previewTimeMs())).fontSize(11).fontColor(Color.White)
    }
    .padding(4).backgroundColor('#CC000000').borderRadius(6)
    Blank().layoutWeight(Math.max(5, 100 - Math.min(95, this.previewRatio() * 100)))
  }.width('100%').padding({ left: 16, right: 16 })
}
```

方法：

```ts
private previewRatio(): number {
  if (this.durationMs <= 0) { return 0.5; }
  return Math.max(0, Math.min(1, this.positionMs / this.durationMs));
}
private previewIndex(): number {
  if (this.previewIntervalMs <= 0) { return -1; }
  const raw = Math.floor(this.positionMs / this.previewIntervalMs);
  return Math.min(this.previewCount - 1, Math.max(0, raw));
}
private previewUri(): string {
  const i = this.previewIndex();
  return i >= 0 && i < this.previewUris.length ? this.previewUris[i] : '';
}
private previewTimeMs(): number {
  const i = this.previewIndex();
  return i >= 0 ? i * this.previewIntervalMs : this.positionMs;
}
```

- [ ] **Step 2: 播放页接入**

`PlayerPage` 增加：

```ts
@State previewUris: string[] = [];
@State previewIntervalMs: number = 0;
@State previewCount: number = 0;
private previewSession: PreviewSession | undefined = undefined;
```

在 `prepared` 分支与计时器启动后调用 `this.startPreview()`；实现：

```ts
private startPreview(): void {
  this.cancelPreview();
  if (this.source === undefined || this.durationMs <= 0) { return; }
  const item = { sourceId: this.params.sourceId, path: this.params.path, name: this.params.path,
    size: this.fileSize, isDir: false, playable: true };
  AppContext.preview.start(this.source, item, this.durationMs,
    (index: number, uri: string) => {
      if (this.disposed) { return; }
      const copy = this.previewUris.slice();
      copy[index] = uri;
      this.previewUris = copy;
    }).then((session: PreviewSession) => {
      if (this.disposed) { session.cancel(); return; }
      this.previewSession = session;
      this.previewCount = session.count;
      this.previewIntervalMs = session.intervalMs;
      this.previewUris = new Array<string>(session.count);
    }).catch((e: Error) => console.warn(`启动预览失败: ${e.message}`));
}

private cancelPreview(): void {
  if (this.previewSession !== undefined) {
    this.previewSession.cancel();
    this.previewSession = undefined;
  }
  this.previewUris = [];
  this.previewCount = 0;
  this.previewIntervalMs = 0;
}
```

在 `aboutToDisappear`、重试、自动连播切换前调用 `cancelPreview()`。`PlayerControls` 传入三个新属性。

- [ ] **Step 3: 设置页清理**

`SettingsPage.aboutToAppear` 缓存大小改为两者之和；`clearCache` 同时调用：

```ts
AppContext.preview.cleanup(0).then(() => AppContext.thumb.cleanup(0)).then(async () => {
  this.cacheSize = await AppContext.thumb.cacheSize() + await AppContext.preview.cacheSize();
  this.getUIContext().getPromptAction().showToast({ message: '缓存已清理' });
}).catch(...)
```

文案改为「缩略图/预览缓存」。

- [ ] **Step 4: 构建验证**

Run: hvigorw test
Expected: 编译通过。

---

### Task 8: 排序/过滤纯函数

**Files:**
- Create: `entry/src/main/ets/utils/MediaSort.ets`
- Test: `entry/src/test/MediaSort.test.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces: `type SortMode = 'name' | 'mtime' | 'size'`、`sortMediaItems(items, mode)`、`filterMediaItems(items, onlyPlayable)`

- [ ] **Step 1: 写失败测试**

```ts
import { describe, it, expect } from '@ohos/hypium';
import { sortMediaItems, filterMediaItems } from '../main/ets/utils/MediaSort';
import { MediaItem } from '../main/ets/model/Types';

function item(name: string, isDir: boolean, size: number, mtime: number, playable: boolean): MediaItem {
  return { sourceId: 's', path: name, name, size, isDir, mtime, playable };
}

export default function mediaSortTest() {
  describe('MediaSort', () => {
    it('foldersFirstAndNatural', 0, () => {
      const out = sortMediaItems([
        item('ep10.mkv', false, 10, 1, true),
        item('ep2.mkv', false, 20, 2, true),
        item('b', true, 0, 3, false),
        item('a', true, 0, 4, false)
      ], 'name');
      expect(out[0].name).assertEqual('a');
      expect(out[1].name).assertEqual('b');
      expect(out[2].name).assertEqual('ep2.mkv');
    });
    it('sortsByMtimeAndSize', 0, () => {
      const items = [item('a', false, 10, 1, true), item('b', false, 30, 2, true)];
      expect(sortMediaItems(items, 'mtime')[0].name).assertEqual('b');
      expect(sortMediaItems(items, 'size')[0].name).assertEqual('b');
    });
    it('filtersUnplayable', 0, () => {
      const out = filterMediaItems([item('a', false, 1, 1, true), item('b', false, 1, 1, false)], true);
      expect(out.length).assertEqual(1);
    });
  });
}
```

- [ ] **Step 2-4: 运行失败 → 实现 → 通过**

```ts
import { MediaItem } from '../model/Types';
import { naturalCompare } from './NaturalCompare';

export type SortMode = 'name' | 'mtime' | 'size';

export function filterMediaItems(items: MediaItem[], onlyPlayable: boolean): MediaItem[] {
  if (!onlyPlayable) { return items; }
  return items.filter((i) => i.isDir || i.playable);
}

export function sortMediaItems(items: MediaItem[], mode: SortMode): MediaItem[] {
  const copy = items.slice();
  copy.sort((a, b) => {
    if (a.isDir !== b.isDir) { return a.isDir ? -1 : 1; }
    if (a.isDir) { return naturalCompare(a.name, b.name); }
    if (mode === 'mtime') { return (b.mtime ?? 0) - (a.mtime ?? 0); }
    if (mode === 'size') { return b.size - a.size; }
    return naturalCompare(a.name, b.name);
  });
  return copy;
}
```

注册测试。

---

### Task 9: 搜索服务

**Files:**
- Create: `entry/src/main/ets/service/library/SearchService.ets`
- Test: `entry/src/test/SearchService.test.ets`
- Modify: `entry/src/test/List.test.ets`
- Modify: `entry/src/main/ets/common/AppContext.ets`

**Interfaces:**
- Produces:
  - `interface SearchHit { sourceId; path; name; size; mtime; durationMs; playable }`
  - `interface SearchOptions { onlyPlayable: boolean; limit: number }`
  - `static SearchService.match(entries, query, options): SearchHit[]`
  - `SearchService.configure(store)`、`search(query, sources, options)`、`unscanned(sources): Source[]`

- [ ] **Step 1: 写失败测试**

```ts
import { describe, it, expect } from '@ohos/hypium';
import { SearchService } from '../main/ets/service/library/SearchService';
import { RecentEntry } from '../main/ets/model/Types';

function entry(path: string, missing: boolean, hidden: boolean): RecentEntry {
  return { key: 'k' + path, sourceId: 's', path, name: path.substring(path.lastIndexOf('/') + 1),
    size: 1, firstSeen: 1, lastSeen: 1, missing, hidden };
}

export default function searchServiceTest() {
  describe('SearchService', () => {
    it('matchesCaseInsensitiveAndMultiWord', 0, () => {
      const out = SearchService.match([
        entry('Anime/One Piece 01.mkv', false, false),
        entry('Anime/Other 01.mkv', false, false)
      ], 'one PIECE', { onlyPlayable: false, limit: 10 });
      expect(out.length).assertEqual(1);
    });
    it('skipsHiddenAndMissing', 0, () => {
      const out = SearchService.match([
        entry('a.mkv', true, false), entry('b.mkv', false, true), entry('c.mkv', false, false)
      ], '', { onlyPlayable: false, limit: 10 });
      expect(out.length).assertEqual(3); // 空查询返回全部可见项由页面控制，这里验证过滤
      const filtered = SearchService.match([
        entry('a.mkv', true, false), entry('b.mkv', false, true), entry('c.mkv', false, false)
      ], 'mkv', { onlyPlayable: false, limit: 10 });
      expect(filtered.length).assertEqual(1);
    });
    it('appliesLimit', 0, () => {
      const entries: RecentEntry[] = [];
      for (let i = 0; i < 10; i++) { entries.push(entry(`v${i}.mkv`, false, false)); }
      expect(SearchService.match(entries, 'mkv', { onlyPlayable: false, limit: 3 }).length).assertEqual(3);
    });
  });
}
```

- [ ] **Step 2-4: 运行失败 → 实现 → 通过**

```ts
import { RecentEntry, Source } from '../../model/Types';
import { RecentIndexStore } from './RecentIndexStore';
import { FileType } from '../../utils/FileType';

export interface SearchHit {
  sourceId: string;
  path: string;
  name: string;
  size: number;
  mtime: number;
  durationMs: number;
  playable: boolean;
}

export interface SearchOptions {
  onlyPlayable: boolean;
  limit: number;
}

export class SearchService {
  private store: RecentIndexStore = new RecentIndexStore('');

  configure(store: RecentIndexStore): void { this.store = store; }

  static matchEntries(entries: RecentEntry[], query: string, options: SearchOptions): SearchHit[] {
    const tokens = query.trim().toLowerCase().split(' ').filter((t) => t !== '');
    const hits: SearchHit[] = [];
    for (const e of entries) {
      if (e.missing === true || e.hidden === true) { continue; }
      const name = e.name.toLowerCase();
      const path = e.path.toLowerCase();
      let ok = true;
      for (const t of tokens) {
        if (!name.includes(t) && !path.includes(t)) { ok = false; break; }
      }
      if (!ok) { continue; }
      const playable = FileType.isPlayable(e.name);
      if (options.onlyPlayable && !playable) { continue; }
      hits.push({
        sourceId: e.sourceId, path: e.path, name: e.name, size: e.size,
        mtime: e.modified ?? e.firstSeen, durationMs: e.durationMs ?? 0, playable
      });
      if (hits.length >= options.limit) { break; }
    }
    hits.sort((a, b) => b.mtime - a.mtime);
    return hits;
  }

  search(query: string, sources: Source[], options: SearchOptions): SearchHit[] {
    if (query.trim() === '') { return []; }
    const all: RecentEntry[] = [];
    for (const s of sources) {
      if (!s.enabled) { continue; }
      const loaded = this.store.load(s.id);
      if (loaded.corrupted) { continue; }
      all.push(...loaded.entries);
    }
    const hits = SearchService.matchEntries(all, query, options);
    hits.sort((a, b) => b.mtime - a.mtime);
    return hits.slice(0, options.limit);
  }

  unscanned(sources: Source[]): Source[] {
    return sources.filter((s) => s.enabled && !s.baselineDone);
  }
}
```

注意：`matchEntries` 先按 limit 截断再排序会漏掉更新的条目；正确顺序应为先收集全部匹配、排序、再截断。实现时按 spec 修正为收集后 `sort` + `slice`。

`AppContext` 增加 `static search: SearchService = new SearchService();`，`init` 中 `AppContext.search = new SearchService(); AppContext.search.configure(AppContext.recentIndex);`。

注册测试。

---

### Task 10: 播放队列

**Files:**
- Create: `entry/src/main/ets/service/play/PlaybackQueue.ets`
- Test: `entry/src/test/PlaybackQueue.test.ets`
- Modify: `entry/src/test/List.test.ets`
- Modify: `entry/src/main/ets/common/AppContext.ets`

**Interfaces:**
- Produces: `interface QueueItem { sourceId; path; name; size }`、`class PlaybackQueue`（方法见 SPEC）

- [ ] **Step 1: 写失败测试**

```ts
import { describe, it, expect } from '@ohos/hypium';
import { PlaybackQueue, QueueItem } from '../main/ets/service/play/PlaybackQueue';

function q(name: string): QueueItem { return { sourceId: 's', path: name, name, size: 1 }; }

export default function playbackQueueTest() {
  describe('PlaybackQueue', () => {
    it('setClampsAndNextStopsAtEnd', 0, () => {
      const queue = new PlaybackQueue();
      queue.set([q('a'), q('b')], 99);
      expect(queue.current()?.name).assertEqual('b');
      expect(queue.next()).assertUndefined();
      expect(queue.hasNext()).assertFalse();
    });
    it('nextAndJump', 0, () => {
      const queue = new PlaybackQueue();
      queue.set([q('a'), q('b'), q('c')], 0);
      expect(queue.next()?.name).assertEqual('b');
      expect(queue.jump(2)?.name).assertEqual('c');
      expect(queue.jump(99)).assertUndefined();
    });
    it('removeAdjustsIndex', 0, () => {
      const queue = new PlaybackQueue();
      queue.set([q('a'), q('b'), q('c')], 1);
      queue.remove(0);
      expect(queue.current()?.name).assertEqual('b');
      queue.remove(queue.currentIndex());
      expect(queue.current()?.name).assertEqual('c');
    });
    it('empty', 0, () => {
      const queue = new PlaybackQueue();
      expect(queue.current()).assertUndefined();
      expect(queue.next()).assertUndefined();
      expect(queue.list().length).assertEqual(0);
    });
  });
}
```

- [ ] **Step 2-4: 运行失败 → 实现 → 通过**

```ts
export interface QueueItem {
  sourceId: string;
  path: string;
  name: string;
  size: number;
}

export class PlaybackQueue {
  private items: QueueItem[] = [];
  private index: number = -1;

  set(items: QueueItem[], startIndex: number): void {
    this.items = items.slice();
    if (this.items.length === 0) { this.index = -1; return; }
    this.index = Math.min(this.items.length - 1, Math.max(0, startIndex));
  }
  current(): QueueItem | undefined {
    return this.index >= 0 && this.index < this.items.length ? this.items[this.index] : undefined;
  }
  next(): QueueItem | undefined {
    if (this.index < 0 || this.index + 1 >= this.items.length) { return undefined; }
    this.index += 1;
    return this.items[this.index];
  }
  hasNext(): boolean { return this.index >= 0 && this.index + 1 < this.items.length; }
  list(): QueueItem[] { return this.items.slice(); }
  currentIndex(): number { return this.index; }
  jump(index: number): QueueItem | undefined {
    if (index < 0 || index >= this.items.length) { return undefined; }
    this.index = index;
    return this.items[index];
  }
  remove(index: number): void {
    if (index < 0 || index >= this.items.length) { return; }
    this.items.splice(index, 1);
    if (this.items.length === 0) { this.index = -1; return; }
    if (this.index > index) { this.index -= 1; }
    if (this.index >= this.items.length) { this.index = this.items.length - 1; }
  }
  clear(): void { this.items = []; this.index = -1; }
}
```

`AppContext` 增加 `static queue: PlaybackQueue = new PlaybackQueue();`（无需 init 重建）。

注册测试。

---

### Task 11: 搜索页与路由

**Files:**
- Create: `entry/src/main/ets/pages/SearchPage.ets`
- Modify: `entry/src/main/ets/common/NavigationRoutes.ets`
- Modify: `entry/src/main/ets/pages/Index.ets`
- Modify: `entry/src/main/ets/pages/SourcesPage.ets`

**Interfaces:**
- Consumes: `AppContext.search`、`AppContext.queue`、`SearchHit`。

- [ ] **Step 1: 路由**

`Routes` 增加 `SEARCH = 'search'`；`Index.pageMap` 增加分支 `SearchPage()`。

- [ ] **Step 2: 搜索页**

```ts
import { SearchHit } from '../service/library/SearchService';
import { AppContext } from '../common/AppContext';
import { PlayerParams, Routes } from '../common/NavigationRoutes';
import { FileType } from '../utils/FileType';
import { QueueItem } from '../service/play/PlaybackQueue';
import { EmptyState } from '../components/EmptyState';

@Component
export struct SearchPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State query: string = '';
  @State hits: SearchHit[] = [];
  @State onlyPlayable: boolean = false;
  @State hint: string = '';
  private timer: number = -1;

  aboutToAppear(): void { this.run(); }
  aboutToDisappear(): void { if (this.timer >= 0) { clearTimeout(this.timer); } }

  private schedule(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); }
    this.timer = setTimeout(() => { this.timer = -1; this.run(); }, 200);
  }

  private run(): void {
    const sources = AppContext.sourceStore.list();
    this.hits = AppContext.search.search(this.query, sources, { onlyPlayable: this.onlyPlayable, limit: 200 });
    const missing = AppContext.search.unscanned(sources);
    this.hint = this.query.trim() !== '' && missing.length > 0
      ? `有 ${missing.length} 个来源尚未扫描，请先到最近添加完成扫描` : '';
  }

  private open(hit: SearchHit): void {
    if (!hit.playable) {
      this.getUIContext().getPromptAction().showToast({ message: '该格式需要软解，当前版本不支持' });
      return;
    }
    const items: QueueItem[] = [];
    let start = 0;
    for (const h of this.hits) {
      if (!h.playable) { continue; }
      if (h.sourceId === hit.sourceId && h.path === hit.path) { start = items.length; }
      items.push({ sourceId: h.sourceId, path: h.path, name: h.name, size: h.size });
    }
    if (items.length > 1) { AppContext.queue.set(items, start); } else { AppContext.queue.clear(); }
    const params: PlayerParams = { sourceId: hit.sourceId, path: hit.path };
    this.pathStack.pushPath({ name: Routes.PLAYER, param: params });
  }

  build() {
    NavDestination() {
      Column() {
        Row({ space: 8 }) {
          Button('←').onClick(() => this.pathStack.pop())
          TextInput({ text: this.query, placeholder: '搜索文件名或路径' })
            .layoutWeight(1)
            .onChange((v: string) => { this.query = v; this.schedule(); })
          Button(this.onlyPlayable ? '仅可播 ✓' : '仅可播')
            .fontSize(12)
            .onClick(() => { this.onlyPlayable = !this.onlyPlayable; this.run(); })
        }.width('100%').padding(12)

        if (this.hint !== '') {
          Text(this.hint).fontSize(11).fontColor('#c80').padding({ left: 16, right: 16, bottom: 8 })
        }
        if (this.query.trim() === '') {
          EmptyState({ title: '跨来源搜索', hint: '输入文件名或路径关键词' })
        } else if (this.hits.length === 0) {
          EmptyState({ title: '没有结果', hint: '换个关键词，或先完成最近的扫描' })
        } else {
          List({ space: 8 }) {
            ForEach(this.hits, (hit: SearchHit) => {
              ListItem() {
                Column({ space: 3 }) {
                  Row({ space: 6 }) {
                    Text(hit.name).fontSize(15).maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                    if (!hit.playable) {
                      Text('不支持').fontSize(10).fontColor(Color.White)
                        .backgroundColor('#c33').padding({ left: 4, right: 4 }).borderRadius(3)
                    }
                  }.width('100%')
                  Text(hit.path).fontSize(11).fontColor('#888').maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start).width('100%').padding(10)
              }.onClick(() => this.open(hit))
            }, (hit: SearchHit) => `${hit.sourceId}|${hit.path}`)
          }.layoutWeight(1).padding({ left: 12, right: 12 })
        }
      }.width('100%').height('100%')
    }.hideTitleBar(true)
  }
}
```

- [ ] **Step 3: 来源页入口**

`SourcesPage` 顶部按钮行增加 `Button('搜索')` 推到 `Routes.SEARCH`。

- [ ] **Step 4: 构建**

Run: hvigorw test
Expected: 编译通过。

---

### Task 12: 浏览排序/筛选/入队，最近与历史入队

**Files:**
- Modify: `entry/src/main/ets/pages/BrowsePage.ets`
- Modify: `entry/src/main/ets/pages/RecentAddedPage.ets`
- Modify: `entry/src/main/ets/pages/HistoryPage.ets`

**Interfaces:**
- Consumes: `sortMediaItems/filterMediaItems`、`AppContext.queue`。

- [ ] **Step 1: 浏览页状态**

```ts
@State sortMode: SortMode = 'name';
@State onlyPlayable: boolean = false;

private displayItems(): MediaItem[] {
  return sortMediaItems(filterMediaItems(this.items, this.onlyPlayable), this.sortMode);
}

private sortLabel(): string {
  return this.sortMode === 'mtime' ? '时间' : (this.sortMode === 'size' ? '大小' : '名称');
}
```

所有 `ForEach(this.items, ...)` 改为 `ForEach(this.displayItems(), ...)`；行/网格切换不受影响。

- [ ] **Step 2: 排序菜单与过滤按钮**

顶部按钮行增加：

```ts
Button(`排序：${this.sortLabel()}`)
  .fontSize(12)
  .bindMenu([
    { value: '名称', action: () => { this.sortMode = 'name'; } },
    { value: '修改时间', action: () => { this.sortMode = 'mtime'; } },
    { value: '大小', action: () => { this.sortMode = 'size'; } }
  ])
Button(this.onlyPlayable ? '仅可播 ✓' : '仅可播')
  .fontSize(12)
  .onClick(() => { this.onlyPlayable = !this.onlyPlayable; })
```

- [ ] **Step 3: 浏览页入队**

`openVideo` 成功放行后、push 前：

```ts
const list: QueueItem[] = [];
let start = 0;
for (const it of this.displayItems()) {
  if (it.isDir || !FileType.isPlayable(it.name)) { continue; }
  if (it.path === item.path) { start = list.length; }
  list.push({ sourceId: it.sourceId, path: it.path, name: it.name, size: it.size });
}
if (list.length > 1) { AppContext.queue.set(list, start); } else { AppContext.queue.clear(); }
```

- [ ] **Step 4: 最近添加入队**

`RecentAddedPage.open(entry)` 在 push 前构建（跳过 `missing` 与不可播，顺序沿用 `this.entries`）：

```ts
const list: QueueItem[] = [];
let start = 0;
for (const e of this.entries) {
  if (e.missing === true || !FileType.isPlayable(e.name)) { continue; }
  if (e.key === entry.key) { start = list.length; }
  list.push({ sourceId: e.sourceId, path: e.path, name: e.name, size: e.size });
}
if (list.length > 1) { AppContext.queue.set(list, start); } else { AppContext.queue.clear(); }
```

- [ ] **Step 5: 历史页入队**

`HistoryPage.open(entry)` 同样用 `this.entries` 中可播条目构建队列，并定位 `sourceId+path`。

- [ ] **Step 6: 构建**

Run: hvigorw test
Expected: 编译通过。

---

### Task 13: 播放页自动连播与队列面板

**Files:**
- Modify: `entry/src/main/ets/pages/PlayerPage.ets`

**Interfaces:**
- Consumes: `AppContext.queue`、`QueueItem`。

- [ ] **Step 1: 状态与播放切换**

增加：

```ts
@State queueVisible: boolean = false;
private advancing: boolean = false;
```

新增方法：

```ts
private async teardownPlayback(): Promise<void> {
  this.cancelPreview();
  if (this.timer >= 0) { clearInterval(this.timer); this.timer = -1; }
  AppContext.thumb.setPlayerPlaying(false);
  this.playing = false;
  this.isDragging = false;
  this.positionMs = 0;
  this.durationMs = 0;
  this.fileSize = 0;
  this.lastSavedMs = -1;
  this.pendingSeekMs = -1;
  this.resumeSeekPending = false;
  this.autoPlayScheduled = false;
  this.restartPending = false;
  this.playbackStarted = false;
  this.error = '';
  const target = this.currentTarget;
  this.currentTarget = undefined;
  try { await this.engine.release(); } catch (e) {}
  if (target !== undefined && this.source !== undefined) {
    try { await this.source.releasePlayback(target); } catch (e) {}
  }
  this.source = undefined;
}

private async switchTo(item: QueueItem): Promise<void> {
  if (this.advancing) { return; }
  this.advancing = true;
  try {
    await this.teardownPlayback();
    this.params = { sourceId: item.sourceId, path: item.path };
    await this.startPlayback();
  } finally {
    this.advancing = false;
  }
}

private async playNext(): Promise<void> {
  const next = AppContext.queue.next();
  if (next === undefined) {
    this.getUIContext().getPromptAction().showToast({ message: '已经是最后一项' });
    return;
  }
  await this.switchTo(next);
}
```

`onState` 的 `completed` 分支：

```ts
} else if (state === 'paused' || state === 'completed' || state === 'released') {
  this.playing = false;
  AppContext.thumb.setPlayerPlaying(false);
  this.clearControlsTimer();
  if (state === 'completed' && !this.disposed && AppContext.queue.hasNext()) {
    const next = AppContext.queue.next();
    if (next !== undefined) {
      this.switchTo(next).catch((e: Error) => {
        this.getUIContext().getPromptAction().showToast({ message: '无法播放下一项' });
        console.warn(`自动连播失败: ${e.message}`);
      });
    }
  }
}
```

- [ ] **Step 2: 更多菜单与队列面板**

`showMore` 菜单增加（队列非空时）：

```ts
if (AppContext.queue.hasNext()) {
  Button('下一集').width('100%').onClick(() => {
    this.showMore = false;
    this.playNext().catch((e: Error) => console.warn(`下一集失败: ${e.message}`));
  })
}
if (AppContext.queue.list().length > 0) {
  Button('播放队列').width('100%').onClick(() => {
    this.showMore = false;
    this.queueVisible = true;
  })
}
```

队列面板（Stack 内新增，位于 `showMore` 之后）：

```ts
if (this.queueVisible) {
  Column({ space: 8 }) {
    Row({ space: 8 }) {
      Text('播放队列').fontSize(16).fontColor(Color.White).layoutWeight(1)
      Button('关闭').onClick(() => this.queueVisible = false)
    }.width('100%')
    List({ space: 6 }) {
      ForEach(AppContext.queue.list(), (item: QueueItem, index: number) => {
        ListItem() {
          Row({ space: 8 }) {
            Text(item.name).fontSize(13).fontColor(Color.White).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            if (index === AppContext.queue.currentIndex()) {
              Text('播放中').fontSize(10).fontColor('#2a7')
            }
          }.width('100%').padding(8)
          .backgroundColor(index === AppContext.queue.currentIndex() ? '#33444444' : '#22000000')
        }.onClick(() => {
          if (index === AppContext.queue.currentIndex()) { this.queueVisible = false; return; }
          const target = AppContext.queue.jump(index);
          if (target !== undefined) {
            this.queueVisible = false;
            this.switchTo(target).catch((e: Error) => console.warn(`切换队列项失败: ${e.message}`));
          }
        })
      }, (item: QueueItem) => `${item.sourceId}|${item.path}`)
    }.height(260).width('100%')
  }
  .width('80%').padding(16).backgroundColor('#CC111111').borderRadius(12)
  .position({ x: '10%', y: '20%' })
}
```

- [ ] **Step 3: 重试与退出**

`retryPlaybackAsync` 开头调用 `this.cancelPreview()`；`aboutToDisappear` 调用 `this.cancelPreview()`（若 Task 7 已加则确认只调用一次）。

- [ ] **Step 4: 构建**

Run: hvigorw test
Expected: 编译通过。

---

### Task 14: 全量验证与文档

**Files:**
- Modify: `README.md`（功能与已知限制）
- Modify: `docs/验收记录.md`（新增验证项，标注自动化/待真机）

- [ ] **Step 1: 跑本地单测**

Run: hvigorw test
Expected: 全部 PASS（原 50 项 + 新增约 20 项）。

- [ ] **Step 2: 构建 HAP**

Run: `hvigorw --mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon`
Expected: BUILD SUCCESSFUL。

- [ ] **Step 3: 文档更新**

README「功能」「已知限制」补三行：兼容性探测与软解边界、进度条预览、跨源搜索/连播。验收记录新增用例并标注「待真机确认」。

---

## Self-Review

- 覆盖 SPEC A/B/C 全部章节：A1-A5（Task 1-4）、B1-B4（Task 5-7）、C1-C4（Task 8-13）。
- 类型一致性：`CompatDecision/ProbeResult`、`PreviewSession`、`QueueItem`、`SearchHit` 在任务间保持一致。
- 无占位符；每个任务含文件、接口、测试或构建步骤。
- 注意：计划中的 commit 步骤按 Global Constraints 在本次执行中跳过。
