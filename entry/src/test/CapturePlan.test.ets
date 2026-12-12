import { describe, it, expect } from '@ohos/hypium';
import { CaptureService } from '../main/ets/service/media/CaptureService';

export default function capturePlanTest() {
  describe('CapturePlan', () => {
    it('plansThreeSecondsAtFiveFps', 0, () => {
      const plan = CaptureService.gifPlan(10000, 20000);
      expect(plan.positions.length).assertEqual(15);
      expect(plan.positions[0]).assertEqual(10000);
      expect(plan.positions[14]).assertEqual(12800);
    });
    it('truncatesAtEnd', 0, () => {
      const plan = CaptureService.gifPlan(19000, 20000);
      expect(plan.positions.length).assertEqual(5);
      expect(plan.positions[plan.positions.length - 1] < 20000).assertTrue();
    });
    it('handlesZeroDuration', 0, () => {
      const plan = CaptureService.gifPlan(0, 0);
      expect(plan.positions.length).assertEqual(1);
    });
  });
}
