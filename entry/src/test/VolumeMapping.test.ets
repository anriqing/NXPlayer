import { describe, it, expect } from '@ohos/hypium';
import { clampVolume, volumePercent } from '../main/ets/utils/VolumeMapping';

export default function volumeMappingTest() {
  describe('VolumeMapping', () => {
    it('clampsToDeviceRange', 0, () => {
      expect(clampVolume(-2, 0, 15)).assertEqual(0);
      expect(clampVolume(20, 0, 15)).assertEqual(15);
      expect(clampVolume(4.6, 0, 15)).assertEqual(5);
    });

    it('percentUsesFullDeviceRange', 0, () => {
      expect(volumePercent(0, 0, 15)).assertEqual(0);
      expect(volumePercent(5, 0, 15)).assertEqual(33);
      expect(volumePercent(15, 0, 15)).assertEqual(100);
      expect(volumePercent(8, 2, 10)).assertEqual(75);
    });

  });
}
