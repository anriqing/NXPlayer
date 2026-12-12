import { describe, it, expect } from '@ohos/hypium';
import { PlaybackPrefsStore } from '../main/ets/service/play/PlaybackPrefsStore';

export default function playbackPrefsStoreTest() {
  describe('PlaybackPrefsStore', () => {
    it('clampsSpeed', 0, () => {
      const store = new PlaybackPrefsStore('');
      store.put('s', 'a', 9);
      expect(store.get('s', 'a')).assertEqual(4);
      store.put('s', 'b', 0.1);
      expect(store.get('s', 'b')).assertEqual(0.25);
      store.put('s', 'c', 1.3);
      expect(store.get('s', 'c')).assertEqual(1.25);
    });
    it('renamePath', 0, () => {
      const store = new PlaybackPrefsStore('');
      store.put('s', 'a', 1.5);
      store.renamePath('s', 'a', 'b');
      expect(store.get('s', 'a') === undefined).assertTrue();
      expect(store.get('s', 'b')).assertEqual(1.5);
    });
  });
}
