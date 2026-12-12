export interface QueueItem {
  sourceId: string;
  path: string;
  name: string;
  size: number;
}

// In-memory play queue shared by list pages and the player. No persistence:
// after a restart the user starts from a list again.
export class PlaybackQueue {
  private items: QueueItem[] = [];
  private index: number = -1;

  set(items: QueueItem[], startIndex: number): void {
    this.items = items.slice();
    if (this.items.length === 0) {
      this.index = -1;
      return;
    }
    this.index = Math.min(this.items.length - 1, Math.max(0, startIndex));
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
    return this.items[this.index];
  }

  hasNext(): boolean {
    return this.index >= 0 && this.index + 1 < this.items.length;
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
    return this.items[index];
  }

  remove(index: number): void {
    if (index < 0 || index >= this.items.length) {
      return;
    }
    this.items.splice(index, 1);
    if (this.items.length === 0) {
      this.index = -1;
      return;
    }
    if (this.index > index) {
      this.index -= 1;
    }
    if (this.index >= this.items.length) {
      this.index = this.items.length - 1;
    }
  }

  clear(): void {
    this.items = [];
    this.index = -1;
  }
}
