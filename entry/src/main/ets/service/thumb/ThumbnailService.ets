import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { MediaSource } from '../media/MediaSource';
import { FrameExtractor } from '../media/FrameExtractor';
import { MediaItem } from '../../model/Types';
import { Limits, Paths } from '../../common/Constants';
import { sha1Hex } from '../../utils/Hash';

interface QueueItem {
  source: MediaSource;
  item: MediaItem;
  onReady: (path: string) => void;
}

interface CachedThumb {
  path: string;
  size: number;
  mtime: number;
}

// Serial thumbnail pipeline backed by a JPEG disk cache. Only cards that are
// actually on screen call request(), so generation follows scrolling instead of
// trying to fill the whole library up front. Intentionally does not import
// AppContext: AppContext constructs this service, and configure() hands it the
// cache directory instead (avoids an import cycle).
export class ThumbnailService {
  private cacheDir: string = '';
  private queue: QueueItem[] = [];
  private running: boolean = false;
  private playerPlaying: boolean = false;

  configure(cacheDir: string): void {
    this.cacheDir = cacheDir;
  }

  // Thumbnails are expensive to decode/extract, so the queue pauses briefly
  // between jobs while playback is active to avoid stuttering video.
  setPlayerPlaying(value: boolean): void {
    this.playerPlaying = value;
  }

  private dir(): string {
    if (this.cacheDir === '') {
      return '';
    }
    return `${this.cacheDir}/${Paths.THUMB_DIR}`;
  }

  private keyOf(item: MediaItem): string {
    return `${item.sourceId}\u0000${item.path}`;
  }

  async thumbPath(key: string): Promise<string> {
    const dir = this.dir();
    if (dir === '') {
      return '';
    }
    const name = await sha1Hex(key);
    return `${dir}/${name}.jpg`;
  }

  async request(source: MediaSource, item: MediaItem, onReady: (path: string) => void): Promise<void> {
    if (this.dir() === '') {
      return;
    }
    const path = await this.thumbPath(this.keyOf(item));
    if (fs.accessSync(path)) {
      onReady(fileUri.getUriFromPath(path));
      return;
    }
    this.queue.push({ source: source, item: item, onReady: onReady });
    await this.pump();
  }

  // Single-consumer loop: ThumbnailService never runs two extractions at once,
  // which keeps CPU/IO bounded while the grid scrolls.
  private async pump(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    try {
      while (this.queue.length > 0) {
        const job = this.queue.shift();
        if (job === undefined) {
          break;
        }
        if (this.playerPlaying) {
          await new Promise<void>((resolve) => setTimeout(() => resolve(), 200));
        }
        try {
          await this.generate(job);
        } catch (e) {
          // One bad file must not stall the queue; the next card still loads.
          console.warn(`生成缩略图失败: ${(e as Error).message}`);
        }
      }
    } finally {
      this.running = false;
    }
  }

  private async generate(job: QueueItem): Promise<void> {
    const target = await job.source.openForFrame(job.item.path);
    let pixelMap: image.PixelMap | undefined = undefined;
    try {
      const duration = await FrameExtractor.duration(target);
      const position = FrameExtractor.defaultPosition(duration);
      pixelMap = await FrameExtractor.frame(target, position, Limits.THUMB_WIDTH, Limits.THUMB_HEIGHT);
      const packer = image.createImagePacker();
      let data: ArrayBuffer;
      try {
        data = await packer.packing(pixelMap, { format: 'image/jpeg', quality: 80 });
      } finally {
        packer.release();
      }
      const dir = this.dir();
      fs.mkdirSync(dir, true);
      const path = await this.thumbPath(this.keyOf(job.item));
      const tmp = `${path}.tmp`;
      // Write to a temp file and rename so a crash mid-write cannot leave a
      // truncated JPEG under the final cache key.
      const fd = fs.openSync(tmp, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC).fd;
      try {
        fs.writeSync(fd, data);
      } finally {
        fs.closeSync(fd);
      }
      fs.renameSync(tmp, path);
      job.onReady(fileUri.getUriFromPath(path));
    } finally {
      if (pixelMap !== undefined) {
        try {
          await pixelMap.release();
        } catch (e) {
          // Best effort; a failed release must not break the job flow.
        }
      }
      await job.source.releaseFrame(target);
    }
  }

  async cacheSize(): Promise<number> {
    const dir = this.dir();
    if (dir === '' || !fs.accessSync(dir)) {
      return 0;
    }
    let total = 0;
    for (const name of fs.listFileSync(dir)) {
      try {
        total += fs.statSync(`${dir}/${name}`).size;
      } catch (e) {
        // A file may disappear between listing and stat; skip it.
      }
    }
    return total;
  }

  // Deletes least-recently-modified thumbnails until the cache fits maxBytes.
  async cleanup(maxBytes: number): Promise<void> {
    const dir = this.dir();
    if (dir === '' || !fs.accessSync(dir)) {
      return;
    }
    const files: CachedThumb[] = [];
    for (const name of fs.listFileSync(dir)) {
      const p = `${dir}/${name}`;
      try {
        const st = fs.statSync(p);
        files.push({ path: p, size: st.size, mtime: st.mtime });
      } catch (e) {
        // Ignore entries that vanished or are not stat-able.
      }
    }
    files.sort((a, b) => a.mtime - b.mtime);
    let total = 0;
    for (const f of files) {
      total += f.size;
    }
    for (const f of files) {
      if (total <= maxBytes) {
        break;
      }
      try {
        fs.unlinkSync(f.path);
        total -= f.size;
      } catch (e) {
        // Keep the estimate conservative if a delete fails.
      }
    }
  }
}
