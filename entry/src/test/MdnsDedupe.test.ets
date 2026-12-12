import { describe, it, expect } from '@ohos/hypium';
import { MdnsDiscovery, DiscoveredServer } from '../main/ets/service/smb/MdnsDiscovery';

export default function mdnsDedupeTest() {
  describe('MdnsDedupe', () => {
    it('keepsFirstPerHostPort', 0, () => {
      const list: DiscoveredServer[] = [
        { name: 'nas', host: '192.168.1.2', port: 445 },
        { name: 'nas-2', host: '192.168.1.2', port: 445 },
        { name: 'other', host: '192.168.1.3', port: 445 }
      ];
      const out = MdnsDiscovery.dedupe(list);
      expect(out.length).assertEqual(2);
      expect(out[0].name).assertEqual('nas');
      expect(out[1].host).assertEqual('192.168.1.3');
    });
  });
}
