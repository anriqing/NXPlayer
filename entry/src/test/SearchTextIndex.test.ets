import { describe, it, expect } from '@ohos/hypium';
import { SearchTextIndex, SearchToken } from '../main/ets/service/library/SearchTextIndex';
import { RecentEntry } from '../main/ets/model/Types';

function entry(path: string, name: string): RecentEntry {
  return {
    key: `s${String.fromCharCode(0)}${path}`,
    sourceId: 's',
    path: path,
    name: name,
    size: 1,
    firstSeen: 1,
    lastSeen: 1
  };
}

export default function searchTextIndexTest() {
  describe('SearchTextIndex', () => {
    it('putAndMap', 0, () => {
      const index = new SearchTextIndex('');
      index.put('s', 'a.mkv', { pinyin: 'xiongdi', initials: 'xd' });
      expect(index.get('s', 'a.mkv')?.pinyin).assertEqual('xiongdi');
      expect(index.map().size).assertEqual(1);
    });
    it('ensureCachesAndReportsProgress', 0, async () => {
      const index = new SearchTextIndex('');
      const token = new SearchToken();
      let progress = 0;
      await index.ensure([entry('a', '兄弟连')], (done: number) => {
        progress = done;
      }, token);
      expect(progress).assertEqual(1);
      expect(index.get('s', 'a') !== undefined).assertTrue();
    });
  });
}
