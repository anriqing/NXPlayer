import { describe, it, expect } from '@ohos/hypium';
import { filterMediaItems, sortMediaItems } from '../main/ets/utils/MediaSort';
import { MediaItem } from '../main/ets/model/Types';

function item(name: string, isDir: boolean, size: number, mtime: number, playable: boolean): MediaItem {
  return {
    sourceId: 's', path: name, name: name, size: size, isDir: isDir,
    mtime: mtime, playable: playable
  };
}

export default function mediaSortTest() {
  describe('MediaSort', () => {
    it('foldersFirstAndNatural', 0, () => {
      const out = sortMediaItems([
        item('ep10.mkv', false, 10, 1, true),
        item('ep2.mkv', false, 20, 2, true),
        item('b', true, 0, 3, false),
        item('a', true, 0, 4, false)
      ], 'name');
      expect(out[0].name).assertEqual('a');
      expect(out[1].name).assertEqual('b');
      expect(out[2].name).assertEqual('ep2.mkv');
    });

    it('sortsByMtimeAndSize', 0, () => {
      const items = [
        item('a', false, 10, 1, true),
        item('b', false, 30, 2, true)
      ];
      expect(sortMediaItems(items, 'mtime')[0].name).assertEqual('b');
      expect(sortMediaItems(items, 'size')[0].name).assertEqual('b');
    });

    it('filtersUnplayable', 0, () => {
      const out = filterMediaItems([
        item('a', false, 1, 1, true),
        item('b', false, 1, 1, false)
      ], true);
      expect(out.length).assertEqual(1);
    });
  });
}
