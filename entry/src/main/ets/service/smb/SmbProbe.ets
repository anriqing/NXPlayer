import { SmbServer, Source } from '../../model/Types';
import { SmbCredential } from './SmbClient';
import { Libsmb2Adapter } from './Libsmb2Adapter';

// Validates an SMB share with a metadata-only client. It never touches the
// hybrid sessions used by live playback, and error text is not surfaced here;
// callers show a generic message that cannot leak credentials.
export class SmbProbe {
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
