import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { common } from '@kit.AbilityKit';
import { MediaSource } from './MediaSource';
import { FrameExtractor } from './FrameExtractor';

export interface GifPlan {
  positions: number[];
}

export class CaptureToken {
  cancelled: boolean = false;

  cancel(): void {
    this.cancelled = true;
  }
}

// Captures the current frame as JPEG or a 3-second GIF. Files are written to a
// cache directory first, then offered to the system gallery dialog so no
// WRITE_IMAGEVIDEO permission is required.
export class CaptureService {
  // 3 seconds at 5fps keeps the native GIF encoder well below the frame count
  // that caused the player process to be terminated on the tablet.
  static readonly GIF_INTERVAL_MS: number = 200;
  static readonly GIF_MAX_FRAMES: number = 15;
  static readonly GIF_MAX_SIDE: number = 320;
  static readonly GIF_DELAY_10MS: number = 20;
  private ctx: common.UIAbilityContext | undefined = undefined;

  configure(ctx: common.UIAbilityContext): void {
    this.ctx = ctx;
  }

  static gifPlan(startMs: number, durationMs: number): GifPlan {
    const maxStart = durationMs > 0 ? Math.max(0, durationMs - 1) : Math.max(0, startMs);
    const start = Math.max(0, Math.min(startMs, maxStart));
    const available = durationMs <= 0 ? CaptureService.GIF_INTERVAL_MS
      : Math.max(0, durationMs - start);
    const count = Math.max(1, Math.min(CaptureService.GIF_MAX_FRAMES,
      Math.floor(available / CaptureService.GIF_INTERVAL_MS)));
    const positions: number[] = [];
    for (let i = 0; i < count; i++) {
      positions.push(Math.min(maxStart, start + i * CaptureService.GIF_INTERVAL_MS));
    }
    return { positions: positions };
  }

  async captureScreenshot(source: MediaSource, path: string, positionMs: number,
    title: string): Promise<boolean> {
    const target = await source.openForFrame(path);
    try {
      const pixelMap = await FrameExtractor.frameOriginal(target, positionMs);
      return await this.savePixelMap(pixelMap, title, 'jpg');
    } finally {
      await source.releaseFrame(target);
    }
  }

  async captureGif(source: MediaSource, path: string, startMs: number,
    durationMs: number, title: string, onProgress: (done: number, total: number) => void,
    token: CaptureToken): Promise<boolean> {
    const plan = CaptureService.gifPlan(startMs, durationMs);
    console.info(`GIF plan frames=${plan.positions.length}`);
    const target = await source.openForFrame(path);
    try {
      const frames = await FrameExtractor.frameSequence(target, plan.positions[0],
        CaptureService.GIF_INTERVAL_MS, plan.positions.length,
        CaptureService.GIF_MAX_SIDE, () => token.cancelled, (done: number) => {
          onProgress(done, plan.positions.length);
        });
      console.info(`GIF frames ready=${frames.length}`);
      if (token.cancelled || frames.length === 0) {
        await this.releaseFrames(frames);
        return false;
      }
      return await this.saveGif(frames, title);
    } finally {
      await source.releaseFrame(target);
    }
  }

  private async savePixelMap(pixelMap: image.PixelMap, title: string,
    ext: string): Promise<boolean> {
    const packer = image.createImagePacker();
    try {
      const data = await packer.packing(pixelMap, { format: 'image/jpeg', quality: 90 });
      return await this.saveBytes(data, title, ext);
    } finally {
      try {
        await pixelMap.release();
      } catch (e) {
        // Best effort.
      }
      try {
        packer.release();
      } catch (e) {
        // Best effort.
      }
    }
  }

  private async saveGif(frames: image.PixelMap[], title: string): Promise<boolean> {
    const dir = this.captureDir();
    if (dir === '') {
      await this.releaseFrames(frames);
      throw new Error('CaptureService 未初始化');
    }
    const stamp = `${Date.now()}-${Math.floor(Math.random() * 100000)}`;
    const tempPath = `${dir}/capture-${stamp}.gif`;
    const fd = fs.openSync(tempPath,
      fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC).fd;
    const packer = image.createImagePacker();
    try {
      console.info('GIF encode start');
      await packer.packToFileFromPixelmapSequence(frames, fd, {
        frameCount: frames.length,
        delayTimeList: [CaptureService.GIF_DELAY_10MS],
        loopCount: 0
      });
      console.info('GIF encode done');
    } catch (e) {
      console.warn(`GIF 编码失败: ${(e as Error).message}`);
      try {
        fs.unlinkSync(tempPath);
      } catch (cleanupErr) {
        // Best effort.
      }
      return false;
    } finally {
      try {
        fs.closeSync(fd);
      } catch (e) {
        // Best effort.
      }
      await this.releaseFrames(frames);
      try {
        packer.release();
      } catch (e) {
        // Best effort.
      }
    }
    console.info('GIF save dialog start');
    const saved = await this.saveToGallery(tempPath, title, 'gif');
    console.info(`GIF save result=${saved}`);
    return saved;
  }

  private async releaseFrames(frames: image.PixelMap[]): Promise<void> {
    for (const frame of frames) {
      try {
        await frame.release();
      } catch (e) {
        // Best effort.
      }
    }
  }

  private async saveBytes(data: ArrayBuffer, title: string, ext: string): Promise<boolean> {
    const dir = this.captureDir();
    if (dir === '') {
      throw new Error('CaptureService 未初始化');
    }
    const stamp = `${Date.now()}-${Math.floor(Math.random() * 100000)}`;
    const tempPath = `${dir}/capture-${stamp}.${ext}`;
    const fd = fs.openSync(tempPath,
      fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC).fd;
    try {
      fs.writeSync(fd, data);
    } finally {
      fs.closeSync(fd);
    }
    return await this.saveToGallery(tempPath, title, ext);
  }

  private async saveToGallery(tempPath: string, title: string, ext: string): Promise<boolean> {
    const ctx = this.ctx;
    if (ctx === undefined) {
      fs.unlinkSync(tempPath);
      return false;
    }
    try {
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = [`${this.galleryTitle(title)}.${ext}`];
      const targets = await new picker.DocumentViewPicker(ctx).save(options);
      if (targets.length === 0) {
        fs.unlinkSync(tempPath);
        return false;
      }
      await this.copyToUri(tempPath, targets[0]);
      fs.unlinkSync(tempPath);
      return true;
    } catch (e) {
      console.warn(`保存截图失败: ${(e as Error).message}`);
      try {
        fs.unlinkSync(tempPath);
      } catch (cleanupErr) {
        // Best effort.
      }
      return false;
    }
  }

  private async copyToUri(sourcePath: string, targetUri: string): Promise<void> {
    const src = fs.openSync(sourcePath, fs.OpenMode.READ_ONLY).fd;
    const dst = fs.openSync(targetUri,
      fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC).fd;
    try {
      let offset = 0;
      while (true) {
        const buffer = new ArrayBuffer(64 * 1024);
        const read = fs.readSync(src, buffer, { offset: offset, length: 64 * 1024 });
        if (read <= 0) {
          break;
        }
        fs.writeSync(dst, read === 64 * 1024 ? buffer : buffer.slice(0, read));
        offset += read;
      }
    } finally {
      fs.closeSync(src);
      fs.closeSync(dst);
    }
  }

  private galleryTitle(title: string): string {
    const withoutExt = title.replace(/\.[^.]+$/, '');
    const safe = withoutExt.replace(/[\\/:*?"'`<>|{}\[\]]/g, '_').trim();
    return safe === '' ? 'NXplayer' : safe.substring(0, 60);
  }

  private captureDir(): string {
    if (this.ctx === undefined) {
      return '';
    }
    const dir = `${this.ctx.cacheDir}/captures`;
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
    } catch (e) {
      // Another write may have created it; a missing dir surfaces on write.
    }
    return dir;
  }
}
