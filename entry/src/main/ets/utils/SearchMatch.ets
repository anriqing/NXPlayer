import { RecentEntry } from '../model/Types';
import { FileType } from './FileType';

export interface SearchHit {
  sourceId: string;
  path: string;
  name: string;
  size: number;
  mtime: number;
  durationMs: number;
  playable: boolean;
}

export interface SearchOptions {
  onlyPlayable: boolean;
  limit: number;
}

export function matchEntries(entries: RecentEntry[], query: string, options: SearchOptions): SearchHit[] {
  const tokens = query.trim().toLowerCase().split(/\s+/).filter((t: string) => t !== '');
  const hits: SearchHit[] = [];
  for (const entry of entries) {
    if (entry.missing === true || entry.hidden === true) {
      continue;
    }
    const name = entry.name.toLowerCase();
    const path = entry.path.toLowerCase();
    let matched = true;
    for (const token of tokens) {
      if (!name.includes(token) && !path.includes(token)) {
        matched = false;
        break;
      }
    }
    if (!matched) {
      continue;
    }
    const playable = FileType.isPlayable(entry.name);
    if (options.onlyPlayable && !playable) {
      continue;
    }
    hits.push({
      sourceId: entry.sourceId,
      path: entry.path,
      name: entry.name,
      size: entry.size,
      mtime: entry.modified ?? entry.firstSeen,
      durationMs: entry.durationMs ?? 0,
      playable: playable
    });
  }
  hits.sort((a: SearchHit, b: SearchHit) => b.mtime - a.mtime);
  return hits.slice(0, options.limit);
}
