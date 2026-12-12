import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { QueueItem, QueueSnapshot } from './PlaybackQueue';

interface RawQueueItem {
  sourceId?: string;
  path?: string;
  name?: string;
  size?: number;
}

export interface QueueInput {
  items?: RawQueueItem[];
  index?: number;
}

// Persists the play queue to files/queue.json. Validation happens in normalize()
// so a partially written or hand-edited file cannot produce a broken queue.
export class QueueStore {
  static readonly MAX_ITEMS: number = 20000;
  private path: string;

  constructor(path: string) {
    this.path = path;
  }

  load(): QueueSnapshot {
    if (this.path === '') {
      return { items: [], index: -1 };
    }
    try {
      return QueueStore.normalize(AtomicJsonFile.read<QueueInput>(this.path, {}));
    } catch (e) {
      return { items: [], index: -1 };
    }
  }

  save(snapshot: QueueSnapshot): void {
    if (this.path === '') {
      return;
    }
    const dir = this.path.substring(0, this.path.lastIndexOf('/'));
    if (dir !== '') {
      AtomicJsonFile.ensureDir(dir);
    }
    AtomicJsonFile.write(this.path, snapshot);
  }

  static normalize(raw: QueueInput | undefined): QueueSnapshot {
    const items: QueueItem[] = [];
    const source: RawQueueItem[] = raw === undefined || raw.items === undefined ? [] : raw.items;
    for (const entry of source) {
      if (typeof entry.sourceId !== 'string' || typeof entry.path !== 'string' ||
        typeof entry.name !== 'string' || typeof entry.size !== 'number') {
        continue;
      }
      items.push({
        sourceId: entry.sourceId,
        path: entry.path,
        name: entry.name,
        size: entry.size
      });
      if (items.length >= QueueStore.MAX_ITEMS) {
        break;
      }
    }
    if (items.length === 0) {
      return { items: [], index: -1 };
    }
    const rawIndex = raw === undefined || raw.index === undefined ? 0 : raw.index;
    const index = rawIndex < 0 ? -1 : Math.min(items.length - 1, Math.floor(rawIndex));
    return { items: items, index: index };
  }
}
