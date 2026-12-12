import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { PinyinService, PinyinText } from '../../utils/PinyinService';
import { RecentEntry } from '../../model/Types';
import { mediaKey } from '../../common/MediaKeys';

export interface SearchTextEntry {
  pinyin: string;
  initials: string;
  updatedAt: number;
}

export class SearchToken {
  cancelled: boolean = false;

  cancel(): void {
    this.cancelled = true;
  }
}

// Persisted pinyin/initials cache for the search corpus. Building it is chunked
// so the first search does not block the UI thread for thousands of names.
export class SearchTextIndex {
  static readonly MAX_ENTRIES: number = 20000;
  private path: string;
  private data: Map<string, SearchTextEntry> = new Map();

  constructor(path: string) {
    this.path = path;
  }

  load(): void {
    this.data.clear();
    if (this.path === '') {
      return;
    }
    const raw = AtomicJsonFile.read<Record<string, SearchTextEntry>>(this.path, {});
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
    const obj: Record<string, SearchTextEntry> = {};
    this.data.forEach((value: SearchTextEntry, key: string) => {
      obj[key] = value;
    });
    AtomicJsonFile.write(this.path, obj);
  }

  get(sourceId: string, path: string): SearchTextEntry | undefined {
    return this.data.get(mediaKey(sourceId, path));
  }

  put(sourceId: string, path: string, text: PinyinText): void {
    const key = mediaKey(sourceId, path);
    this.data.delete(key);
    this.data.set(key, {
      pinyin: text.pinyin,
      initials: text.initials,
      updatedAt: Date.now()
    });
    this.trim();
  }

  map(): Map<string, PinyinText> {
    const out: Map<string, PinyinText> = new Map();
    this.data.forEach((value: SearchTextEntry, key: string) => {
      out.set(key, { pinyin: value.pinyin, initials: value.initials });
    });
    return out;
  }

  async ensure(entries: RecentEntry[], onProgress: (done: number, total: number) => void,
    token: SearchToken): Promise<void> {
    let done = 0;
    for (const entry of entries) {
      if (token.cancelled) {
        return;
      }
      if (this.get(entry.sourceId, entry.path) === undefined) {
        this.put(entry.sourceId, entry.path, PinyinService.transform(entry.name));
      }
      done += 1;
      if (done % 200 === 0) {
        onProgress(done, entries.length);
        await new Promise<void>((resolve) => setTimeout(resolve, 0));
      }
    }
    onProgress(entries.length, entries.length);
    this.save();
  }

  size(): number {
    return this.data.size;
  }

  private trim(): void {
    while (this.data.size > SearchTextIndex.MAX_ENTRIES) {
      const first = this.data.keys().next();
      if (first.done === true) {
        return;
      }
      this.data.delete(first.value);
    }
  }
}
