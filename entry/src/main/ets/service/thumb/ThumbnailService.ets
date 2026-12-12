import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { MediaSource, PlaybackTarget } from '../media/MediaSource';
import { FrameExtractor } from '../media/FrameExtractor';
import { MediaItem } from '../../model/Types';
import { Limits, Paths } from '../../common/Constants';
import { sha1Hex } from '../../utils/Hash';

interface QueueItem {
  source: MediaSource;
  item: MediaItem;
  hash: string;
  path: string;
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
  // hash -> callbacks waiting for that thumbnail. One entry means at most one
  // queued job per unique file, however often a card is re-created by a list
  // toggle or refresh.
  private pending: Map<string, Array<(path: string) => void>> = new Map();
  private running: boolean = false;
  private playerPlaying: boolean = false;
  // Where the automatic cover frame is taken from, in seconds. Configurable via
  // AppSettings; manual covers and the picker use their own positions.
  private defaultFrameSeconds: number = 10;

  configure(cacheDir: string): void {
    this.cacheDir = cacheDir;
  }

  setDefaultFrameSeconds(seconds: number): void {
    this.defaultFrameSeconds = seconds;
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
    const dir = this.dir();
    if (dir === '') {
      return;
    }
    const hash = await sha1Hex(this.keyOf(item));
    const path = `${dir}/${hash}.jpg`;
    if (fs.accessSync(path)) {
      onReady(fileUri.getUriFromPath(path));
      return;
    }
    // Coalesce every waiter for this file into the single queued job.
    const waiting = this.pending.get(hash);
    if (waiting !== undefined) {
      waiting.push(onReady);
      return;
    }
    this.pending.set(hash, [onReady]);
    this.queue.push({ source: source, item: item, hash: hash, path: path });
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
        let uri = '';
        try {
          uri = await this.generate(job);
        } catch (e) {
          // One bad file must not stall the queue; the next card still loads.
          console.warn(`生成缩略图失败: ${(e as Error).message}`);
        }
        this.resolve(job.hash, uri);
      }
      await this.enforceCacheCap();
    } finally {
      this.running = false;
      // A request can arrive while the cap check above is awaiting; make sure
      // the job it queued still gets picked up.
      if (this.queue.length > 0) {
        this.pump().catch((err: Error) => {
          console.warn(`缩略图队列恢复失败: ${err.message}`);
        });
      }
    }
  }

  // Fans the result out to every card waiting on this file and forgets the
  // key. On failure uri is empty, so cards simply keep their placeholder.
  private resolve(hash: string, uri: string): void {
    const waiting = this.pending.get(hash);
    if (waiting === undefined) {
      return;
    }
    this.pending.delete(hash);
    for (const callback of waiting) {
      try {
        callback(uri);
      } catch (e) {
        console.warn(`缩略图回调失败: ${(e as Error).message}`);
      }
    }
  }

  // Called once the queue drains so a long browsing session cannot grow the
  // cache past the configured ceiling.
  private async enforceCacheCap(): Promise<void> {
    try {
      if (await this.cacheSize() > Limits.THUMB_CACHE_MAX_BYTES) {
        await this.cleanup(Limits.THUMB_CACHE_MAX_BYTES);
      }
    } catch (e) {
      console.warn(`清理缩略图缓存失败: ${(e as Error).message}`);
    }
  }

  // Frame position for the automatic cover: the configured second, kept at
  // least one second before the end so the decoder never lands past EOF.
  private defaultPosition(durationMs: number): number {
    if (durationMs > 0) {
      return Math.min(this.defaultFrameSeconds * 1000, Math.max(0, durationMs - 1000));
    }
    return this.defaultFrameSeconds * 1000;
  }

  private frameAt(target: PlaybackTarget, positionMs: number): Promise<image.PixelMap> {
    return FrameExtractor.frame(target, positionMs, Limits.THUMB_WIDTH, Limits.THUMB_HEIGHT);
  }

  // The configured position can be undecodable (short/odd files), so fall back
  // to the head then to ~1s, logging each failed attempt. Only after all three
  // fail does the error propagate to pump(), which keeps the placeholder.
  private async extractWithFallback(target: PlaybackTarget, positionMs: number,
    durationMs: number): Promise<image.PixelMap> {
    try {
      return await this.frameAt(target, positionMs);
    } catch (e) {
      console.warn(`生成缩略图取帧失败（${positionMs}ms）: ${(e as Error).message}`);
    }
    try {
      return await this.frameAt(target, 0);
    } catch (e) {
      console.warn(`生成缩略图取帧失败（0ms）: ${(e as Error).message}`);
    }
    const end = Math.min(1000, Math.max(0, durationMs - 1));
    try {
      return await this.frameAt(target, end);
    } catch (e) {
      console.warn(`生成缩略图取帧失败（${end}ms）: ${(e as Error).message}`);
      throw e as Error;
    }
  }

  // HarmonyOS throws "File exists" from mkdirSync when the directory already
  // exists (e.g. after Settings cleared the files but left the dir behind), so
  // only create it when missing and treat a lost race as success.
  private ensureDir(): void {
    const dir = this.dir();
    if (dir === '' || fs.accessSync(dir)) {
      return;
    }
    try {
      fs.mkdirSync(dir, true);
    } catch (e) {
      // Another write may have created it between the check and the mkdir.
      if (!fs.accessSync(dir)) {
        throw e as Error;
      }
    }
  }

  private async generate(job: QueueItem): Promise<string> {
    const target = await job.source.openForFrame(job.item.path);
    let pixelMap: image.PixelMap | undefined = undefined;
    try {
      const duration = await FrameExtractor.duration(target);
      const position = this.defaultPosition(duration);
      pixelMap = await this.extractWithFallback(target, position, duration);
      const packer = image.createImagePacker();
      let data: ArrayBuffer;
      try {
        data = await packer.packing(pixelMap, { format: 'image/jpeg', quality: 80 });
      } finally {
        packer.release();
      }
      this.ensureDir();
      const path = job.path;
      // Unique temp name per job: a fixed `${path}.tmp` can survive a crash and
      // then make every later write fail with "File exists". The suffix keeps
      // the ".tmp" ending so cleanup/cacheSize still treat it as scratch.
      const tmp = `${path}.${Date.now()}.${Math.floor(Math.random() * 1000000)}.tmp`;
      // Write to a temp file and rename so a crash mid-write cannot leave a
      // truncated JPEG under the final cache key.
      const fd = fs.openSync(tmp, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC).fd;
      try {
        fs.writeSync(fd, data);
      } finally {
        fs.closeSync(fd);
      }
      // Some platforms refuse rename onto an existing target; drop it first so
      // the temp file can take its place. The temp+rename write stays atomic
      // for the reader: the final key is absent only for an instant.
      if (fs.accessSync(path)) {
        try {
          fs.unlinkSync(path);
        } catch (e) {
          // Best effort; rename below reports the real failure if any.
        }
      }
      fs.renameSync(tmp, path);
      return fileUri.getUriFromPath(path);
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
      // Half-written temp files are not usable thumbnails; do not count them.
      if (name.endsWith('.tmp')) {
        continue;
      }
      try {
        total += fs.statSync(`${dir}/${name}`).size;
      } catch (e) {
        // A file may disappear between listing and stat; skip it.
      }
    }
    return total;
  }

  // Deletes least-recently-modified thumbnails until the cache fits maxBytes,
  // and drops any leftover temp file from an interrupted write. Best-effort:
  // listing/unlinking can fail (locked or vanished dir) and must never throw to
  // the caller, which still treats the cache as cleared and retries later.
  async cleanup(maxBytes: number): Promise<void> {
    const dir = this.dir();
    if (dir === '') {
      return;
    }
    try {
      if (!fs.accessSync(dir)) {
        return;
      }
      const files: CachedThumb[] = [];
      for (const name of fs.listFileSync(dir)) {
        const p = `${dir}/${name}`;
        if (name.endsWith('.tmp')) {
          try {
            fs.unlinkSync(p);
          } catch (e) {
            // Best effort; the next cleanup retries.
          }
          continue;
        }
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
    } catch (e) {
      console.warn(`清理缩略图缓存失败: ${(e as Error).message}`);
    }
  }
}
