import { describe, it, expect } from '@ohos/hypium';
import { entryKey, mergeEntries, RecentEntry, visibleEntries } from '../main/ets/service/library/RecentAddedIndex';
import { MediaItem } from '../main/ets/model/Types';

function item(path: string, mtime: number): MediaItem {
  return {
    sourceId: 's1', path: path, name: path.substring(path.lastIndexOf('/') + 1),
    size: 100, isDir: false, mtime: mtime, playable: true
  };
}

export default function recentAddedIndexTest() {
  describe('RecentAddedIndex', () => {
    it('entryKeyUsesNulSeparator', 0, () => {
      expect(entryKey('s1', 'a.mkv')).assertEqual('s1' + String.fromCharCode(0) + 'a.mkv');
    });
    it('baselineMarksNoNew', 0, () => {
      const now = Date.now();
      const out = mergeEntries([], {
        sourceId: 's1',
        items: [item('a.mkv', now - 1000)],
        scanStart: now,
        baselineMode: true
      }, now);
      expect(out.length).assertEqual(1);
      expect(out[0].firstSeen).assertEqual(now);
      expect(out[0].missing).assertFalse();
    });
    it('newFileAfterBaseline', 0, () => {
      const now = Date.now();
      const old = mergeEntries([], {
        sourceId: 's1', items: [item('a.mkv', now - 10000)], scanStart: now - 10000, baselineMode: true
      }, now - 10000);
      const out = mergeEntries(old, {
        sourceId: 's1', items: [item('a.mkv', now - 10000), item('b.mkv', now)], scanStart: now, baselineMode: false
      }, now);
      const b = out.find((e) => e.name === 'b.mkv');
      expect(b?.firstSeen).assertEqual(now);
    });
    it('missingThenCleanup', 0, () => {
      const now = Date.now();
      const old = mergeEntries([], {
        sourceId: 's1', items: [item('a.mkv', now - 10 * 86400000)], scanStart: now - 10 * 86400000, baselineMode: true
      }, now - 10 * 86400000);
      const out = mergeEntries(old, { sourceId: 's1', items: [], scanStart: now, baselineMode: false }, now);
      expect(out.length).assertEqual(0);
    });
    it('hiddenPreserved', 0, () => {
      const now = Date.now();
      const old: RecentEntry[] = [{
        key: entryKey('s1', 'a.mkv'), sourceId: 's1', path: 'a.mkv', name: 'a.mkv', size: 100,
        firstSeen: now, lastSeen: now, missing: false, hidden: true
      }];
      const out = mergeEntries(old, {
        sourceId: 's1', items: [item('a.mkv', now)], scanStart: now, baselineMode: false
      }, now);
      expect(out[0].hidden).assertTrue();
      expect(visibleEntries(out, undefined, now, now - 86400000).length).assertEqual(0);
    });
  });
}
