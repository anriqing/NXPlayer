import { describe, it, expect, beforeEach, afterEach } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { SubtitlePrefsStore } from '../../../main/ets/service/subtitle/SubtitlePrefsStore';
import { SubtitlePreference } from '../../../main/ets/service/subtitle/SubtitleTypes';

function filesDir(): string {
  return abilityDelegatorRegistry.getAbilityDelegator().getAppContext().filesDir;
}

function testDir(): string {
  return `${filesDir()}/test_subtitle_prefs`;
}

function testPath(): string {
  return `${testDir()}/subtitle-prefs.json`;
}

function resetDir(dir: string): void {
  try {
    if (fs.accessSync(dir)) {
      fs.rmdirSync(dir);
    }
  } catch (e) {
    // Best effort: a missing or partially removed directory is fine; the
    // store recreates it on save and starts from an empty map either way.
  }
}

function prefWithOffset(offsetMs: number, updatedAt: number): SubtitlePreference {
  return {
    subtitle: { kind: 'embedded', trackIndex: 2 },
    offsetMs: offsetMs,
    updatedAt: updatedAt
  };
}

export default function subtitlePrefsStoreTest() {
  describe('SubtitlePrefsStore', () => {
    beforeEach(() => {
      resetDir(testDir());
    });
    afterEach(() => {
      resetDir(testDir());
    });

    it('putAndGetRoundTrip', 0, () => {
      const store = new SubtitlePrefsStore(testPath());
      store.load();
      const pref: SubtitlePreference = {
        subtitle: { kind: 'external', path: '/videos/movie.zh.srt' },
        offsetMs: 1500,
        audio: { trackIndex: 1, language: 'zh', name: 'Chinese' },
        updatedAt: 0
      };
      store.put('src1', '/videos/movie.mkv', 100, pref);
      const got = store.get('src1', '/videos/movie.mkv', 100);
      expect(got !== undefined).assertTrue();
      expect(got?.offsetMs).assertEqual(1500);
      expect((got?.updatedAt ?? 0) > 0).assertTrue();
      expect(got?.subtitle.kind).assertEqual('external');
      expect(got?.audio?.trackIndex).assertEqual(1);
    });

    it('overwrite', 0, () => {
      const store = new SubtitlePrefsStore(testPath());
      store.load();
      store.put('src1', '/videos/a.mp4', 10, prefWithOffset(500, 100));
      store.put('src1', '/videos/a.mp4', 10, {
        subtitle: { kind: 'off' },
        offsetMs: 2000,
        updatedAt: 200
      });
      const got = store.get('src1', '/videos/a.mp4', 10);
      expect(got?.offsetMs).assertEqual(2000);
      expect(got?.subtitle.kind).assertEqual('off');
      expect(got?.updatedAt).assertEqual(200);
    });

    it('remove', 0, () => {
      const store = new SubtitlePrefsStore(testPath());
      store.load();
      store.put('src1', '/videos/a.mp4', 10, prefWithOffset(500, 100));
      store.remove('src1', '/videos/a.mp4', 10);
      expect(store.get('src1', '/videos/a.mp4', 10) === undefined).assertTrue();
    });

    it('sizeChangeSeparateKey', 0, () => {
      const store = new SubtitlePrefsStore(testPath());
      store.load();
      store.put('src1', '/videos/a.mp4', 10, prefWithOffset(500, 100));
      expect(store.get('src1', '/videos/a.mp4', 11) === undefined).assertTrue();
      store.put('src1', '/videos/a.mp4', 11, prefWithOffset(900, 200));
      expect(store.get('src1', '/videos/a.mp4', 10)?.offsetMs).assertEqual(500);
      expect(store.get('src1', '/videos/a.mp4', 11)?.offsetMs).assertEqual(900);
    });

    it('corruptFileLoadsEmpty', 0, () => {
      fs.mkdirSync(testDir(), true);
      const file = fs.openSync(testPath(),
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, '{not valid json');
      fs.closeSync(file);
      const store = new SubtitlePrefsStore(testPath());
      store.load();
      expect(store.get('src1', '/videos/a.mp4', 10) === undefined).assertTrue();
      store.put('src1', '/videos/a.mp4', 10, prefWithOffset(300, 100));
      expect(store.get('src1', '/videos/a.mp4', 10)?.offsetMs).assertEqual(300);
    });

    it('prunesTo1000KeepingNewest', 0, () => {
      const store = new SubtitlePrefsStore(testPath());
      store.load();
      for (let i = 1; i <= 1001; i++) {
        store.put('src', `/videos/v${i}.mp4`, i, prefWithOffset(i, i));
      }
      expect(store.get('src', '/videos/v1.mp4', 1) === undefined).assertTrue();
      expect(store.get('src', '/videos/v2.mp4', 2)?.offsetMs).assertEqual(2);
      expect(store.get('src', '/videos/v1001.mp4', 1001)?.offsetMs).assertEqual(1001);
    });

    it('reloadFromDiskPersists', 0, () => {
      const first = new SubtitlePrefsStore(testPath());
      first.load();
      first.put('src1', '/videos/a.mp4', 10, prefWithOffset(1200, 500));
      first.put('src2', '/videos/b.mp4', 20, {
        subtitle: { kind: 'auto' },
        offsetMs: -500,
        updatedAt: 600
      });
      first.remove('src2', '/videos/b.mp4', 20);
      first.save();
      const second = new SubtitlePrefsStore(testPath());
      second.load();
      const got = second.get('src1', '/videos/a.mp4', 10);
      expect(got?.offsetMs).assertEqual(1200);
      expect(got?.updatedAt).assertEqual(500);
      expect(got?.subtitle.kind).assertEqual('embedded');
      expect(second.get('src2', '/videos/b.mp4', 20) === undefined).assertTrue();
    });
  });
}
