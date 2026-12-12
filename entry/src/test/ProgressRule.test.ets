import { describe, it, expect } from '@ohos/hypium';
import { shouldResume } from '../main/ets/service/play/ProgressStore';

export default function progressRuleTest() {
  describe('ProgressRule', () => {
    it('resumeMiddle', 0, () => {
      expect(shouldResume(60000, 600000)).assertTrue();
    });
    it('tooEarly', 0, () => {
      expect(shouldResume(5000, 600000)).assertFalse();
    });
    it('nearEnd', 0, () => {
      expect(shouldResume(590000, 600000)).assertFalse();
    });
    it('exactlyMinPosition', 0, () => {
      expect(shouldResume(10000, 600000)).assertTrue();
    });
    it('exactlyEndMargin', 0, () => {
      expect(shouldResume(570000, 600000)).assertTrue();
    });
    it('zeroDuration', 0, () => {
      expect(shouldResume(30000, 0)).assertFalse();
    });
  });
}
