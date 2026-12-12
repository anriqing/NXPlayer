import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { MediaSource } from '../media/MediaSource';
import { MediaItem } from '../../model/Types';
import { FrameExtractor } from '../media/FrameExtractor';
import { Limits, Paths } from '../../common/Constants';
import { planFor, timeForIndex, PreviewPlan } from '../../utils/PreviewPlan';
import { sha1Hex } from '../../utils/Hash';

interface PreviewToken {
  cancelled: boolean;
}

interface PreviewJob {
  source: MediaSource;
  item: MediaItem;
  dir: string;
  plan: PreviewPlan;
  durationMs: number;
  token: PreviewToken;
  onFrame: (index: number, uri: string) => void;
}

export interface PreviewSession {
  count: number;
  intervalMs: number;
  cancel(): void;
}

class PreviewSessionImpl implements PreviewSession {
  count: number;
  intervalMs: number;
  private token: PreviewToken;

  constructor(count: number, intervalMs: number, token: PreviewToken) {
    this.count = count;
    this.intervalMs = intervalMs;
    this.token = token;
  }

  cancel(): void {
    this.token.cancelled = true;
  }
}

// Generates a fixed-size preview strip per video into cache/previews/<hash>.
// Generation is serial and yields while playback is active so it never competes
// with the SMB stream; the player can cancel at any time and keep partial files.
export class PreviewStripService {
  private cacheDir: string = '';
  private playerPlaying: boolean = false;
  private queue: PreviewJob[] = [];
  private running: boolean = false;
  private activeToken: PreviewToken = { cancelled: true };

  configure(cacheDir: string): void {
    this.cacheDir = cacheDir;
  }

  setPlayerPlaying(value: boolean): void {
    this.playerPlaying = value;
  }

  async start(source: MediaSource, item: MediaItem, durationMs: number,
    onFrame: (index: number, uri: string) => void): Promise<PreviewSession> {
    this.activeToken.cancelled = true;
    const token: PreviewToken = { cancelled: false };
    this.activeToken = token;
    const plan = planFor(durationMs);
    if (plan.count === 0 || this.cacheDir === '') {
      return new PreviewSessionImpl(plan.count, plan.intervalMs, token);
    }
    const hash = await sha1Hex(`v1|${item.sourceId}${String.fromCharCode(0)}${item.path}` +
      `${String.fromCharCode(0)}${item.size}`);
    const dir = `${this.cacheDir}/${Paths.PREVIEW_DIR}/${hash}`;
    this.ensureDir(dir);
    const missing = this.loadExisting(dir, plan, onFrame);
    if (missing) {
      const job: PreviewJob = {
        source: source,
        item: item,
        dir: dir,
        plan: plan,
        durationMs: durationMs,
        token: token,
        onFrame: onFrame
      };
      this.queue.push(job);
      this.pump().catch((e: Error) => {
        console.warn(`预览队列失败: ${e.message}`);
      });
    }
    return new PreviewSessionImpl(plan.count, plan.intervalMs, token);
  }

  private framePath(dir: string, index: number): string {
    return `${dir}/${index}.jpg`;
  }

  private loadExisting(dir: string, plan: PreviewPlan,
    onFrame: (index: number, uri: string) => void): boolean {
    let missing = false;
    for (let i = 0; i < plan.count; i++) {
      const path = this.framePath(dir, i);
      if (fs.accessSync(path)) {
        onFrame(i, fileUri.getUriFromPath(path));
      } else {
        missing = true;
      }
    }
    return missing;
  }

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
        if (job.token.cancelled) {
          continue;
        }
        await this.generate(job);
      }
    } finally {
      this.running = false;
      if (this.queue.length > 0) {
        this.pump().catch(() => {
        });
      }
    }
  }

  private async generate(job: PreviewJob): Promise<void> {
    const pending: number[] = [];
    for (let i = 0; i < job.plan.count; i++) {
      if (!fs.accessSync(this.framePath(job.dir, i))) {
        pending.push(i);
      }
    }
    if (pending.length === 0) {
      return;
    }
    const target = await job.source.openForFrame(job.item.path);
    let failures = 0;
    try {
      for (const index of pending) {
        if (job.token.cancelled) {
          return;
        }
        if (this.playerPlaying) {
          await new Promise<void>((resolve) => setTimeout(() => resolve(), 200));
        }
        try {
          const pixelMap = await FrameExtractor.frame(target, timeForIndex(index, job.plan),
            Limits.PREVIEW_WIDTH, Limits.PREVIEW_HEIGHT);
          if (job.token.cancelled) {
            // The session ended while this frame was being decoded; never notify
            // the player with a frame from a previous file.
            await pixelMap.release();
            return;
          }
          try {
            await this.writeJpeg(pixelMap, this.framePath(job.dir, index));
            job.onFrame(index, fileUri.getUriFromPath(this.framePath(job.dir, index)));
            failures = 0;
          } finally {
            await pixelMap.release();
          }
        } catch (e) {
          failures += 1;
          console.warn(`生成预览帧失败(${index}): ${(e as Error).message}`);
          if (failures >= 3) {
            return;
          }
        }
      }
    } finally {
      try {
        await job.source.releaseFrame(target);
      } catch (e) {
        console.warn(`释放预览流失败: ${(e as Error).message}`);
      }
      this.enforceCap().catch(() => {
      });
    }
  }

  private async writeJpeg(pixelMap: image.PixelMap, path: string): Promise<void> {
    const packer = image.createImagePacker();
    try {
      const data = await packer.packing(pixelMap,
        { format: 'image/jpeg', quality: Limits.PREVIEW_QUALITY });
      const tmp = `${path}.${Date.now()}.tmp`;
      const fd = fs.openSync(tmp, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC).fd;
      try {
        fs.writeSync(fd, data);
      } finally {
        fs.closeSync(fd);
      }
      if (fs.accessSync(path)) {
        try {
          fs.unlinkSync(path);
        } catch (e) {
          // Best effort; rename below reports the real failure if any.
        }
      }
      fs.renameSync(tmp, path);
    } finally {
      packer.release();
    }
  }

  private ensureDir(dir: string): void {
    if (dir === '' || fs.accessSync(dir)) {
      return;
    }
    try {
      fs.mkdirSync(dir, true);
    } catch (e) {
      // Another write may have created it, or the cache is not writable. The
      // preview feature degrades silently in that case.
    }
  }

  async cacheSize(): Promise<number> {
    const root = `${this.cacheDir}/${Paths.PREVIEW_DIR}`;
    if (this.cacheDir === '' || !fs.accessSync(root)) {
      return 0;
    }
    let total = 0;
    for (const name of fs.listFileSync(root)) {
      const dir = `${root}/${name}`;
      if (!fs.accessSync(dir)) {
        continue;
      }
      try {
        for (const file of fs.listFileSync(dir)) {
          if (file.endsWith('.tmp')) {
            continue;
          }
          try {
            total += fs.statSync(`${dir}/${file}`).size;
          } catch (e) {
            // Skip entries that vanish between listing and stat.
          }
        }
      } catch (e) {
        // A vanished directory costs its files from the count only.
      }
    }
    return total;
  }

  async cleanup(maxBytes: number): Promise<void> {
    const root = `${this.cacheDir}/${Paths.PREVIEW_DIR}`;
    if (this.cacheDir === '' || !fs.accessSync(root)) {
      return;
    }
    this.activeToken.cancelled = true;
    this.queue = [];
    const paths: string[] = [];
    const sizes: number[] = [];
    const mtimes: number[] = [];
    for (const name of fs.listFileSync(root)) {
      const dir = `${root}/${name}`;
      try {
        for (const file of fs.listFileSync(dir)) {
          const path = `${dir}/${file}`;
          try {
            const st = fs.statSync(path);
            paths.push(path);
            sizes.push(st.size);
            mtimes.push(st.mtime);
          } catch (e) {
            // Ignore vanished entries.
          }
        }
      } catch (e) {
        // Ignore unreadable directories.
      }
    }
    const order: number[] = [];
    for (let i = 0; i < paths.length; i++) {
      order.push(i);
    }
    order.sort((a: number, b: number) => mtimes[a] - mtimes[b]);
    let total = 0;
    for (const size of sizes) {
      total += size;
    }
    for (const index of order) {
      if (total <= maxBytes) {
        break;
      }
      try {
        fs.unlinkSync(paths[index]);
        total -= sizes[index];
      } catch (e) {
        // Keep the estimate conservative when a delete fails.
      }
    }
    for (const name of fs.listFileSync(root)) {
      const dir = `${root}/${name}`;
      try {
        if (fs.listFileSync(dir).length === 0) {
          fs.rmdirSync(dir);
        }
      } catch (e) {
        // Best effort.
      }
    }
  }

  private async enforceCap(): Promise<void> {
    try {
      if (await this.cacheSize() > Limits.PREVIEW_CACHE_MAX_BYTES) {
        await this.cleanup(Limits.PREVIEW_CACHE_MAX_BYTES);
      }
    } catch (e) {
      console.warn(`清理预览缓存失败: ${(e as Error).message}`);
    }
  }
}
