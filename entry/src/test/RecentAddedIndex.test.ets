import { describe, it, expect } from '@ohos/hypium';
import {
  entryKey, groupEntries, isEntryNew, mergeEntries, RecentEntry, visibleEntries
} from '../main/ets/service/library/RecentAddedIndex';
import { MediaItem } from '../main/ets/model/Types';
import { TimeGroup } from '../main/ets/utils/TimeFormat';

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
    it('recentlyMissingRetained', 0, () => {
      const now = Date.now();
      const t0 = now - 86400000;
      const old = mergeEntries([], {
        sourceId: 's1', items: [item('a.mkv', t0)], scanStart: t0, baselineMode: true
      }, t0);
      const out = mergeEntries(old, { sourceId: 's1', items: [], scanStart: now, baselineMode: false }, now);
      expect(out.length).assertEqual(1);
      expect(out[0].missing).assertTrue();
    });
    it('baselineNoNew', 0, () => {
      const now = Date.now();
      const out = mergeEntries([], {
        sourceId: 's1', items: [item('a.mkv', now)], scanStart: now, baselineMode: true
      }, now);
      expect(isEntryNew(out[0], now + 1, now)).assertFalse();
    });
    it('existingFirstSeenPreserved', 0, () => {
      const now = Date.now();
      const t0 = now - 10000;
      const first = mergeEntries([], {
        sourceId: 's1', items: [item('a.mkv', t0)], scanStart: t0, baselineMode: true
      }, t0);
      const second = mergeEntries(first, {
        sourceId: 's1', items: [item('a.mkv', t0 + 1000)], scanStart: now, baselineMode: false
      }, now);
      expect(second[0].firstSeen).assertEqual(t0);
    });
    it('groupEntriesWiring', 0, () => {
      const now = Date.now();
      const today: RecentEntry = {
        key: entryKey('s1', 'today.mkv'), sourceId: 's1', path: 'today.mkv', name: 'today.mkv',
        size: 1, firstSeen: now, lastSeen: now
      };
      const yesterday: RecentEntry = {
        key: entryKey('s1', 'yesterday.mkv'), sourceId: 's1', path: 'yesterday.mkv',
        name: 'yesterday.mkv', size: 1, firstSeen: now - 86400000, lastSeen: now - 86400000
      };
      const groups = groupEntries([today, yesterday], now);
      const todayBucket = groups.get(TimeGroup.TODAY);
      const yesterdayBucket = groups.get(TimeGroup.YESTERDAY);
      expect(todayBucket?.length).assertEqual(1);
      expect(yesterdayBucket?.length).assertEqual(1);
      expect(todayBucket !== undefined ? todayBucket[0].name : '').assertEqual('today.mkv');
      expect(yesterdayBucket !== undefined ? yesterdayBucket[0].name : '').assertEqual('yesterday.mkv');
    });
    it('isEntryNewFalseForMissing', 0, () => {
      const now = Date.now();
      const entry: RecentEntry = {
        key: entryKey('s1', 'gone.mkv'), sourceId: 's1', path: 'gone.mkv', name: 'gone.mkv',
        size: 1, firstSeen: now, lastSeen: now, missing: true
      };
      expect(isEntryNew(entry, now - 86400000, now)).assertFalse();
    });
    it('partialScanKeepsUnseenEntry', 0, () => {
      const now = Date.now();
      const t0 = now - 10000;
      const old = mergeEntries([], {
        sourceId: 's1',
        items: [item('a.mkv', t0), item('b.mkv', t0)],
        scanStart: t0,
        baselineMode: true
      }, t0);
      const aLastSeen = old.find((e) => e.name === 'a.mkv')?.lastSeen;
      const out = mergeEntries(old, {
        sourceId: 's1',
        items: [item('b.mkv', t0)], // a.mkv not seen because the scan was partial
        scanStart: now,
        baselineMode: false,
        partial: true
      }, now);
      const a = out.find((e) => e.name === 'a.mkv');
      expect(a !== undefined).assertTrue();
      expect(a?.missing).assertFalse();
      expect(a?.lastSeen).assertEqual(aLastSeen);
      expect(out.find((e) => e.name === 'b.mkv')?.lastSeen).assertEqual(now);
    });
  });
}
