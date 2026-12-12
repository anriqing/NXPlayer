import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { metaKey } from '../../common/MediaKeys';

export interface MediaMeta {
  durationMs: number;
  width?: number;
  height?: number;
  updatedAt: number;
}

// Duration and resolution learned while generating thumbnails. Keyed by
// "<sourceId><NUL><path><NUL><size>" so a replaced file's old metadata is never
// shown for the new bytes.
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
    this.data.forEach((_value: MediaMeta, key: string) => {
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
