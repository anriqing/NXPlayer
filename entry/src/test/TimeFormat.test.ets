import { describe, it, expect } from '@ohos/hypium';
import { TimeFormat, TimeGroup } from '../main/ets/utils/TimeFormat';

export default function timeFormatTest() {
  describe('TimeFormat', () => {
    it('duration', 0, () => {
      expect(TimeFormat.duration(0)).assertEqual('0:00');
      expect(TimeFormat.duration(65000)).assertEqual('1:05');
      expect(TimeFormat.duration(3661000)).assertEqual('1:01:01');
      expect(TimeFormat.duration(-1)).assertEqual('--:--');
    });
    it('groupFor', 0, () => {
      const now = new Date(2026, 11, 12, 15, 0, 0).getTime();
      const today = now - 2 * 3600000;
      const yesterday = new Date(2026, 11, 11, 12, 0, 0).getTime();
      const thisWeek = new Date(2026, 11, 8, 12, 0, 0).getTime();
      const earlier = new Date(2026, 11, 1, 12, 0, 0).getTime();
      expect(TimeFormat.groupFor(today, now)).assertEqual(TimeGroup.TODAY);
      expect(TimeFormat.groupFor(yesterday, now)).assertEqual(TimeGroup.YESTERDAY);
      expect(TimeFormat.groupFor(thisWeek, now)).assertEqual(TimeGroup.THIS_WEEK);
      expect(TimeFormat.groupFor(earlier, now)).assertEqual(TimeGroup.EARLIER);
    });
    it('isNew', 0, () => {
      const now = Date.now();
      const baseline = now - 8 * 86400000;
      expect(TimeFormat.isNew(now - 86400000, baseline, now)).assertTrue();
      expect(TimeFormat.isNew(baseline - 86400000, baseline, now)).assertFalse();
      expect(TimeFormat.isNew(now - 10 * 86400000, 0, now)).assertFalse();
    });
  });
}
