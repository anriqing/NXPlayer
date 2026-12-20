import { Source } from '../../model/Types';
import { MediaSource } from './MediaSource';
import { LocalSource } from './LocalSource';
import { SmbSource } from './SmbSource';
import { LocalHttpServer } from '../http/LocalHttpServer';
import { LocalPermission } from './LocalPermission';
import { SmbClient, SmbCredential } from '../smb/SmbClient';
import { SmbClientFactory } from '../smb/SmbClientFactory';

export class MediaSourceFactory {
  private static sources: Map<string, MediaSource> = new Map();

  static async create(source: Source, server: LocalHttpServer, credential: SmbCredential): Promise<MediaSource> {
    const cached = MediaSourceFactory.sources.get(source.id);
    if (cached !== undefined) {
      return cached;
    }
    if (source.type === 'local') {
      await LocalPermission.ensureActivated(source.localRootUri, source.localMode);
      const local = new LocalSource(source);
      MediaSourceFactory.sources.set(source.id, local);
      return local;
    }
    const client: SmbClient = SmbClientFactory.create(credential);
    await client.connect(source);
    await SmbClientFactory.get(source.id, client);
    const smb = new SmbSource(source, client, server);
    MediaSourceFactory.sources.set(source.id, smb);
    return smb;
  }

  static drop(sourceId: string): void {
    MediaSourceFactory.sources.delete(sourceId);
  }
}
