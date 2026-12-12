import { describe, it, expect } from '@ohos/hypium';
import { indexFor, planFor, timeForIndex } from '../main/ets/utils/PreviewPlan';

export default function previewPlanTest() {
  describe('PreviewPlan', () => {
    it('zeroDuration', 0, () => {
      expect(planFor(0).count).assertEqual(0);
    });

    it('shortVideoOnePerSecond', 0, () => {
      const plan = planFor(10000);
      expect(plan.count).assertEqual(10);
      expect(plan.intervalMs).assertEqual(1000);
    });

    it('longVideoSixtyFrames', 0, () => {
      const plan = planFor(7200000);
      expect(plan.count).assertEqual(60);
      expect(plan.intervalMs).assertEqual(120000);
    });

    it('indexClamped', 0, () => {
      const plan = planFor(60000);
      expect(indexFor(-1, plan)).assertEqual(0);
      expect(indexFor(99999999, plan)).assertEqual(59);
      expect(timeForIndex(0, plan)).assertEqual(0);
    });
  });
}
