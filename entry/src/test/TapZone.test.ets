import { describe, it, expect } from '@ohos/hypium';
import { tapZoneFor } from '../main/ets/utils/TapZone';

export default function tapZoneTest() {
  describe('TapZone', () => {
    it('splitsIntoThirds', 0, () => {
      expect(tapZoneFor(0, 300)).assertEqual('back');
      expect(tapZoneFor(100, 300)).assertEqual('toggle');
      expect(tapZoneFor(150, 300)).assertEqual('toggle');
      expect(tapZoneFor(200, 300)).assertEqual('forward');
      expect(tapZoneFor(300, 300)).assertEqual('forward');
    });

    it('fallsBackToToggleWhenWidthUnknown', 0, () => {
      expect(tapZoneFor(50, 0)).assertEqual('toggle');
    });
  });
}
