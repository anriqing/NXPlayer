// Factory is kept in its own module so that importing the SmbClient interface
// (SmbClient.ets) does not transitively load the native SMB HARs. Only code that
// actually builds a client pulls in HybridSmbAdapter and the .so dependencies.
import { SmbClient, SmbCredential } from './SmbClient';
import { HybridSmbAdapter } from './HybridSmbAdapter';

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

  // Selection resolved to the hybrid design: metadata (size/mtime) from
  // libsmb2 and random-access reads from libsmbclient in a TaskPool task.
  // See docs/spike/smb-selection.md.
  static create(credential: SmbCredential): SmbClient {
    return new HybridSmbAdapter(credential);
  }
}
