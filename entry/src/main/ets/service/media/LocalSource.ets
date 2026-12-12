import { fileIo as fs } from '@kit.CoreFileKit';
import { Source, MediaItem } from '../../model/Types';
import { MediaSource, PlaybackTarget, TargetKind } from './MediaSource';
import { FileType } from '../../utils/FileType';
import { naturalCompare } from '../../utils/NaturalCompare';

export class LocalSource implements MediaSource {
  private source: Source;
  private openFds: Map<string, number> = new Map();
  // Frame fds are keyed by a per-stream token (exposed as target.fileId), not
  // by path: thumbnail jobs, the cover picker preview and cover apply can open
  // the same file at once and must release only their own fd.
  private frameFds: Map<string, number> = new Map();
  private frameSeq: number = 0;

  constructor(source: Source) {
    this.source = source;
  }

  private uriOf(path: string): string {
    const root = this.source.localRootUri;
    if (root === undefined) {
      throw new Error('Local source missing root uri');
    }
    if (path === '') {
      return root;
    }
    return root.endsWith('/') ? `${root}${path}` : `${root}/${path}`;
  }

  async list(path: string): Promise<MediaItem[]> {
    const dirUri = this.uriOf(path);
    // Omit ListFileOptions: recursion defaults to false, which is the behavior
    // we need and is guaranteed stable across API levels.
    const names = fs.listFileSync(dirUri);
    const items: MediaItem[] = [];
    for (const name of names) {
      const childUri = this.uriOf(path === '' ? name : `${path}/${name}`);
      try {
        const st = fs.statSync(childUri);
        const isDir = st.isDirectory();
        if (!isDir && !FileType.isVideo(name)) {
          continue;
        }
        items.push({
          sourceId: this.source.id,
          path: path === '' ? name : `${path}/${name}`,
          name: name,
          size: st.size,
          isDir: isDir,
          mtime: st.mtime * 1000,
          playable: isDir ? false : FileType.isPlayable(name)
        });
      } catch (e) {
        continue;
      }
    }
    items.sort((a, b) => {
      if (a.isDir !== b.isDir) {
        return a.isDir ? -1 : 1;
      }
      return naturalCompare(a.name, b.name);
    });
    return items;
  }

  sourceKind(): 'local' {
    return 'local';
  }

  async stat(path: string): Promise<MediaItem> {
    const uri = this.uriOf(path);
    const st = fs.statSync(uri);
    const name = path.substring(path.lastIndexOf('/') + 1);
    return {
      sourceId: this.source.id,
      path: path,
      name: name,
      size: st.size,
      isDir: st.isDirectory(),
      mtime: st.mtime * 1000,
      playable: st.isDirectory() ? false : FileType.isPlayable(name)
    };
  }

  canWrite(): boolean {
    return true;
  }

  async remove(path: string): Promise<void> {
    fs.unlinkSync(this.uriOf(path));
  }

  async rename(path: string, newName: string): Promise<void> {
    const name = newName.trim();
    if (name === '' || name === '.' || name === '..' ||
      name.includes('/') || name.includes('\\')) {
      throw new Error('文件名无效');
    }
    const slash = path.lastIndexOf('/');
    const parent = slash >= 0 ? path.substring(0, slash) : '';
    const newPath = parent === '' ? name : `${parent}/${name}`;
    fs.renameSync(this.uriOf(path), this.uriOf(newPath));
  }

  async openForPlayback(path: string): Promise<PlaybackTarget> {
    const fd = fs.openSync(this.uriOf(path), fs.OpenMode.READ_ONLY).fd;
    this.openFds.set(path, fd);
    return {
      kind: TargetKind.FD,
      fd: fd,
      url: '',
      sourceId: this.source.id,
      path: path,
      fileId: ''
    };
  }

  async releasePlayback(target: PlaybackTarget): Promise<void> {
    const fd = this.openFds.get(target.path);
    if (fd !== undefined) {
      fs.closeSync(fd);
      this.openFds.delete(target.path);
    }
  }

  // Frame extraction gets its own fd, tracked separately from playback: the
  // bookkeeping must never overwrite or close an fd the player still reads.
  // Each call gets a unique token so two concurrent frame streams for the same
  // path release independently.
  async openForFrame(path: string): Promise<PlaybackTarget> {
    const fd = fs.openSync(this.uriOf(path), fs.OpenMode.READ_ONLY).fd;
    const token = String(++this.frameSeq);
    this.frameFds.set(token, fd);
    return {
      kind: TargetKind.FD,
      fd: fd,
      url: '',
      sourceId: this.source.id,
      path: path,
      fileId: token
    };
  }

  async releaseFrame(target: PlaybackTarget): Promise<void> {
    const fd = this.frameFds.get(target.fileId);
    if (fd === undefined) {
      return;
    }
    this.frameFds.delete(target.fileId);
    fs.closeSync(fd);
  }

  // Independent short read for header probing. Uses its own fd so it can never
  // disturb a playback or frame stream already open on the same file.
  async readRange(path: string, offset: number, length: number): Promise<ArrayBuffer> {
    const uri = this.uriOf(path);
    const st = fs.statSync(uri);
    const size = Math.max(0, Math.min(length, st.size - offset));
    if (size <= 0) {
      return new ArrayBuffer(0);
    }
    const fd = fs.openSync(uri, fs.OpenMode.READ_ONLY).fd;
    try {
      const buffer = new ArrayBuffer(size);
      const read = fs.readSync(fd, buffer, { offset: offset, length: size });
      return read < size ? buffer.slice(0, read) : buffer;
    } finally {
      fs.closeSync(fd);
    }
  }
}
