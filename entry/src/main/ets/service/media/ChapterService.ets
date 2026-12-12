import { Chapter } from '../../model/Types';
import { MediaSource } from './MediaSource';
import { ContainerProbe } from '../compat/ContainerProbe';
import { ChapterProbe } from '../compat/ChapterProbe';
import { mediaKey } from '../../common/MediaKeys';
import { withTimeout } from '../../utils/Async';

const HEAD_BYTES: number = 512 * 1024;
const TAIL_BYTES: number = 1 * 1024 * 1024;
const PROBE_TIMEOUT_MS: number = 8000;

// Reads chapter metadata on demand and caches it for the app session. MKV
// chapters usually live in the head; MP4 chpl can be in the head or the tail.
export class ChapterService {
  private cache: Map<string, Chapter[]> = new Map();

  async probe(sourceId: string, source: MediaSource, path: string,
    size: number): Promise<Chapter[]> {
    const key = `${mediaKey(sourceId, path)}${String.fromCharCode(0)}${size}`;
    const cached = this.cache.get(key);
    if (cached !== undefined) {
      return cached;
    }
    if (size <= 0) {
      return [];
    }
    try {
      const chapters = await withTimeout(
        this.readAndParse(source, path, size), PROBE_TIMEOUT_MS, '读取章节');
      if (this.cache.size > 500) {
        this.cache.clear();
      }
      this.cache.set(key, chapters);
      return chapters;
    } catch (e) {
      console.warn(`章节解析失败: ${(e as Error).message}`);
      return [];
    }
  }

  private async readAndParse(source: MediaSource, path: string,
    size: number): Promise<Chapter[]> {
    const headLen = Math.min(HEAD_BYTES, size);
    const headBuffer = await source.readRange(path, 0, headLen);
    const head = new Uint8Array(headBuffer);
    const probe = ContainerProbe.sniff(headBuffer, undefined, size);
    if (probe.container === 'mkv' || probe.container === 'webm') {
      const chapters = ChapterProbe.parseMkv(head);
      if (chapters.length > 0) {
        return chapters;
      }
    }
    if (size <= headLen) {
      return probe.container === 'mp4' || probe.container === 'mov'
        ? ChapterProbe.parseMp4(head) : [];
    }
    const tailBuffer = await source.readRange(path, Math.max(0, size - TAIL_BYTES),
      Math.min(TAIL_BYTES, size));
    const tail = new Uint8Array(tailBuffer);
    if (probe.container === 'mp4' || probe.container === 'mov') {
      const merged = new Uint8Array(head.length + tail.length);
      merged.set(head, 0);
      merged.set(tail, head.length);
      return ChapterProbe.parseMp4(merged);
    }
    return ChapterProbe.parseMkv(tail);
  }
}
