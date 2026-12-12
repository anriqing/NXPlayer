export interface RangeReader {
  read(offset: number, length: number): Promise<ArrayBuffer>;
}

export function alignWindows(offset: number, length: number, windowSize: number, fileSize: number): number[] {
  const starts: number[] = [];
  let pos = offset;
  const stop = Math.min(offset + length, fileSize);
  while (pos < stop) {
    const winStart = Math.floor(pos / windowSize) * windowSize;
    if (!starts.includes(winStart)) {
      starts.push(winStart);
    }
    pos = winStart + windowSize;
  }
  return starts;
}

export class WindowCache {
  private windows: Map<number, ArrayBuffer> = new Map();
  private hits: number = 0;
  private reader: RangeReader;
  private fileSize: number;
  private windowSize: number;

  constructor(reader: RangeReader, fileSize: number, windowSize: number) {
    this.reader = reader;
    this.fileSize = fileSize;
    this.windowSize = windowSize;
  }

  hitCount(): number {
    return this.hits;
  }

  private async windowAt(start: number): Promise<ArrayBuffer> {
    const cached = this.windows.get(start);
    if (cached !== undefined) {
      this.hits++;
      return cached;
    }
    const length = Math.min(this.windowSize, this.fileSize - start);
    const data = await this.reader.read(start, length);
    this.windows.set(start, data);
    while (this.windows.size > 2) {
      const first = this.windows.keys().next();
      if (first.done === true) {
        break;
      }
      this.windows.delete(first.value);
    }
    return data;
  }

  async read(offset: number, length: number): Promise<ArrayBuffer> {
    const out = new Uint8Array(length);
    let written = 0;
    let pos = offset;
    while (written < length) {
      const winStart = Math.floor(pos / this.windowSize) * this.windowSize;
      const win = new Uint8Array(await this.windowAt(winStart));
      const inWin = pos - winStart;
      const n = Math.min(length - written, win.length - inWin);
      out.set(win.subarray(inWin, inWin + n), written);
      written += n;
      pos += n;
    }
    return out.buffer;
  }
}
