import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { mediaKey } from '../../common/MediaKeys';

export interface FavoriteEntry {
  sourceId: string;
  path: string;
  name: string;
  size: number;
  addedAt: number;
}

// One cross-source favorites list, persisted to files/favorites.json.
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

  // Returns true when the entry is now favorited.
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
    this.data.forEach((_value: FavoriteEntry, key: string) => {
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
    const keep: Set<string> = new Set();
    for (let i = 0; i < FavoritesStore.MAX_ENTRIES; i++) {
      keep.add(mediaKey(entries[i].sourceId, entries[i].path));
    }
    const stale: string[] = [];
    this.data.forEach((_value: FavoriteEntry, key: string) => {
      if (!keep.has(key)) {
        stale.push(key);
      }
    });
    for (const key of stale) {
      this.data.delete(key);
    }
  }
}
