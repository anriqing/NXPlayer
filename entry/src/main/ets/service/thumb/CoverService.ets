import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { MediaSource } from '../media/MediaSource';
import { FrameExtractor } from '../media/FrameExtractor';
import { CoverMeta } from '../../model/Types';
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { sha1Hex } from '../../utils/Hash';
import { Limits, Paths } from '../../common/Constants';

// Custom frame covers for library items. A cover is a JPEG of a video frame,
// scaled down to a 720px longest side with its aspect ratio preserved (so
// vertical video is not stretched or cropped) and keyed by
// "<sourceId><NUL><path>" (the same key LibraryStore, ProgressStore and
// ThumbnailService use). The index lives next to the files so covers survive
// restarts; the index entry points at the JPEG on disk.
// Intentionally does not import AppContext: AppContext constructs this service,
// so configure() hands it the files directory instead (avoids an import cycle).
export class CoverService {
  private data: Map<string, CoverMeta> = new Map();
  private filesDir: string = '';

  configure(filesDir: string): void {
    this.filesDir = filesDir;
  }

  private dir(): string {
    if (this.filesDir === '') {
      return '';
    }
    return `${this.filesDir}/${Paths.COVERS_DIR}`;
  }

  private indexPath(): string {
    const dir = this.dir();
    return dir === '' ? '' : `${dir}/index.json`;
  }

  load(): void {
    this.data.clear();
    const path = this.indexPath();
    if (path === '') {
      return;
    }
    const raw = AtomicJsonFile.read<Record<string, CoverMeta>>(path, {});
    for (const key of Object.keys(raw)) {
      this.data.set(key, raw[key]);
    }
  }

  get(key: string): CoverMeta | undefined {
    return this.data.get(key);
  }

  coverUri(key: string): string {
    const meta = this.data.get(key);
    if (meta === undefined) {
      return '';
    }
    try {
      // A cover file can disappear (cache cleared, uninstall leftovers); never
      // hand the UI a URI that is guaranteed to fail to decode.
      if (!fs.accessSync(meta.coverPath)) {
        return '';
      }
      return fileUri.getUriFromPath(meta.coverPath);
    } catch (e) {
      return '';
    }
  }

  // Extracts the frame at positionMs (FrameExtractor already preserves the
  // aspect ratio and caps the longest side at 720), packs it as JPEG and stores
  // it under <covers>/<sha1(key)>-<updatedAt>.jpg. The JPEG is written to a temp
  // file and renamed so a crash mid-write cannot leave a truncated image under
  // the final name.
  async setCover(key: string, source: MediaSource, path: string, positionMs: number): Promise<void> {
    const dir = this.dir();
    if (dir === '') {
      throw new Error('CoverService 未初始化');
    }
    const target = await source.openForFrame(path);
    let pixelMap: image.PixelMap | undefined = undefined;
    try {
      pixelMap = await FrameExtractor.frame(target, positionMs, Limits.COVER_WIDTH, Limits.COVER_HEIGHT);
      const packer = image.createImagePacker();
      let data: ArrayBuffer;
      try {
        data = await packer.packing(pixelMap, { format: 'image/jpeg', quality: 90 });
      } finally {
        try {
          await packer.release();
        } catch (e) {
          // A failed release must not mask the packed result.
        }
      }
      fs.mkdirSync(dir, true);
      const name = await sha1Hex(key);
      // Versioned filename instead of a query string: the URI stays a plain
      // file path (queries are not reliably supported by Image), and a new
      // cover never overwrites bytes an on-screen Image is still decoding.
      const updatedAt = Date.now();
      const coverPath = `${dir}/${name}-${updatedAt}.jpg`;
      const tmp = `${coverPath}.tmp`;
      const fd = fs.openSync(tmp, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC).fd;
      try {
        fs.writeSync(fd, data);
      } finally {
        fs.closeSync(fd);
      }
      const previous = this.data.get(key);
      fs.renameSync(tmp, coverPath);
      // Only after the new file is safely in place may the old one go; skip it
      // if the name did not change (same-millisecond replacement).
      if (previous !== undefined && previous.coverPath !== coverPath) {
        try {
          if (fs.accessSync(previous.coverPath)) {
            fs.unlinkSync(previous.coverPath);
          }
        } catch (e) {
          // An orphan old cover is harmless and is not referenced by the index.
        }
      }
      this.data.set(key, {
        coverPath: coverPath,
        coverTimeMs: positionMs,
        origin: 'frame',
        updatedAt: updatedAt
      });
      this.save();
    } finally {
      if (pixelMap !== undefined) {
        try {
          await pixelMap.release();
        } catch (e) {
          // Best effort; a failed release must not break the cover flow.
        }
      }
      await source.releaseFrame(target);
    }
  }

  // Moves a custom cover to a renamed key, keeping the JPEG bytes and the
  // selected frame time. Used when a library file is renamed in place.
  async moveKey(oldKey: string, newKey: string): Promise<void> {
    if (oldKey === newKey) {
      return;
    }
    const meta = this.data.get(oldKey);
    if (meta === undefined) {
      return;
    }
    let coverPath = meta.coverPath;
    const dir = this.dir();
    try {
      if (fs.accessSync(meta.coverPath)) {
        const name = await sha1Hex(newKey);
        coverPath = `${dir}/${name}-${meta.updatedAt}.jpg`;
        fs.renameSync(meta.coverPath, coverPath);
      }
    } catch (e) {
      // Keep the old path if the move fails; the index still points at a valid
      // (or missing) cover and the UI falls back to the thumbnail.
      coverPath = meta.coverPath;
    }
    this.data.delete(oldKey);
    this.data.set(newKey, {
      coverPath: coverPath,
      coverTimeMs: meta.coverTimeMs,
      origin: meta.origin,
      updatedAt: meta.updatedAt
    });
    this.save();
  }

  // Removes every cover belonging to a source (keys are "<sourceId><NUL><path>").
  // Called when the source is deleted so its JPEGs and index entries do not
  // linger on disk.
  removeBySource(sourceId: string): void {
    const prefix = `${sourceId}${String.fromCharCode(0)}`;
    const keys: string[] = [];
    this.data.forEach((meta: CoverMeta, key: string) => {
      if (key.startsWith(prefix)) {
        keys.push(key);
      }
    });
    if (keys.length === 0) {
      return;
    }
    for (const key of keys) {
      const meta = this.data.get(key);
      if (meta !== undefined) {
        try {
          if (fs.accessSync(meta.coverPath)) {
            fs.unlinkSync(meta.coverPath);
          }
        } catch (e) {
          // An orphan file is harmless and no longer referenced by the index.
        }
      }
      this.data.delete(key);
    }
    try {
      this.save();
    } catch (e) {
      // The in-memory entries are already gone; the orphan files were deleted
      // above and a failed persist heals on the next save.
      console.warn(`保存封面索引失败: ${e}`);
    }
  }

  // Drops the custom cover so the list falls back to the automatic thumbnail.
  restoreDefault(key: string): void {
    const meta = this.data.get(key);
    if (meta === undefined) {
      return;
    }
    try {
      if (fs.accessSync(meta.coverPath)) {
        fs.unlinkSync(meta.coverPath);
      }
    } catch (e) {
      // The index entry still goes away; an orphan file is harmless and will
      // be overwritten if the same key gets a new cover.
    }
    this.data.delete(key);
    this.save();
  }

  private save(): void {
    const path = this.indexPath();
    if (path === '') {
      return;
    }
    const obj: Record<string, CoverMeta> = {};
    this.data.forEach((value: CoverMeta, key: string) => {
      obj[key] = value;
    });
    AtomicJsonFile.ensureDir(this.dir());
    AtomicJsonFile.write(path, obj);
  }
}
