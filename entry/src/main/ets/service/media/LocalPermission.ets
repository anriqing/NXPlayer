import { fileShare } from '@kit.CoreFileKit';
import { activationModes } from '../../utils/LocalPermissionPlan';

// Picker URIs get a temporary grant that dies with the process. persistPermission
// records the grant, but after a cold start HarmonyOS needs activatePermission
// before any fs access, otherwise every call fails with 13900001 / Operation
// not permitted. Activation results are cached per process.
export class LocalPermission {
  private static activated: Set<string> = new Set<string>();

  private static key(uri: string, storedMode: number | undefined): string {
    return `${uri}|${storedMode ?? -1}`;
  }

  static async ensureActivated(uri: string | undefined, storedMode?: number): Promise<void> {
    if (uri === undefined || uri === '') {
      throw new Error('本地来源缺少目录授权');
    }
    const cacheKey = LocalPermission.key(uri, storedMode);
    if (LocalPermission.activated.has(cacheKey)) {
      return;
    }
    let lastMessage = '';
    for (const mode of activationModes(storedMode)) {
      try {
        const policies: fileShare.PolicyInfo[] = [{ uri: uri, operationMode: mode }];
        await fileShare.activatePermission(policies);
        LocalPermission.activated.add(cacheKey);
        console.info(`激活本地目录授权成功: ${uri} mode=${mode}`);
        return;
      } catch (e) {
        lastMessage = (e as Error).message;
        console.warn(`激活本地目录授权失败: ${uri} mode=${mode} ${lastMessage}`);
      }
    }
    throw new Error(`本地目录授权已失效，请到来源设置重新授权（${lastMessage}）`);
  }

  static clearCache(uri: string): void {
    const prefix = `${uri}|`;
    const keys: string[] = [];
    LocalPermission.activated.forEach((key: string) => {
      if (key.startsWith(prefix)) {
        keys.push(key);
      }
    });
    for (const key of keys) {
      LocalPermission.activated.delete(key);
    }
  }
}
