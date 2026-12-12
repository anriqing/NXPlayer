import {
  connect,
  disconnect,
  openDir,
  stat,
  smbClient,
  SmbEntry as LibSmbEntry,
  SmbEntryType,
  SmbFile,
  SmbFileInfo
} from '@ohos/libsmbclient';
import { Source } from '../../model/Types';
import { SmbClient, SmbCredential, SmbEntry } from './SmbClient';

// Adapter over @ohos/libsmbclient v1.0.0 (Samba libsmbclient NAPI).
// The async wrappers (openDir/stat/connect) run inside a taskpool Task.
// File I/O has no async handle API: async openFile() returns only the size and
// closes the file, so handles are kept from the sync layer (SmbFile) here.
export class LibsmbclientAdapter implements SmbClient {
  private credential: SmbCredential;
  private host: string = '';
  private port: number = 445;
  private share: string = '';
  private root: string = '';
  private handles: Map<number, SmbFile> = new Map();
  private nextHandle: number = 1;

  constructor(credential: SmbCredential) {
    this.credential = credential;
  }

  async connect(source: Source): Promise<void> {
    const smb = source.smb;
    if (smb === undefined) {
      throw new Error('SMB source missing server config');
    }
    this.host = smb.host;
    this.port = smb.port;
    this.share = smb.share;
    this.root = smb.rootPath;
    const workgroup = this.credential.domain !== '' ? this.credential.domain : 'WORKGROUP';
    await connect(workgroup, this.credential.user, this.credential.password);
  }

  private base(): string {
    const authority = this.port === 445 || this.port === 0 ?
      this.host : `${this.host}:${this.port}`;
    const share = this.share.startsWith('/') ? this.share.slice(1) : this.share;
    return `smb://${authority}/${share}`;
  }

  private full(path: string): string {
    const root = this.root.replace(/^\/+|\/+$/g, '');
    const rest = path.replace(/^\/+/, '');
    let joined = rest;
    if (root !== '' && rest !== '') {
      joined = `${root}/${rest}`;
    } else if (root !== '') {
      joined = root;
    }
    return joined === '' ? `${this.base()}/` : `${this.base()}/${joined}`;
  }

  async list(path: string): Promise<SmbEntry[]> {
    const raw: LibSmbEntry[] = await openDir(this.full(path));
    const out: SmbEntry[] = [];
    for (const entry of raw) {
      out.push({
        name: entry.name,
        path: path === '' ? entry.name : `${path}/${entry.name}`,
        isDir: entry.type === SmbEntryType.DIR,
        size: 0
      });
    }
    return out;
  }

  async stat(path: string): Promise<SmbEntry> {
    const raw: SmbFileInfo = await stat(this.full(path));
    const name = path.substring(path.lastIndexOf('/') + 1);
    return {
      name: name,
      path: path,
      isDir: raw.isDir === true,
      size: raw.size,
      mtime: raw.mtime > 0 ? raw.mtime * 1000 : undefined
    };
  }

  async open(path: string): Promise<number> {
    const file = smbClient.openFile(this.full(path), 'r');
    const handle = this.nextHandle++;
    this.handles.set(handle, file);
    return handle;
  }

  async read(handle: number, offset: number, length: number): Promise<ArrayBuffer> {
    const file = this.handles.get(handle);
    if (file === undefined) {
      throw new Error('SMB file handle not open');
    }
    file.seek(offset);
    const buffer = new ArrayBuffer(length);
    const n = file.read(buffer, length);
    if (n < length) {
      return buffer.slice(0, n);
    }
    return buffer;
  }

  async close(handle: number): Promise<void> {
    const file = this.handles.get(handle);
    if (file !== undefined) {
      this.handles.delete(handle);
      file.close();
    }
  }

  async disconnect(): Promise<void> {
    const openHandles: number[] = [];
    this.handles.forEach((_file: SmbFile, handle: number) => {
      openHandles.push(handle);
    });
    for (const handle of openHandles) {
      const file = this.handles.get(handle);
      if (file !== undefined) {
        try {
          file.close();
        } catch (e) {
          // Best effort: a handle may already be invalid after session loss.
        }
      }
    }
    this.handles.clear();
    await disconnect();
  }
}
