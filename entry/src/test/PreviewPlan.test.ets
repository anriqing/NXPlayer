import { describe, it, expect } from '@ohos/hypium';
import {
  indexFor, isPreviewMetaCompatible, planFor, PREVIEW_PLAN_VERSION, PreviewMeta, timeForIndex
} from '../main/ets/utils/PreviewPlan';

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

    it('rejectsShortOrStaleCacheMeta', 0, () => {
      const plan = planFor(7200000);
      const good: PreviewMeta = {
        version: PREVIEW_PLAN_VERSION, durationMs: 7200000,
        count: plan.count, intervalMs: plan.intervalMs
      };
      expect(isPreviewMetaCompatible(good, 7200000, plan)).assertTrue();
      expect(isPreviewMetaCompatible(good, 30000, plan)).assertFalse();
      const staleDuration: PreviewMeta = {
        version: PREVIEW_PLAN_VERSION, durationMs: 30000,
        count: plan.count, intervalMs: plan.intervalMs
      };
      expect(isPreviewMetaCompatible(staleDuration, 7200000, plan)).assertFalse();
      const oldVersion: PreviewMeta = {
        version: 1, durationMs: 7200000,
        count: plan.count, intervalMs: plan.intervalMs
      };
      expect(isPreviewMetaCompatible(oldVersion, 7200000, plan)).assertFalse();
      expect(isPreviewMetaCompatible(undefined, 7200000, plan)).assertFalse();
    });
  });
}
