import { describe, it, expect } from '@ohos/hypium';
import { matchEntries } from '../main/ets/utils/SearchMatch';
import { RecentEntry } from '../main/ets/model/Types';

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
        entry('v2.avi', false, false),
        entry('v3.mkv', false, false)
      ];
      expect(matchEntries(entries, 'v', { onlyPlayable: true, limit: 10 }).length).assertEqual(3);
      expect(matchEntries(entries, 'v', { onlyPlayable: false, limit: 2 }).length).assertEqual(2);
    });
  });
}
