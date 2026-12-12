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

  load(sourceId: string): RecentEntry[] {
    return AtomicJsonFile.read<RecentEntry[]>(`${this.dir}/${sourceId}.json`, []);
  }

  save(sourceId: string, entries: RecentEntry[]): void {
    AtomicJsonFile.ensureDir(this.dir);
    AtomicJsonFile.write(`${this.dir}/${sourceId}.json`, entries);
  }
}
