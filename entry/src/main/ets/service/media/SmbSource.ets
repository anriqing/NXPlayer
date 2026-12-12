import { Source, MediaItem } from '../../model/Types';
import { MediaSource, PlaybackTarget, TargetKind } from './MediaSource';
import { SmbClient, SmbEntry } from '../smb/SmbClient';
import { LocalHttpServer } from '../http/LocalHttpServer';
import { RangeReader } from '../http/ReadAheadCache';
import { FileType } from '../../utils/FileType';
import { naturalCompare } from '../../utils/NaturalCompare';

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
  private handles: Map<string, number> = new Map();
  private fileIds: Map<string, string> = new Map();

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

  async stat(path: string): Promise<MediaItem> {
    return this.toItem(await this.client.stat(path));
  }

  private async openStream(path: string): Promise<PlaybackTarget> {
    const st = await this.client.stat(path);
    await this.server.ensureStarted();
    const handle = await this.client.open(path);
    this.handles.set(path, handle);
    const fileId = this.server.register(st.name, st.size, new SmbReader(this.client, handle));
    this.fileIds.set(path, fileId);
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
    this.fileIds.delete(target.path);
    const handle = this.handles.get(target.path);
    if (handle !== undefined) {
      await this.client.close(handle);
      this.handles.delete(target.path);
    }
  }

  async openForFrame(path: string): Promise<PlaybackTarget> {
    return await this.openStream(path);
  }

  async releaseFrame(target: PlaybackTarget): Promise<void> {
    await this.releasePlayback(target);
  }
}
