import { describe, it, expect } from '@ohos/hypium';
import { shouldReconnect, reconnectDelayMs } from '../main/ets/service/play/ReconnectPolicy';

export default function reconnectPolicyTest() {
  describe('ReconnectPolicy', () => {
    it('retriesMidPlaybackTwice', 0, () => {
      expect(shouldReconnect(0, true, 5400100)).assertTrue();
      expect(shouldReconnect(1, true, 5400100)).assertTrue();
      expect(shouldReconnect(2, true, 5400100)).assertFalse();
    });
    it('doesNotRetryInitialOpenOrCodec', 0, () => {
      expect(shouldReconnect(0, false, 5400100)).assertFalse();
      expect(shouldReconnect(0, true, 5400106)).assertFalse();
    });
    it('backsOff', 0, () => {
      expect(reconnectDelayMs(1)).assertEqual(1000);
      expect(reconnectDelayMs(2)).assertEqual(3000);
    });
  });
}
