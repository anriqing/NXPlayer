import { MediaItem } from '../../model/Types';
import { MediaSource } from '../media/MediaSource';

// In-memory LRU-style directory cache. Keys are "<sourceId><NUL><path>" so a
// whole source can be invalidated at once. NUL (built via fromCharCode so the
// source stays free of raw control bytes) cannot occur in a source ID or path.
// The cache is capped at 20 entries; on overflow the least-recently-put entry
// is evicted. cacheSize/get/put are exposed for unit tests.
export class LibraryStore {
  private static readonly SEP: string = String.fromCharCode(0);
  private cache: Map<string, MediaItem[]> = new Map();

  cacheSize(): number {
    return this.cache.size;
  }

  get(key: string): MediaItem[] | undefined {
    return this.cache.get(key);
  }

  put(key: string, value: MediaItem[]): void {
    this.cache.delete(key);
    this.cache.set(key, value);
    while (this.cache.size > 20) {
      const first = this.cache.keys().next();
      if (first.done === true) {
        break;
      }
      this.cache.delete(first.value);
    }
  }

  invalidate(sourceId: string): void {
    const prefix = `${sourceId}${LibraryStore.SEP}`;
    const keys = Array.from(this.cache.keys()).filter((k) => k.startsWith(prefix));
    for (const key of keys) {
      this.cache.delete(key);
    }
  }

  async list(source: MediaSource, sourceId: string, path: string): Promise<MediaItem[]> {
    const key = `${sourceId}${LibraryStore.SEP}${path}`;
    const cached = this.cache.get(key);
    if (cached !== undefined) {
      this.put(key, cached);
      return cached;
    }
    const items = await source.list(path);
    this.put(key, items);
    return items;
  }
}
