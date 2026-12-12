import { describe, it, expect } from '@ohos/hypium';
import { LibraryStore } from '../main/ets/service/library/LibraryStore';

export default function libraryStoreTest() {
  describe('LibraryStore', () => {
    it('evictsBeyondTwenty', 0, () => {
      const store = new LibraryStore();
      for (let i = 0; i < 25; i++) {
        store.put(`k${i}`, []);
      }
      expect(store.cacheSize()).assertEqual(20);
      expect(store.get('k0')).assertUndefined();
      expect(store.get('k24')).assertDeepEquals([]);
    });
  });
}
