// Pure interface module. Intentionally imports no adapter and no SMB HAR so that
// unit tests and type-only consumers can reference these types without pulling in
// native .so dependencies. The concrete client is created by SmbClientFactory.ets.
import { Source } from '../../model/Types';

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
  listShares(): Promise<string[]>;
  remove(path: string): Promise<void>;
  rename(path: string, newName: string): Promise<void>;
  open(path: string): Promise<number>;
  read(handle: number, offset: number, length: number): Promise<ArrayBuffer>;
  close(handle: number): Promise<void>;
  disconnect(): Promise<void>;
}
