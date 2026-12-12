import { RecentEntry } from '../../model/Types';

export interface FolderCoverRef {
  path: string;
  name: string;
}

interface Choice {
  ref: FolderCoverRef;
  landscape: boolean;
}

// Maps a folder to one of the videos inside it, using the scan index that the
// search and recent pages already read. No extra directory listing happens on
// the SMB side; folders outside the scanned corpus simply have no cover.
// A landscape video is preferred because the tile is 16:9: a vertical frame
// would only show as two black bars.
export class FolderCovers {
  private map: Map<string, Choice> = new Map();

  build(entries: RecentEntry[], isLandscape: (entry: RecentEntry) => boolean): void {
    this.map.clear();
    for (const entry of entries) {
      const cut = Math.max(entry.path.lastIndexOf('/'), entry.path.lastIndexOf('\\'));
      if (cut <= 0) {
        continue;
      }
      const key = `${entry.sourceId}${String.fromCharCode(0)}${entry.path.substring(0, cut)}`;
      const landscape = isLandscape(entry);
      const current = this.map.get(key);
      if (current === undefined ||
        (landscape && !current.landscape) ||
        (landscape === current.landscape && entry.path < current.ref.path)) {
        this.map.set(key, { ref: { path: entry.path, name: entry.name }, landscape: landscape });
      }
    }
  }

  get(sourceId: string, folderPath: string): FolderCoverRef | undefined {
    const choice = this.map.get(`${sourceId}${String.fromCharCode(0)}${folderPath}`);
    return choice === undefined ? undefined : choice.ref;
  }
}

export const folderCovers: FolderCovers = new FolderCovers();
