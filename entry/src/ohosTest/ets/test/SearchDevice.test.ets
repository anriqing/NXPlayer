import { describe, it, expect } from '@ohos/hypium';
import { PinyinService } from '../../../main/ets/utils/PinyinService';

export default function searchDeviceTest() {
  describe('SearchDevice', () => {
    it('pinyinSupportsOrDegrades', 0, () => {
      const supported = PinyinService.isSupported();
      const text = PinyinService.transform('兄弟连');
      if (supported) {
        expect(text.pinyin.length > 0).assertTrue();
      } else {
        expect(text.pinyin).assertEqual('');
      }
    });
  });
}
