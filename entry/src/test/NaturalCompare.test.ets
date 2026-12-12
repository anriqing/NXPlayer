import { describe, it, expect } from '@ohos/hypium';
import { naturalCompare } from '../main/ets/utils/NaturalCompare';

export default function naturalCompareTest() {
  describe('NaturalCompare', () => {
    it('numericAware', 0, () => {
      expect(naturalCompare('ep2', 'ep10') < 0).assertTrue();
      expect(naturalCompare('ep10', 'ep2') > 0).assertTrue();
      expect(naturalCompare('abc', 'abc')).assertEqual(0);
    });
  });
}
