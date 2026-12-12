import { describe, it, expect } from '@ohos/hypium';

export default function smokeTest() {
  describe('SmokeTest', () => {
    it('arithmeticWorks', 0, () => {
      expect(1 + 1).assertEqual(2);
    });
  });
}
