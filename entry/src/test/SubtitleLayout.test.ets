import { describe, it, expect } from '@ohos/hypium';
import { subtitleBottomVp, subtitleFontVp } from '../main/ets/utils/SubtitleLayout';

export default function subtitleLayoutTest() {
  describe('SubtitleLayout', () => {
    it('mapsFontScalesToVp', 0, () => {
      expect(subtitleFontVp('small')).assertEqual(16);
      expect(subtitleFontVp('medium')).assertEqual(20);
      expect(subtitleFontVp('large')).assertEqual(26);
      expect(subtitleFontVp('xlarge')).assertEqual(32);
    });

    it('mapsBottomGapToBaseVp', 0, () => {
      expect(subtitleBottomVp('low', false, false)).assertEqual(40);
      expect(subtitleBottomVp('medium', false, false)).assertEqual(88);
      expect(subtitleBottomVp('high', false, false)).assertEqual(136);
    });

    it('raisesBottomWhenControlsVisibleAndUnlocked', 0, () => {
      expect(subtitleBottomVp('low', true, false)).assertEqual(180);
      expect(subtitleBottomVp('medium', true, false)).assertEqual(180);
      expect(subtitleBottomVp('high', true, false)).assertEqual(180);
    });

    it('keepsBaseWhenLockedEvenWithControlsVisible', 0, () => {
      expect(subtitleBottomVp('low', true, true)).assertEqual(40);
      expect(subtitleBottomVp('medium', true, true)).assertEqual(88);
      expect(subtitleBottomVp('high', true, true)).assertEqual(136);
      expect(subtitleBottomVp('low', false, true)).assertEqual(40);
    });
  });
}
