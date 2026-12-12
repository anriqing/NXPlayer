import { mdns } from '@kit.NetworkKit';
import { common } from '@kit.AbilityKit';

export interface DiscoveredServer {
  name: string;
  host: string;
  port: number;
}

// Best-effort LAN discovery for servers that advertise SMB over mDNS. Servers
// that do not broadcast are added manually by the user.
export class MdnsDiscovery {
  static dedupe(list: DiscoveredServer[]): DiscoveredServer[] {
    const seen: Set<string> = new Set();
    const out: DiscoveredServer[] = [];
    for (const item of list) {
      const key = `${item.host}:${item.port}`;
      if (seen.has(key)) {
        continue;
      }
      seen.add(key);
      out.push(item);
    }
    return out;
  }

  static async discover(ctx: common.UIAbilityContext,
    timeoutMs: number = 5000): Promise<DiscoveredServer[]> {
    const found: DiscoveredServer[] = [];
    let service: mdns.DiscoveryService | undefined = undefined;
    try {
      service = mdns.createDiscoveryService(ctx, '_smb._tcp');
      service.on('serviceFound', (info: mdns.LocalServiceInfo) => {
        mdns.resolveLocalService(ctx, info).then((resolved: mdns.LocalServiceInfo) => {
          const host = resolved.host === undefined ? '' : resolved.host.address;
          if (host === '') {
            return;
          }
          found.push({
            name: resolved.serviceName === '' ? host : resolved.serviceName,
            host: host,
            port: resolved.port === undefined ? 445 : resolved.port
          });
        }).catch((err: Error) => {
          console.warn(`解析 mDNS 服务失败: ${err.message}`);
        });
      });
      service.startSearchingMDNS();
      await new Promise<void>((resolve) => setTimeout(resolve, timeoutMs));
    } catch (e) {
      console.warn(`mDNS 发现失败: ${(e as Error).message}`);
    } finally {
      if (service !== undefined) {
        try {
          service.stopSearchingMDNS();
        } catch (e) {
          // Discovery may already be stopped.
        }
      }
    }
    return MdnsDiscovery.dedupe(found);
  }
}
