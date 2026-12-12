import { RecentEntry, Source } from '../../model/Types';
import { RecentIndexStore } from './RecentIndexStore';
import { matchEntries, SearchHit, SearchOptions } from '../../utils/SearchMatch';
import { PinyinText } from '../../utils/PinyinService';

// Reads every enabled source's recent index and delegates matching to the pure
// SearchMatch module. Indexes are the same all-file corpus the Recent page
// builds, so a source must have completed a scan to appear in results.
export class SearchService {
  private store: RecentIndexStore = new RecentIndexStore('');

  configure(store: RecentIndexStore): void {
    this.store = store;
  }

  collect(sources: Source[]): RecentEntry[] {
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
    return all;
  }

  search(query: string, sources: Source[], options: SearchOptions,
    text?: Map<string, PinyinText>): SearchHit[] {
    if (query.trim() === '' && options.filters === undefined) {
      return [];
    }
    return matchEntries(this.collect(sources), query, options, text);
  }

  unscanned(sources: Source[]): Source[] {
    return sources.filter((source: Source) => source.enabled && !source.baselineDone);
  }
}
