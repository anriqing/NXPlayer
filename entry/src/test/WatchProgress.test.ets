import { describe, it, expect } from '@ohos/hypium';
import {
  ratioOf, remainingMs, isFinished, isContinueWatching, remainingLabel
} from '../main/ets/utils/WatchProgress';

export default function watchProgressTest() {
  describe('WatchProgress', () => {
    it('ratio', 0, () => {
      expect(ratioOf(250, 1000)).assertEqual(0.25);
      expect(ratioOf(-1, 1000)).assertEqual(0);
      expect(ratioOf(2000, 1000)).assertEqual(1);
      expect(ratioOf(1, 0)).assertEqual(0);
    });
    it('remaining', 0, () => {
      expect(remainingMs(250, 1000)).assertEqual(750);
      expect(remainingMs(2000, 1000)).assertEqual(0);
    });
    it('finishedAtMargin', 0, () => {
      expect(isFinished(970000, 1000000)).assertTrue();
      expect(isFinished(960000, 1000000)).assertTrue();
      expect(isFinished(900000, 1000000)).assertFalse();
      expect(isFinished(0, 0)).assertFalse();
    });
    it('continueWatching', 0, () => {
      expect(isContinueWatching(60000, 600000)).assertTrue();
      expect(isContinueWatching(5000, 600000)).assertFalse();
      expect(isContinueWatching(590000, 600000)).assertFalse();
    });
    it('labels', 0, () => {
      expect(remainingLabel(0, 1800000)).assertEqual('剩 30 分钟');
      expect(remainingLabel(0, 45000)).assertEqual('剩 45 秒');
      expect(remainingLabel(1799000, 1800000)).assertEqual('剩 1 秒');
    });
  });
}
