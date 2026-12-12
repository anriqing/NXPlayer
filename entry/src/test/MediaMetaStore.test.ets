import { describe, it, expect } from '@ohos/hypium';
import { MediaMetaStore } from '../main/ets/service/library/MediaMetaStore';

export default function mediaMetaStoreTest() {
  describe('MediaMetaStore', () => {
    it('putGetBySize', 0, () => {
      const store = new MediaMetaStore('');
      store.put('s', 'a.mkv', 10, { durationMs: 1000, width: 1920, height: 1080, updatedAt: 1 });
      expect(store.get('s', 'a.mkv', 10)?.durationMs).assertEqual(1000);
      expect(store.get('s', 'a.mkv', 11) === undefined).assertTrue();
    });
    it('removeBySource', 0, () => {
      const store = new MediaMetaStore('');
      store.put('s', 'a', 1, { durationMs: 1, updatedAt: 1 });
      store.put('t', 'b', 1, { durationMs: 1, updatedAt: 1 });
      store.removeBySource('s');
      expect(store.get('s', 'a', 1) === undefined).assertTrue();
      expect(store.get('t', 'b', 1)?.durationMs).assertEqual(1);
    });
    it('capsEntries', 0, () => {
      const store = new MediaMetaStore('');
      for (let i = 0; i < 5002; i++) {
        store.put('s', `f${i}`, 1, { durationMs: 1, updatedAt: i });
      }
      expect(store.size()).assertEqual(5000);
      expect(store.get('s', 'f0', 1) === undefined).assertTrue();
      expect(store.get('s', 'f5001', 1)?.durationMs).assertEqual(1);
    });
  });
}
