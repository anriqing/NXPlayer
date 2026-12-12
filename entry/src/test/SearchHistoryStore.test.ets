import { describe, it, expect } from '@ohos/hypium';
import { SearchHistoryStore } from '../main/ets/service/library/SearchHistoryStore';

export default function searchHistoryStoreTest() {
  describe('SearchHistoryStore', () => {
    it('dedupesAndCaps', 0, () => {
      const store = new SearchHistoryStore('');
      store.add('兄弟连');
      store.add('MKV');
      store.add('兄弟连');
      expect(store.list().length).assertEqual(2);
      expect(store.list()[0].query).assertEqual('兄弟连');
      for (let i = 0; i < 25; i++) {
        store.add(`q${i}`);
      }
      expect(store.list().length).assertEqual(20);
    });
    it('removesAndClears', 0, () => {
      const store = new SearchHistoryStore('');
      store.add('a');
      store.add('b');
      store.remove('a');
      expect(store.list().length).assertEqual(1);
      store.clear();
      expect(store.list().length).assertEqual(0);
    });
  });
}
