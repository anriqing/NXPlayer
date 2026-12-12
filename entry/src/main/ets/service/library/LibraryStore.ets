import { MediaItem } from '../../model/Types';

// Minimal in-memory scan cache. Replaced with the full persisted implementation
// in a later task.
export class LibraryStore {
  private cache: Map<string, MediaItem[]> = new Map<string, MediaItem[]>();

  get(key: string): MediaItem[] | undefined {
    return this.cache.get(key);
  }

  put(key: string, value: MediaItem[]): void {
    this.cache.set(key, value);
  }

  clear(): void {
    this.cache.clear();
  }
}
