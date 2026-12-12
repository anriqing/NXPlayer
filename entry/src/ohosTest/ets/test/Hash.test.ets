import { describe, it, expect } from '@ohos/hypium';
import { sha1Hex, sha256Hex } from '../../../main/ets/utils/Hash';

export default function hashTest() {
  describe('Hash', () => {
    it('sha1', 0, async () => {
      const h = await sha1Hex('abc');
      expect(h).assertEqual('a9993e364706816aba3e25717850c26c9cd0d89d');
    });
    it('sha256', 0, async () => {
      const h = await sha256Hex('abc');
      expect(h).assertEqual('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    });
  });
}
