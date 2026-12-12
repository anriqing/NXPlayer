import { SmbServer, Source } from '../../model/Types';
import { SmbCredential } from './SmbClient';
import { SmbClient as LibSmbClient } from '@isaced/libsmb2-ohos';
import { Libsmb2Adapter } from './Libsmb2Adapter';

// Validates an SMB share with a metadata-only client. It never touches the
// hybrid sessions used by live playback, and error text is not surfaced here;
// callers show a generic message that cannot leak credentials.
export class SmbProbe {
  static async listShares(server: SmbServer, user: string, password: string,
    domain: string = ''): Promise<string[]> {
    // A share is not selected yet, so use the client's server-level listing
    // instead of connecting to a (possibly empty) share first.
    const authority = server.port === 445 || server.port === 0
      ? server.host : `${server.host}:${server.port}`;
    const client = new LibSmbClient({
      server: authority,
      username: user,
      password: password,
      domain: domain,
      timeoutSeconds: 10
    });
    try {
      const raw = await client.listShares();
      const names: string[] = [];
      for (const item of raw) {
        if (item.name !== '') {
          names.push(item.name);
        }
      }
      return names;
    } finally {
      try {
        client.disconnectShare();
      } catch (e) {
        // No share was selected.
      }
    }
  }

  static async test(server: SmbServer, user: string, password: string,
    domain: string = ''): Promise<void> {
    const credential: SmbCredential = { user: user, password: password, domain: domain };
    const source: Source = {
      id: 'probe',
      type: 'smb',
      label: 'probe',
      smb: server,
      enabled: true,
      createdAt: 0,
      lastScanAt: 0,
      baselineDone: false
    };
    const client = new Libsmb2Adapter(credential);
    try {
      await client.connect(source);
      await client.list('');
    } finally {
      try {
        await client.disconnect();
      } catch (e) {
        // The session is being discarded anyway.
      }
    }
  }
}
