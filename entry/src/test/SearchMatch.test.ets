import { describe, it, expect } from '@ohos/hypium';
import {
  matchEntries, matchesMediaItem, SearchFilters
} from '../main/ets/utils/SearchMatch';
import { PinyinText } from '../main/ets/utils/PinyinService';
import { MediaItem, RecentEntry } from '../main/ets/model/Types';

function entry(path: string, missing: boolean, hidden: boolean): RecentEntry {
  return {
    key: 'k' + path, sourceId: 's', path: path,
    name: path.substring(path.lastIndexOf('/') + 1), size: 1,
    firstSeen: 1, lastSeen: 1, missing: missing, hidden: hidden
  };
}

export default function searchMatchTest() {
  describe('SearchMatch', () => {
    it('matchesCaseInsensitiveAndMultiWord', 0, () => {
      const out = matchEntries([
        entry('Anime/One Piece 01.mkv', false, false),
        entry('Anime/Other 01.mkv', false, false)
      ], 'one PIECE', { onlyPlayable: false, limit: 10 });
      expect(out.length).assertEqual(1);
    });

    it('skipsHiddenAndMissing', 0, () => {
      const out = matchEntries([
        entry('a.mkv', true, false),
        entry('b.mkv', false, true),
        entry('c.mkv', false, false)
      ], '', { onlyPlayable: false, limit: 10 });
      expect(out.length).assertEqual(1);
      expect(out[0].name).assertEqual('c.mkv');
    });

    it('appliesOnlyPlayableAndLimit', 0, () => {
      const entries: RecentEntry[] = [
        entry('v0.mkv', false, false),
        entry('v1.mkv', false, false),
        entry('v2.iso', false, false),
        entry('v3.mkv', false, false)
      ];
      expect(matchEntries(entries, 'v', { onlyPlayable: true, limit: 10 }).length).assertEqual(3);
      expect(matchEntries(entries, 'v', { onlyPlayable: false, limit: 2 }).length).assertEqual(2);
    });

    it('pinyinAndInitials', 0, () => {
      const text: Map<string, PinyinText> = new Map();
      text.set(`s${String.fromCharCode(0)}x/兄弟连.mkv`,
        { pinyin: 'xiongdilian', initials: 'xdl' });
      const entries: RecentEntry[] = [{
        key: `s${String.fromCharCode(0)}x/兄弟连.mkv`, sourceId: 's',
        path: 'x/兄弟连.mkv', name: '兄弟连.mkv', size: 1, firstSeen: 1, lastSeen: 1
      }];
      expect(matchEntries(entries, 'xdl', { onlyPlayable: false, limit: 10 }, text).length)
        .assertEqual(1);
      expect(matchEntries(entries, 'xiongdi', { onlyPlayable: false, limit: 10 }, text).length)
        .assertEqual(1);
    });

    it('filtersTypeDurationDateSource', 0, () => {
      const now = Date.now();
      const item: RecentEntry = {
        key: `s${String.fromCharCode(0)}a.mkv`, sourceId: 's', path: 'a.mkv',
        name: 'a.mkv', size: 1, firstSeen: now, lastSeen: now, modified: now,
        durationMs: 40 * 60000
      };
      const filters: SearchFilters = {
        types: ['mkv'], durations: ['30-60'], date: 'today', sourceIds: ['s'],
        onlyPlayable: true
      };
      expect(matchEntries([item], '', { onlyPlayable: true, limit: 10, filters }).length)
        .assertEqual(1);
      const wrong: SearchFilters = {
        types: ['mp4'], durations: ['30-60'], date: 'today', sourceIds: ['s'],
        onlyPlayable: true
      };
      expect(matchEntries([item], '', { onlyPlayable: true, limit: 10, filters: wrong }).length)
        .assertEqual(0);
    });

    it('matchesMediaItemByPinyinAndSubsequence', 0, () => {
      const item: MediaItem = {
        sourceId: 's', path: 'x/兄弟连.mkv', name: '兄弟连.mkv', size: 1,
        isDir: false, playable: true
      };
      expect(matchesMediaItem(item, '兄弟')).assertTrue();
      expect(matchesMediaItem(item, '兄弟连')).assertTrue();
      expect(matchesMediaItem(item, '不存在')).assertFalse();
    });
  });
}
