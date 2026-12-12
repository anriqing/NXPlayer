import { describe, it, expect } from '@ohos/hypium';
import { ThumbPolicy, ThumbToken } from '../main/ets/service/thumb/ThumbPolicy';

export default function thumbPolicyTest() {
  describe('ThumbPolicy', () => {
    it('allowsTwoLocalJobs', 0, () => {
      expect(ThumbPolicy.canStart('local', 0, 0, 0, false)).assertTrue();
      expect(ThumbPolicy.canStart('local', 1, 1, 0, false)).assertTrue();
      expect(ThumbPolicy.canStart('local', 2, 2, 0, false)).assertFalse();
    });
    it('allowsOneSmbJob', 0, () => {
      expect(ThumbPolicy.canStart('smb', 0, 0, 0, false)).assertTrue();
      expect(ThumbPolicy.canStart('smb', 1, 0, 1, false)).assertFalse();
      // A local job can still run beside one SMB job, up to the global cap.
      expect(ThumbPolicy.canStart('local', 1, 0, 1, false)).assertTrue();
      expect(ThumbPolicy.canStart('local', 2, 1, 1, false)).assertFalse();
    });
    it('forcesOneJobWhilePlaying', 0, () => {
      expect(ThumbPolicy.canStart('local', 0, 0, 0, true)).assertTrue();
      expect(ThumbPolicy.canStart('smb', 1, 0, 1, true)).assertFalse();
    });
    it('tokenCancels', 0, () => {
      const token = new ThumbToken();
      expect(token.cancelled).assertFalse();
      token.cancel();
      expect(token.cancelled).assertTrue();
    });
  });
}
