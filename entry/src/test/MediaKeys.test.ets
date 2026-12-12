import { describe, it, expect } from '@ohos/hypium';
import { mediaKey, metaKey } from '../main/ets/common/MediaKeys';

export default function mediaKeysTest() {
  describe('MediaKeys', () => {
    it('separatesWithNul', 0, () => {
      expect(mediaKey('s', 'a/b.mkv')).assertEqual(`s${String.fromCharCode(0)}a/b.mkv`);
      expect(metaKey('s', 'a/b.mkv', 10))
        .assertEqual(`s${String.fromCharCode(0)}a/b.mkv${String.fromCharCode(0)}10`);
    });
  });
}
