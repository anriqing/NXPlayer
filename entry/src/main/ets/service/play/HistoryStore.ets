import { HistoryEntry } from '../../model/Types';
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { Limits } from '../../common/Constants';

// Playback history keyed by "<sourceId><NUL><path>". Unlike ProgressStore the
// key ignores the file size: history is a user-facing list, not a resume point,
// so a re-encoded file at the same path should update the existing row rather
// than create a second one. The backing file is rewritten atomically on save().
// NUL is built via fromCharCode so the source stays free of raw control bytes;
// it cannot occur in an ID or path.
export class HistoryStore {
  private static readonly SEP: string = String.fromCharCode(0);
  private data: Map<string, HistoryEntry> = new Map();
  private path: string;

  constructor(path: string) {
    this.path = path;
  }

  load(): void {
    const raw = AtomicJsonFile.read<Record<string, HistoryEntry>>(this.path, {});
    this.data.clear();
    for (const key of Object.keys(raw)) {
      this.data.set(key, raw[key]);
    }
    // An older build may have left more rows than the current cap allows.
    this.trim();
  }

  save(): void {
    const obj: Record<string, HistoryEntry> = {};
    this.data.forEach((value: HistoryEntry, key: string) => {
      obj[key] = value;
    });
    const dir = this.path.substring(0, this.path.lastIndexOf('/'));
    if (dir !== '') {
      AtomicJsonFile.ensureDir(dir);
    }
    AtomicJsonFile.write(this.path, obj);
  }

  // Newest first, matching what the history page renders.
  list(): HistoryEntry[] {
    const out: HistoryEntry[] = [];
    this.data.forEach((value: HistoryEntry) => {
      out.push(value);
    });
    out.sort((a: HistoryEntry, b: HistoryEntry) => b.updatedAt - a.updatedAt);
    return out;
  }

  // Upsert and keep only the newest HISTORY_MAX_ENTRIES rows.
  touch(entry: HistoryEntry): void {
    this.data.delete(HistoryStore.keyOf(entry.sourceId, entry.path));
    this.data.set(HistoryStore.keyOf(entry.sourceId, entry.path), entry);
    this.trim();
  }

  remove(sourceId: string, path: string): void {
    this.data.delete(HistoryStore.keyOf(sourceId, path));
  }

  clear(): void {
    this.data.clear();
  }

  renamePath(sourceId: string, oldPath: string, newPath: string, name: string): void {
    const oldKey = HistoryStore.keyOf(sourceId, oldPath);
    const entry = this.data.get(oldKey);
    if (entry === undefined) {
      return;
    }
    this.data.delete(oldKey);
    entry.path = newPath;
    entry.name = name;
    this.data.set(HistoryStore.keyOf(sourceId, newPath), entry);
    this.trim();
  }

  removeBySource(sourceId: string): void {
    const prefix = `${sourceId}${HistoryStore.SEP}`;
    const keys: string[] = [];
    this.data.forEach((_value: HistoryEntry, key: string) => {
      if (key.startsWith(prefix)) {
        keys.push(key);
      }
    });
    for (const key of keys) {
      this.data.delete(key);
    }
  }

  get(sourceId: string, path: string): HistoryEntry | undefined {
    return this.data.get(HistoryStore.keyOf(sourceId, path));
  }

  private trim(): void {
    if (this.data.size <= Limits.HISTORY_MAX_ENTRIES) {
      return;
    }
    const entries: HistoryEntry[] = [];
    this.data.forEach((value: HistoryEntry) => {
      entries.push(value);
    });
    entries.sort((a: HistoryEntry, b: HistoryEntry) => b.updatedAt - a.updatedAt);
    const keep: Set<string> = new Set<string>();
    for (let i = 0; i < Limits.HISTORY_MAX_ENTRIES; i++) {
      keep.add(HistoryStore.keyOf(entries[i].sourceId, entries[i].path));
    }
    const stale: string[] = [];
    this.data.forEach((_value: HistoryEntry, key: string) => {
      if (!keep.has(key)) {
        stale.push(key);
      }
    });
    for (const key of stale) {
      this.data.delete(key);
    }
  }

  private static keyOf(sourceId: string, path: string): string {
    return `${sourceId}${HistoryStore.SEP}${path}`;
  }
}
