import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { mediaKey } from '../../common/MediaKeys';
import { AppSettings } from '../library/AppSettings';

export interface PlaybackPref {
  speed: number;
  updatedAt: number;
}

// Per-file playback speed memory, persisted to files/playback-prefs.json.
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
      Math.max(AppSettings.MIN_SPEED,
        Math.round(speed / AppSettings.SPEED_STEP) * AppSettings.SPEED_STEP));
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
    this.data.forEach((_value: PlaybackPref, key: string) => {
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
