import { CompatDecision, CompatRecord, ProbeResult } from '../../model/Compat';
import { MediaItem } from '../../model/Types';
import { MediaSource } from '../media/MediaSource';
import { ContainerProbe } from './ContainerProbe';
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { Limits } from '../../common/Constants';

export interface DecoderPlugin {
  name: string;
  isAvailable(): boolean;
  canHandle(probe: ProbeResult): boolean;
}

interface CompatFile {
  records: CompatRecord[];
}

const VIDEO_BLOCKED: string[] = ['rv40', 'rv30', 'rv20', 'wmv1', 'wmv2', 'wmv3', 'vc1', 'flv1'];
const AUDIO_WARN: string[] = ['ac3', 'eac3', 'dts', 'truehd'];
const HEAD_BYTES: number = 512 * 1024;
const TAIL_BYTES: number = 2 * 1024 * 1024;

export class CompatService {
  private path: string = '';
  private records: Map<string, CompatRecord> = new Map();
  private plugins: DecoderPlugin[] = [];

  configure(path: string): void {
    this.path = path;
    this.load();
  }

  register(plugin: DecoderPlugin): void {
    this.plugins.push(plugin);
  }

  static key(sourceId: string, path: string): string {
    return `${sourceId}${String.fromCharCode(0)}${path}`;
  }

  static isFresh(record: CompatRecord, size: number, mtime: number): boolean {
    return record.size === size && record.mtime === mtime;
  }

  static evaluate(probe: ProbeResult, name: string, pluginAvailable: boolean): CompatDecision {
    const container = probe.container;
    if (container === 'avi' || container === 'rmvb' || container === 'wmv' ||
      container === 'flv' || container === 'webm') {
      return {
        verdict: 'blocked',
        reason: `该文件为 ${container.toUpperCase()} 容器，需要软解插件（当前未安装）`,
        probe: probe,
        pluginAvailable: pluginAvailable
      };
    }
    for (const codec of probe.videoCodecs) {
      if (VIDEO_BLOCKED.includes(codec)) {
        return {
          verdict: 'blocked',
          reason: `视频编码 ${codec.toUpperCase()} 不受系统播放器支持`,
          probe: probe,
          pluginAvailable: pluginAvailable
        };
      }
    }
    for (const codec of probe.audioCodecs) {
      if (AUDIO_WARN.includes(codec)) {
        return {
          verdict: 'warning',
          reason: `音轨 ${codec.toUpperCase()} 可能无声，仍可尝试播放`,
          probe: probe,
          pluginAvailable: pluginAvailable
        };
      }
    }
    if (container === 'mp4' || container === 'mov' || container === 'mkv' || container === 'ts') {
      return {
        verdict: 'playable',
        reason: '系统播放器可尝试播放',
        probe: probe,
        pluginAvailable: pluginAvailable
      };
    }
    return {
      verdict: 'unknown',
      reason: '无法识别容器，将按文件格式白名单尝试',
      probe: probe,
      pluginAvailable: pluginAvailable
    };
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
      return {
        verdict: 'unknown',
        reason: '无法读取文件头，将按格式白名单尝试',
        pluginAvailable: false
      };
    }
    let pluginAvailable = false;
    for (const plugin of this.plugins) {
      if (plugin.isAvailable() && plugin.canHandle(probe)) {
        pluginAvailable = true;
        break;
      }
    }
    const decision = CompatService.evaluate(probe, item.name, pluginAvailable);
    this.store(key, item.size, mtime, decision);
    return decision;
  }

  describe(decision: CompatDecision): string {
    if (decision.probe === undefined) {
      return decision.reason;
    }
    const probe = decision.probe;
    const video = probe.videoCodecs.length > 0 ? probe.videoCodecs.join('/') : '未知';
    const audio = probe.audioCodecs.length > 0 ? probe.audioCodecs.join('/') : '未知';
    return `容器 ${probe.container} · 视频 ${video} · 音频 ${audio} · ${decision.reason}`;
  }

  private toDecision(record: CompatRecord): CompatDecision {
    return {
      verdict: record.verdict,
      reason: record.reason,
      probe: {
        container: record.container,
        videoCodecs: record.videoCodecs === '' ? [] : record.videoCodecs.split(','),
        audioCodecs: record.audioCodecs === '' ? [] : record.audioCodecs.split(',')
      },
      pluginAvailable: false
    };
  }

  private store(key: string, size: number, mtime: number, decision: CompatDecision): void {
    const probe = decision.probe;
    const record: CompatRecord = {
      key: key,
      size: size,
      mtime: mtime,
      verdict: decision.verdict,
      reason: decision.reason,
      container: probe === undefined ? 'unknown' : probe.container,
      videoCodecs: probe === undefined ? '' : probe.videoCodecs.join(','),
      audioCodecs: probe === undefined ? '' : probe.audioCodecs.join(','),
      updatedAt: Date.now()
    };
    this.records.set(key, record);
    this.save();
  }

  private load(): void {
    if (this.path === '') {
      return;
    }
    const file = AtomicJsonFile.read<CompatFile>(this.path, { records: [] });
    if (!Array.isArray(file.records)) {
      return;
    }
    for (const record of file.records) {
      this.records.set(record.key, record);
    }
  }

  private save(): void {
    if (this.path === '') {
      return;
    }
    const all: CompatRecord[] = [];
    this.records.forEach((record: CompatRecord) => all.push(record));
    all.sort((a, b) => b.updatedAt - a.updatedAt);
    const capped = all.slice(0, Limits.COMPAT_MAX_RECORDS);
    this.records.clear();
    for (const record of capped) {
      this.records.set(record.key, record);
    }
    try {
      const slash = this.path.lastIndexOf('/');
      if (slash > 0) {
        AtomicJsonFile.ensureDir(this.path.substring(0, slash));
      }
      const file: CompatFile = { records: capped };
      AtomicJsonFile.write(this.path, file);
    } catch (e) {
      console.warn(`保存兼容性缓存失败: ${(e as Error).message}`);
    }
  }
}
