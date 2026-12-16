import { Source, MediaItem } from '../../model/Types';
import { MediaSource, PlaybackTarget, TargetKind } from './MediaSource';
import { SmbClient, SmbEntry } from '../smb/SmbClient';
import { LocalHttpServer } from '../http/LocalHttpServer';
import { RangeReader } from '../http/ReadAheadCache';
import { FileType } from '../../utils/FileType';
import { naturalCompare } from '../../utils/NaturalCompare';
import { isSubtitleFile } from '../../utils/SubtitleMatch';

class SmbReader implements RangeReader {
  private client: SmbClient;
  private handle: number;

  constructor(client: SmbClient, handle: number) {
    this.client = client;
    this.handle = handle;
  }

  async read(offset: number, length: number): Promise<ArrayBuffer> {
    return await this.client.read(this.handle, offset, length);
  }
}

export class SmbSource implements MediaSource {
  private source: Source;
  private client: SmbClient;
  private server: LocalHttpServer;
  // Keyed by the per-stream fileId, not by path: a file may be open twice at
  // once (playback + frame extraction for a cover), and releasing one stream
  // must never close or untrack the other.
  private handlesByFileId: Map<string, number> = new Map();

  constructor(source: Source, client: SmbClient, server: LocalHttpServer) {
    this.source = source;
    this.client = client;
    this.server = server;
  }

  private toItem(entry: SmbEntry): MediaItem {
    return {
      sourceId: this.source.id,
      path: entry.path,
      name: entry.name,
      size: entry.size,
      isDir: entry.isDir,
      mtime: entry.mtime,
      playable: entry.isDir ? false : FileType.isPlayable(entry.name)
    };
  }

  async list(path: string): Promise<MediaItem[]> {
    const entries = await this.client.list(path);
    const items: MediaItem[] = [];
    for (const entry of entries) {
      if (!entry.isDir && !FileType.isVideo(entry.name)) {
        continue;
      }
      items.push(this.toItem(entry));
    }
    items.sort((a, b) => {
      if (a.isDir !== b.isDir) {
        return a.isDir ? -1 : 1;
      }
      return naturalCompare(a.name, b.name);
    });
    return items;
  }

  async listSubtitleFiles(dirPath: string): Promise<string[]> {
    const entries = await this.client.list(dirPath);
    const result: string[] = [];
    for (const entry of entries) {
      if (!entry.isDir && isSubtitleFile(entry.name)) {
        result.push(entry.name);
      }
    }
    result.sort((a: string, b: string): number => naturalCompare(a, b));
    return result;
  }

  sourceKind(): 'smb' {
    return 'smb';
  }

  async stat(path: string): Promise<MediaItem> {
    return this.toItem(await this.client.stat(path));
  }

  canWrite(): boolean {
    return true;
  }

  async remove(path: string): Promise<void> {
    await this.client.remove(path);
  }

  async rename(path: string, newName: string): Promise<void> {
    await this.client.rename(path, newName);
  }

  private async openStream(path: string): Promise<PlaybackTarget> {
    const st = await this.client.stat(path);
    await this.server.ensureStarted();
    const handle = await this.client.open(path);
    const fileId = this.server.register(st.name, st.size, new SmbReader(this.client, handle));
    this.handlesByFileId.set(fileId, handle);
    return {
      kind: TargetKind.HTTP,
      fd: -1,
      url: this.server.url(fileId),
      sourceId: this.source.id,
      path: path,
      fileId: fileId
    };
  }

  async openForPlayback(path: string): Promise<PlaybackTarget> {
    return await this.openStream(path);
  }

  async releasePlayback(target: PlaybackTarget): Promise<void> {
    this.server.unregister(target.fileId);
    const handle = this.handlesByFileId.get(target.fileId);
    if (handle !== undefined) {
      this.handlesByFileId.delete(target.fileId);
      await this.client.close(handle);
    }
  }

  async openForFrame(path: string): Promise<PlaybackTarget> {
    return await this.openStream(path);
  }

  async releaseFrame(target: PlaybackTarget): Promise<void> {
    await this.releasePlayback(target);
  }

  // Independent short read for header probing: opens and closes its own SMB
  // handle so a concurrent playback stream is untouched.
  async readRange(path: string, offset: number, length: number): Promise<ArrayBuffer> {
    const st = await this.client.stat(path);
    const size = Math.max(0, Math.min(length, st.size - offset));
    if (size <= 0) {
      return new ArrayBuffer(0);
    }
    const handle = await this.client.open(path);
    try {
      return await this.client.read(handle, offset, size);
    } finally {
      await this.client.close(handle);
    }
  }
}
