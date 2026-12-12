import {
  SmbClient as LibSmbClient,
  SmbDirEntry,
  SmbFileType,
  SmbStat
} from '@isaced/libsmb2-ohos';
import { Source } from '../../model/Types';
import { SmbClient, SmbCredential, SmbEntry } from './SmbClient';

// libsmb2-ohos v0.2.0 has no random-access file API: it only exposes
// readFile(path, maxBytes) which loads a whole file into memory (limit 1 GiB).
// Handle-based open/read below is emulated by buffering the full file, which is
// adequate for the M0 spike but not for large video streaming; this limitation
// is recorded in docs/spike/smb-selection.md and is part of the pending
// on-device selection measurement.
const MAX_FILE_BYTES: number = 1024 * 1024 * 1024;

export class Libsmb2Adapter implements SmbClient {
  private credential: SmbCredential;
  private client: LibSmbClient | undefined = undefined;
  private root: string = '';
  private buffers: Map<number, ArrayBuffer> = new Map();
  private nextHandle: number = 1;

  constructor(credential: SmbCredential) {
    this.credential = credential;
  }

  async connect(source: Source): Promise<void> {
    const smb = source.smb;
    if (smb === undefined) {
      throw new Error('SMB source missing server config');
    }
    this.root = smb.rootPath;
    const server = smb.port === 445 || smb.port === 0 ? smb.host : `${smb.host}:${smb.port}`;
    this.client = new LibSmbClient({
      server: server,
      username: this.credential.user,
      password: this.credential.password,
      domain: this.credential.domain,
      timeoutSeconds: 10
    });
    await this.client.connectShare(smb.share);
  }

  private full(path: string): string {
    const root = this.root.replace(/^\/+|\/+$/g, '');
    const rest = path.replace(/^\/+/, '');
    if (root === '') {
      return rest;
    }
    return rest === '' ? root : `${root}/${rest}`;
  }

  private requireClient(): LibSmbClient {
    if (this.client === undefined) {
      throw new Error('SMB client not connected');
    }
    return this.client;
  }

  async list(path: string): Promise<SmbEntry[]> {
    const raw: SmbDirEntry[] = await this.requireClient().listDirectory(this.full(path));
    const out: SmbEntry[] = [];
    for (const entry of raw) {
      if (entry.name === '.' || entry.name === '..') {
        continue;
      }
      out.push({
        name: entry.name,
        path: path === '' ? entry.name : `${path}/${entry.name}`,
        isDir: entry.isDirectory === true || entry.type === SmbFileType.Directory,
        size: entry.size,
        mtime: entry.modifiedTime > 0 ? entry.modifiedTime : undefined
      });
    }
    return out;
  }

  async stat(path: string): Promise<SmbEntry> {
    const raw: SmbStat = await this.requireClient().stat(this.full(path));
    const name = path.substring(path.lastIndexOf('/') + 1);
    return {
      name: name,
      path: path,
      isDir: raw.isDirectory === true || raw.type === SmbFileType.Directory,
      size: raw.size,
      mtime: raw.modifiedTime > 0 ? raw.modifiedTime : undefined
    };
  }

  async open(path: string): Promise<number> {
    const data = await this.requireClient().readFile(this.full(path), MAX_FILE_BYTES);
    const handle = this.nextHandle++;
    this.buffers.set(handle, data);
    return handle;
  }

  async read(handle: number, offset: number, length: number): Promise<ArrayBuffer> {
    const data = this.buffers.get(handle);
    if (data === undefined) {
      throw new Error('SMB file handle not open');
    }
    return data.slice(offset, Math.min(offset + length, data.byteLength));
  }

  async close(handle: number): Promise<void> {
    this.buffers.delete(handle);
  }

  async disconnect(): Promise<void> {
    this.buffers.clear();
    if (this.client !== undefined) {
      this.client.disconnectShare();
      this.client = undefined;
    }
  }
}
