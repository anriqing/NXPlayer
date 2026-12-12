export interface QueueItem {
  sourceId: string;
  path: string;
  name: string;
  size: number;
}

export interface QueueSnapshot {
  items: QueueItem[];
  index: number;
}

// Shared play queue. The queue itself stays free of file I/O; QueueStore owns
// persistence and AppContext wires the change listener.
export class PlaybackQueue {
  private items: QueueItem[] = [];
  private index: number = -1;
  private listener: (() => void) | undefined = undefined;

  setChangeListener(listener: (() => void) | undefined): void {
    this.listener = listener;
  }

  private notify(): void {
    if (this.listener !== undefined) {
      this.listener();
    }
  }

  snapshot(): QueueSnapshot {
    return { items: this.items.slice(), index: this.index };
  }

  restore(snapshot: QueueSnapshot): void {
    this.items = snapshot.items.slice();
    if (this.items.length === 0) {
      this.index = -1;
      return;
    }
    this.index = Math.min(this.items.length - 1, Math.max(-1, snapshot.index));
  }

  set(items: QueueItem[], startIndex: number): void {
    this.items = items.slice();
    if (this.items.length === 0) {
      this.index = -1;
      this.notify();
      return;
    }
    this.index = Math.min(this.items.length - 1, Math.max(0, startIndex));
    this.notify();
  }

  current(): QueueItem | undefined {
    if (this.index < 0 || this.index >= this.items.length) {
      return undefined;
    }
    return this.items[this.index];
  }

  next(): QueueItem | undefined {
    if (this.index < 0 || this.index + 1 >= this.items.length) {
      return undefined;
    }
    this.index += 1;
    this.notify();
    return this.items[this.index];
  }

  previous(): QueueItem | undefined {
    if (this.index <= 0 || this.index >= this.items.length) {
      return undefined;
    }
    this.index -= 1;
    this.notify();
    return this.items[this.index];
  }

  hasNext(): boolean {
    return this.index >= 0 && this.index + 1 < this.items.length;
  }

  hasPrevious(): boolean {
    return this.index > 0;
  }

  list(): QueueItem[] {
    return this.items.slice();
  }

  currentIndex(): number {
    return this.index;
  }

  jump(index: number): QueueItem | undefined {
    if (index < 0 || index >= this.items.length) {
      return undefined;
    }
    this.index = index;
    this.notify();
    return this.items[index];
  }

  remove(index: number): void {
    if (index < 0 || index >= this.items.length) {
      return;
    }
    this.items.splice(index, 1);
    if (this.items.length === 0) {
      this.index = -1;
      this.notify();
      return;
    }
    if (this.index > index) {
      this.index -= 1;
    }
    if (this.index >= this.items.length) {
      this.index = this.items.length - 1;
    }
    this.notify();
  }

  move(from: number, to: number): void {
    if (from < 0 || from >= this.items.length || to < 0 || to >= this.items.length ||
      from === to) {
      return;
    }
    const current = this.current();
    const item = this.items[from];
    this.items.splice(from, 1);
    this.items.splice(to, 0, item);
    if (current !== undefined) {
      this.index = this.items.findIndex((i: QueueItem) =>
      i.sourceId === current.sourceId && i.path === current.path);
    }
    this.notify();
  }

  insert(item: QueueItem, index: number = -1): void {
    const at = index < 0 || index > this.items.length ? this.items.length : index;
    this.items.splice(at, 0, item);
    if (this.index < 0) {
      this.index = at;
    } else if (at <= this.index) {
      this.index += 1;
    }
    this.notify();
  }

  removeBySource(sourceId: string): void {
    const current = this.current();
    this.items = this.items.filter((i: QueueItem) => i.sourceId !== sourceId);
    this.reindexAfterFilter(current);
  }

  removePath(sourceId: string, path: string): void {
    const current = this.current();
    this.items = this.items.filter((i: QueueItem) =>
    !(i.sourceId === sourceId && i.path === path));
    this.reindexAfterFilter(current);
  }

  renamePath(sourceId: string, oldPath: string, newPath: string, name: string): void {
    for (const item of this.items) {
      if (item.sourceId === sourceId && item.path === oldPath) {
        item.path = newPath;
        item.name = name;
      }
    }
    this.notify();
  }

  clear(): void {
    this.items = [];
    this.index = -1;
    this.notify();
  }

  private reindexAfterFilter(current: QueueItem | undefined): void {
    if (this.items.length === 0) {
      this.index = -1;
      this.notify();
      return;
    }
    if (current === undefined) {
      this.index = Math.min(this.index, this.items.length - 1);
    } else {
      this.index = this.items.findIndex((i: QueueItem) =>
      i.sourceId === current.sourceId && i.path === current.path);
      if (this.index < 0) {
        this.index = Math.min(this.items.length - 1, this.index === -1 ? 0 : this.index);
      }
    }
    this.notify();
  }
}
