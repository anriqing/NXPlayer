import { RecentEntry, Source } from '../../model/Types';
import { RecentIndexStore } from './RecentIndexStore';
import { matchEntries, SearchHit, SearchOptions } from '../../utils/SearchMatch';

// Reads every enabled source's recent index and delegates matching to the pure
// SearchMatch module. Indexes are the same all-file corpus the Recent page
// builds, so a source must have completed a scan to appear in results.
export class SearchService {
  private store: RecentIndexStore = new RecentIndexStore('');

  configure(store: RecentIndexStore): void {
    this.store = store;
  }

  search(query: string, sources: Source[], options: SearchOptions): SearchHit[] {
    if (query.trim() === '') {
      return [];
    }
    const all: RecentEntry[] = [];
    for (const source of sources) {
      if (!source.enabled || !source.baselineDone) {
        continue;
      }
      const loaded = this.store.load(source.id);
      if (loaded.corrupted) {
        continue;
      }
      for (const entry of loaded.entries) {
        all.push(entry);
      }
    }
    return matchEntries(all, query, options);
  }

  unscanned(sources: Source[]): Source[] {
    return sources.filter((source: Source) => source.enabled && !source.baselineDone);
  }
}
