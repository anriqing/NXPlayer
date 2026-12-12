import { describe, it, expect } from '@ohos/hypium';
import { shouldScan } from '../main/ets/service/library/ScanPolicy';
import { Limits } from '../main/ets/common/Constants';

export default function scanPolicyTest() {
  describe('ScanPolicy', () => {
    const now = 1000000000;
    it('forceAlways', 0, () => {
      expect(shouldScan(now, true, now, true)).assertTrue();
      expect(shouldScan(now, false, now, true)).assertTrue();
    });
    it('incrementalWindow', 0, () => {
      expect(shouldScan(now - 1000, true, now, false)).assertFalse();
      expect(shouldScan(now - Limits.INCREMENTAL_MIN_INTERVAL_MS, true, now, false)).assertTrue();
    });
    it('partialRetryWindow', 0, () => {
      expect(shouldScan(now - 1000, false, now, false)).assertFalse();
      expect(shouldScan(now - 120000, false, now, false)).assertTrue();
      expect(shouldScan(0, false, now, false)).assertTrue();
    });
  });
}
