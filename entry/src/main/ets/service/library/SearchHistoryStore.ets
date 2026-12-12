import { AtomicJsonFile } from '../../utils/AtomicJsonFile';

export interface SearchHistoryEntry {
  query: string;
  searchedAt: number;
}

export class SearchHistoryStore {
  static readonly MAX_ENTRIES: number = 20;
  private path: string;
  private data: SearchHistoryEntry[] = [];

  constructor(path: string) {
    this.path = path;
  }

  load(): void {
    this.data = AtomicJsonFile.read<SearchHistoryEntry[]>(this.path, []);
  }

  save(): void {
    if (this.path === '') {
      return;
    }
    const dir = this.path.substring(0, this.path.lastIndexOf('/'));
    if (dir !== '') {
      AtomicJsonFile.ensureDir(dir);
    }
    AtomicJsonFile.write(this.path, this.data);
  }

  list(): SearchHistoryEntry[] {
    return this.data.slice();
  }

  add(query: string): void {
    const text = query.trim();
    if (text === '') {
      return;
    }
    this.data = this.data.filter((entry: SearchHistoryEntry) => entry.query !== text);
    this.data.unshift({ query: text, searchedAt: Date.now() });
    this.data = this.data.slice(0, SearchHistoryStore.MAX_ENTRIES);
  }

  remove(query: string): void {
    this.data = this.data.filter((entry: SearchHistoryEntry) => entry.query !== query);
  }

  clear(): void {
    this.data = [];
  }
}
