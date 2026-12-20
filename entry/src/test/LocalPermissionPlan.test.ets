import { describe, it, expect } from '@ohos/hypium';
import {
  activationModes, OP_READ, OP_WRITE, OP_CREATE, OP_DELETE, OP_RENAME
} from '../main/ets/utils/LocalPermissionPlan';

export default function localPermissionPlanTest() {
  describe('LocalPermissionPlan', () => {
    it('usesStoredModeFirstThenNarrowerFallbacks', 0, () => {
      const all = OP_READ | OP_WRITE | OP_CREATE | OP_DELETE | OP_RENAME;
      const modes = activationModes(all);
      expect(modes.length).assertEqual(3);
      expect(modes[0]).assertEqual(all);
      expect(modes[1]).assertEqual(OP_READ | OP_WRITE);
      expect(modes[2]).assertEqual(OP_READ);
    });

    it('handlesReadOnlyMode', 0, () => {
      const modes = activationModes(OP_READ);
      expect(modes.length).assertEqual(1);
      expect(modes[0]).assertEqual(OP_READ);
    });

    it('legacySourcesTryReadWriteThenRead', 0, () => {
      const modes = activationModes(undefined);
      expect(modes.length).assertEqual(2);
      expect(modes[0]).assertEqual(OP_READ | OP_WRITE);
      expect(modes[1]).assertEqual(OP_READ);
    });

    it('deduplicatesWriteOnlyFallback', 0, () => {
      const modes = activationModes(OP_WRITE);
      expect(modes.length).assertEqual(1);
      expect(modes[0]).assertEqual(OP_WRITE);
    });
  });
}
