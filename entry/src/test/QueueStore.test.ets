import { describe, it, expect } from '@ohos/hypium';
import { QueueStore } from '../main/ets/service/play/QueueStore';

export default function queueStoreTest() {
  describe('QueueStore', () => {
    it('normalizesCorrupt', 0, () => {
      const snap = QueueStore.normalize(undefined);
      expect(snap.items.length).assertEqual(0);
      expect(snap.index).assertEqual(-1);
      const bad = QueueStore.normalize({ items: [{ sourceId: 'x' }], index: 99 });
      expect(bad.items.length).assertEqual(0);
      expect(bad.index).assertEqual(-1);
    });
    it('clampsIndex', 0, () => {
      const snap = QueueStore.normalize({
        items: [
          { sourceId: 's', path: 'a', name: 'a', size: 1 },
          { sourceId: 's', path: 'b', name: 'b', size: 2 }
        ],
        index: 99
      });
      expect(snap.index).assertEqual(1);
      const neg = QueueStore.normalize({
        items: [{ sourceId: 's', path: 'a', name: 'a', size: 1 }], index: -5
      });
      expect(neg.index).assertEqual(-1);
    });
  });
}
