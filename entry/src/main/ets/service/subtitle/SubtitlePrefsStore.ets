import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { Limits } from '../../common/Constants';
import { SubtitlePreference } from './SubtitleTypes';

// Per-file subtitle/audio preferences keyed by "<sourceId>|<path>|<size>".
// Entries are kept in memory; callers invoke save() to persist atomically.
export class SubtitlePrefsStore {
  private path: string;
  private data: Map<string, SubtitlePreference> = new Map();

  constructor(path: string) {
    this.path = path;
  }

  load(): void {
    this.data.clear();
    if (this.path === '') {
      return;
    }
    const raw = AtomicJsonFile.read<Record<string, SubtitlePreference>>(this.path, {});
    for (const key of Object.keys(raw)) {
      const pref = raw[key];
      if (pref !== undefined && pref !== null) {
        this.data.set(key, pref);
      }
    }
    this.trim();
  }

  save(): void {
    if (this.path === '') {
      return;
    }
    const obj: Record<string, SubtitlePreference> = {};
    this.data.forEach((value: SubtitlePreference, key: string) => {
      obj[key] = value;
    });
    const dir = this.path.substring(0, this.path.lastIndexOf('/'));
    if (dir !== '') {
      AtomicJsonFile.ensureDir(dir);
    }
    AtomicJsonFile.write(this.path, obj);
  }

  get(sourceId: string, path: string, size: number): SubtitlePreference | undefined {
    return this.data.get(SubtitlePrefsStore.keyOf(sourceId, path, size));
  }

  put(sourceId: string, path: string, size: number, pref: SubtitlePreference): void {
    const updatedAt = pref.updatedAt > 0 ? pref.updatedAt : Date.now();
    const stored: SubtitlePreference = {
      subtitle: pref.subtitle,
      offsetMs: pref.offsetMs,
      audio: pref.audio,
      updatedAt: updatedAt
    };
    const key = SubtitlePrefsStore.keyOf(sourceId, path, size);
    this.data.delete(key);
    this.data.set(key, stored);
    this.trim();
  }

  remove(sourceId: string, path: string, size: number): void {
    this.data.delete(SubtitlePrefsStore.keyOf(sourceId, path, size));
  }

  private static keyOf(sourceId: string, path: string, size: number): string {
    return `${sourceId}|${path}|${size}`;
  }

  private trim(): void {
    while (this.data.size > Limits.SUBTITLE_PREFS_MAX_ENTRIES) {
      let oldestKey = '';
      let oldestAt = Number.MAX_SAFE_INTEGER;
      this.data.forEach((value: SubtitlePreference, key: string) => {
        if (value.updatedAt < oldestAt) {
          oldestAt = value.updatedAt;
          oldestKey = key;
        }
      });
      if (oldestKey === '') {
        return;
      }
      this.data.delete(oldestKey);
    }
  }
}
