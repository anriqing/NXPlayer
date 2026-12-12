import { fileIo as fs } from '@kit.CoreFileKit';
import { RecentEntry } from '../../model/Types';
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';

// One JSON file per source under files/recent. Kept in a separate module from
// RecentAddedIndex so the pure merge/group logic stays free of file I/O (the
// local unit test bundle imports that module).
export class RecentIndexStore {
  private dir: string;

  constructor(dir: string) {
    this.dir = dir;
  }

  // A corrupt index is renamed to <file>.bak (not overwritten) and treated as
  // empty, so the source's baseline metadata survives and one bad write cannot
  // brick the timeline. The next scan rebuilds the index from scratch.
  load(sourceId: string): RecentEntry[] {
    const path = `${this.dir}/${sourceId}.json`;
    try {
      if (!fs.accessSync(path)) {
        return [];
      }
      const parsed = JSON.parse(fs.readTextSync(path)) as RecentEntry[];
      if (!Array.isArray(parsed)) {
        throw new Error('recent index is not an array');
      }
      return parsed;
    } catch (e) {
      try {
        fs.renameSync(path, `${path}.bak`);
      } catch (e2) {
        // The file may have vanished between read and rename; nothing to keep.
      }
      return [];
    }
  }

  save(sourceId: string, entries: RecentEntry[]): void {
    AtomicJsonFile.ensureDir(this.dir);
    AtomicJsonFile.write(`${this.dir}/${sourceId}.json`, entries);
  }

  // Deletes a source's index when the source itself is removed. A missing file
  // is not an error.
  remove(sourceId: string): void {
    const path = `${this.dir}/${sourceId}.json`;
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (e) {
      // Best effort; the source is gone either way.
    }
  }
}
