import { describe, it, expect } from '@ohos/hypium';
import { initialsOf, stripPinyin } from '../main/ets/utils/PinyinService';

export default function pinyinSearchTest() {
  describe('PinyinSearch', () => {
    it('stripsTonesAndSeparators', 0, () => {
      expect(stripPinyin('xiōng dì lián')).assertEqual('xiongdilian');
    });
    it('initialsFromSyllables', 0, () => {
      expect(initialsOf('xiōng dì lián')).assertEqual('xdl');
      expect(initialsOf('xiongdi')).assertEqual('x');
    });
  });
}
