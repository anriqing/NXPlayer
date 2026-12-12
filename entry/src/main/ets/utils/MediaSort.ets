import { MediaItem } from '../model/Types';
import { naturalCompare } from './NaturalCompare';

export type SortMode = 'name' | 'mtime' | 'size';

export function filterMediaItems(items: MediaItem[], onlyPlayable: boolean): MediaItem[] {
  if (!onlyPlayable) {
    return items;
  }
  return items.filter((item: MediaItem) => item.isDir || item.playable);
}

// Folders always lead and stay name-sorted; the chosen mode only reorders files.
export function sortMediaItems(items: MediaItem[], mode: SortMode): MediaItem[] {
  const copy = items.slice();
  copy.sort((a: MediaItem, b: MediaItem) => {
    if (a.isDir !== b.isDir) {
      return a.isDir ? -1 : 1;
    }
    if (a.isDir) {
      return naturalCompare(a.name, b.name);
    }
    if (mode === 'mtime') {
      return (b.mtime ?? 0) - (a.mtime ?? 0);
    }
    if (mode === 'size') {
      return b.size - a.size;
    }
    return naturalCompare(a.name, b.name);
  });
  return copy;
}
