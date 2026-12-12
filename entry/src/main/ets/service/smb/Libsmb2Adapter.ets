import {
  SmbClient as LibSmbClient,
  SmbDirEntry,
  SmbFileType,
  SmbStat
} from '@isaced/libsmb2-ohos';
import { Source } from '../../model/Types';
import { SmbClient, SmbCredential, SmbEntry } from './SmbClient';

// libsmb2-ohos v0.2.0 has no random-access file API: it only exposes
// readFile(path, maxBytes), which loads a whole file into memory (limit 1 GiB).
// That whole-file read is NOT used anywhere in the client path (it cannot back
// large-video streaming). This adapter is now metadata-only (list/stat, which
// provide size and millisecond mtime); random reads are served by
// HybridSmbAdapter via libsmbclient. See docs/spike/smb-selection.md.
export class Libsmb2Adapter implements SmbClient {
  private credential: SmbCredential;
  private client: LibSmbClient | undefined = undefined;
  private root: string = '';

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

  async listShares(): Promise<string[]> {
    const raw = await this.requireClient().listShares();
    const names: string[] = [];
    for (const item of raw) {
      if (item.name !== '') {
        names.push(item.name);
      }
    }
    return names;
  }

  async remove(path: string): Promise<void> {
    await this.requireClient().unlink(this.full(path));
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
    await this.requireClient().rename(this.full(path), this.full(newPath));
  }

  // Random-access reads are intentionally unsupported here. libsmb2-ohos 0.2.0
  // can only read a whole file into memory, which is unsuitable for streaming.
  async open(_path: string): Promise<number> {
    throw new Error('Libsmb2Adapter is metadata-only; random reads use HybridSmbAdapter');
  }

  async read(_handle: number, _offset: number, _length: number): Promise<ArrayBuffer> {
    throw new Error('Libsmb2Adapter is metadata-only; random reads use HybridSmbAdapter');
  }

  async close(_handle: number): Promise<void> {
    // No handle is ever opened by this adapter.
  }

  async disconnect(): Promise<void> {
    if (this.client !== undefined) {
      this.client.disconnectShare();
      this.client = undefined;
    }
  }
}
