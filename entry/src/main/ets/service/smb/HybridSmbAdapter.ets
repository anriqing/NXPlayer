import taskpool from '@ohos.taskpool';
import {
  SmbClient as NativeSmbClient,
  connect as smbConnect,
  disconnect as smbDisconnect,
  runSmbExclusive,
  setSmbCacheDir
} from '@ohos/libsmbclient';
import { Source } from '../../model/Types';
import { SmbClient, SmbCredential, SmbEntry } from './SmbClient';
import { Libsmb2Adapter } from './Libsmb2Adapter';

// Maximum bytes a single read() may request. This bounds the per-call ArrayBuffer
// that is copied back across the TaskPool boundary and the worker memory used to
// stage chunks. Larger logical ranges are read by issuing multiple read() calls.
const MAX_READ_BYTES: number = 8 * 1024 * 1024;

// Cache dir handed to every read TaskPool worker. Each worker thread has its own
// module instance of libsmbclient with an empty cache dir; without this the
// worker's smb.conf setup differs from the main thread and reads can time out.
// Set via setHybridSmbCacheDir() from AppContext.init (and the spike test).
let workerSmbCacheDir: string = '';

export function setHybridSmbCacheDir(dir: string): void {
  workerSmbCacheDir = dir;
}

interface OpenFileToken {
  path: string;
  size: number;
}

// Top-level @Concurrent task executed in a TaskPool worker. It opens the file,
// seeks to the requested offset, and reads up to `length` bytes across <=4 MiB
// chunks into a single ArrayBuffer. The ArrayBuffer is returned to the host
// thread; no native SmbFile handle ever crosses the thread boundary. Returns
// exactly `length` bytes, or fewer if EOF is reached.
@Concurrent
function readRangeTask(cacheDir: string, uri: string, offset: number, length: number): ArrayBuffer {
  // Workers get a fresh libsmbclient module instance with no cache dir; apply the
  // same directory the main thread uses before attaching the native context.
  if (cacheDir !== '') {
    setSmbCacheDir(cacheDir);
  }
  const client = new NativeSmbClient();
  client.attachToNativeContext();
  const file = client.openFile(uri, 'r');
  try {
    file.seek(offset);
    const out = new ArrayBuffer(length);
    const outView = new Uint8Array(out);
    let filled = 0;
    while (filled < length) {
      const want = Math.min(4 * 1024 * 1024, length - filled);
      const chunk = new ArrayBuffer(want);
      const read = file.read(chunk, want);
      if (read <= 0) {
        break;
      }
      outView.set(new Uint8Array(chunk).subarray(0, read), filled);
      filled += read;
    }
    return filled === length ? out : out.slice(0, filled);
  } finally {
    file.close();
  }
}

// Hybrid SMB client:
//  - libsmb2 (Libsmb2Adapter) supplies directory/file metadata with size and
//    millisecond mtime, which libsmbclient's directory listing does not expose.
//  - libsmbclient's synchronous SmbFile read runs inside a TaskPool task for
//    random-access reads of large video files without loading them fully.
// Handles here are opaque integer tokens; the path is resolved on every read.
export class HybridSmbAdapter implements SmbClient {
  private credential: SmbCredential;
  private meta: Libsmb2Adapter;
  private host: string = '';
  private port: number = 445;
  private share: string = '';
  private root: string = '';
  private tokens: Map<number, OpenFileToken> = new Map();
  private nextToken: number = 1;
  private libsmbclientConnected: boolean = false;

  constructor(credential: SmbCredential) {
    this.credential = credential;
    this.meta = new Libsmb2Adapter(credential);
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
    // libsmb2 session for metadata.
    await this.meta.connect(source);
    // libsmbclient session for file reads.
    const workgroup = this.credential.domain !== '' ? this.credential.domain : 'WORKGROUP';
    await smbConnect(workgroup, this.credential.user, this.credential.password);
    this.libsmbclientConnected = true;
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
    return this.meta.list(path);
  }

  async stat(path: string): Promise<SmbEntry> {
    return this.meta.stat(path);
  }

  async listShares(): Promise<string[]> {
    return this.meta.listShares();
  }

  async remove(path: string): Promise<void> {
    await this.meta.remove(path);
  }

  async rename(path: string, newName: string): Promise<void> {
    await this.meta.rename(path, newName);
  }

  // Validate the path exists via libsmb2 stat (also captures the size) and
  // return an opaque token. No native handle is retained across calls.
  async open(path: string): Promise<number> {
    const info = await this.meta.stat(path);
    if (info.isDir) {
      throw new Error(`SMB open: path is a directory: ${path}`);
    }
    const token = this.nextToken++;
    this.tokens.set(token, { path: path, size: info.size });
    return token;
  }

  async read(handle: number, offset: number, length: number): Promise<ArrayBuffer> {
    if (offset < 0) {
      throw new Error(`SMB read offset must be >= 0 (got ${offset})`);
    }
    if (length <= 0) {
      throw new Error(`SMB read length must be > 0 (got ${length})`);
    }
    if (length > MAX_READ_BYTES) {
      throw new Error(`SMB read length ${length} exceeds the ${MAX_READ_BYTES}-byte cap`);
    }
    const token = this.tokens.get(handle);
    if (token === undefined) {
      throw new Error('SMB file handle not open');
    }
    const uri = this.full(token.path);
    return runSmbExclusive(
      () => taskpool.execute(
        new taskpool.Task(readRangeTask, workerSmbCacheDir, uri, offset, length)) as Promise<ArrayBuffer>);
  }

  async close(handle: number): Promise<void> {
    this.tokens.delete(handle);
  }

  async disconnect(): Promise<void> {
    this.tokens.clear();
    let metaError: Error | undefined = undefined;
    try {
      await this.meta.disconnect();
    } catch (e) {
      metaError = e as Error;
    }
    if (this.libsmbclientConnected) {
      try {
        await smbDisconnect();
      } catch (e) {
        // Best effort: session may already be gone.
      }
      this.libsmbclientConnected = false;
    }
    if (metaError !== undefined) {
      throw metaError;
    }
  }
}
