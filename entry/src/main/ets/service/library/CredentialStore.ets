import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { SmbCredential } from '../smb/SmbClient';

// SMB credentials are stored in the system asset store, one record per source
// keyed by "<sourceId>:smb". Passwords never touch logs, files or JSON stores.
interface StoredCredential {
  user: string;
  password: string;
  domain: string;
}

function toBytes(text: string): Uint8Array {
  return new util.TextEncoder().encodeInto(text);
}

function fromBytes(bytes: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(bytes);
}

export class CredentialStore {
  async put(sourceId: string, credential: SmbCredential): Promise<void> {
    await this.remove(sourceId);
    const attrs: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    attrs.set(asset.Tag.ALIAS, toBytes(`${sourceId}:smb`));
    const payload: StoredCredential = {
      user: credential.user,
      password: credential.password,
      domain: credential.domain
    };
    attrs.set(asset.Tag.SECRET, toBytes(JSON.stringify(payload)));
    attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    await asset.add(attrs);
  }

  async get(sourceId: string): Promise<SmbCredential | undefined> {
    try {
      const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
      query.set(asset.Tag.ALIAS, toBytes(`${sourceId}:smb`));
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const result = await asset.query(query);
      if (result.length === 0) {
        return undefined;
      }
      const secret = result[0].get(asset.Tag.SECRET) as Uint8Array;
      const parsed = JSON.parse(fromBytes(secret)) as StoredCredential;
      return { user: parsed.user, password: parsed.password, domain: parsed.domain };
    } catch (e) {
      return undefined;
    }
  }

  async remove(sourceId: string): Promise<void> {
    try {
      const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
      query.set(asset.Tag.ALIAS, toBytes(`${sourceId}:smb`));
      await asset.remove(query);
    } catch (e) {
      // No stored credential for this source; nothing to do.
    }
  }
}
