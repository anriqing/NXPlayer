import { Source } from '../../model/Types';
import { Libsmb2Adapter } from './Libsmb2Adapter';

export interface SmbEntry {
  name: string;
  path: string;
  isDir: boolean;
  size: number;
  mtime?: number;
}

export interface SmbCredential {
  user: string;
  password: string;
  domain: string;
}

export interface SmbClient {
  connect(server: Source): Promise<void>;
  list(path: string): Promise<SmbEntry[]>;
  stat(path: string): Promise<SmbEntry>;
  open(path: string): Promise<number>;
  read(handle: number, offset: number, length: number): Promise<ArrayBuffer>;
  close(handle: number): Promise<void>;
  disconnect(): Promise<void>;
}

export class SmbClientFactory {
  private static clients: Map<string, SmbClient> = new Map();

  static async get(sourceId: string, client: SmbClient): Promise<SmbClient> {
    const existing = SmbClientFactory.clients.get(sourceId);
    if (existing !== undefined) {
      return existing;
    }
    SmbClientFactory.clients.set(sourceId, client);
    return client;
  }

  static async drop(sourceId: string): Promise<void> {
    const client = SmbClientFactory.clients.get(sourceId);
    if (client !== undefined) {
      await client.disconnect();
      SmbClientFactory.clients.delete(sourceId);
    }
  }

  // Placeholder candidate until on-device measurement selects the winner.
  // Selection is pending; see docs/spike/smb-selection.md.
  static create(credential: SmbCredential): SmbClient {
    return new Libsmb2Adapter(credential);
  }
}
