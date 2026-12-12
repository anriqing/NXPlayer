import { describe, it, expect } from '@ohos/hypium';
import { FavoritesStore, FavoriteEntry } from '../main/ets/service/library/FavoritesStore';

export default function favoritesStoreTest() {
  describe('FavoritesStore', () => {
    it('toggleAndDedupe', 0, () => {
      const store = new FavoritesStore('');
      const e: FavoriteEntry = {
        sourceId: 's', path: 'a.mkv', name: 'a.mkv', size: 1, addedAt: 10
      };
      expect(store.toggle(e)).assertTrue();
      expect(store.size()).assertEqual(1);
      expect(store.toggle(e)).assertFalse();
      expect(store.size()).assertEqual(0);
    });
    it('renameAndRemoveBySource', 0, () => {
      const store = new FavoritesStore('');
      store.add({ sourceId: 's', path: 'a.mkv', name: 'a.mkv', size: 1, addedAt: 10 });
      store.add({ sourceId: 't', path: 'b.mkv', name: 'b.mkv', size: 1, addedAt: 11 });
      store.renamePath('s', 'a.mkv', 'dir/b.mkv', 'b.mkv');
      expect(store.has('s', 'a.mkv')).assertFalse();
      expect(store.has('s', 'dir/b.mkv')).assertTrue();
      store.removeBySource('s');
      expect(store.size()).assertEqual(1);
    });
    it('sortsNewestFirst', 0, () => {
      const store = new FavoritesStore('');
      store.add({ sourceId: 's', path: 'old', name: 'old', size: 1, addedAt: 10 });
      store.add({ sourceId: 's', path: 'new', name: 'new', size: 1, addedAt: 20 });
      expect(store.list()[0].path).assertEqual('new');
    });
  });
}
