import { describe, it, expect } from '@ohos/hypium';
import { AppSettings } from '../main/ets/service/library/AppSettings';

export default function appSettingsTest() {
  describe('AppSettings', () => {
    it('defaultsWhenEmpty', 0, () => {
      const d = AppSettings.normalize(undefined);
      expect(d.coverFrameSeconds).assertEqual(10);
      expect(d.themeMode).assertEqual('system');
      expect(d.browseSortMode).assertEqual('name');
      expect(d.browseGridView).assertTrue();
      expect(d.browseOnlyPlayable).assertFalse();
      expect(d.doubleTapSeekMs).assertEqual(10000);
      expect(d.seekStepMs).assertEqual(10000);
      expect(d.defaultSpeed).assertEqual(1);
      expect(d.rememberSpeed).assertFalse();
      expect(d.autoPlayNext).assertTrue();
      expect(d.autoHideControlsMs).assertEqual(3000);
      expect(d.playerOrientation).assertEqual('auto');
    });

    it('keepsLegacyCoverSeconds', 0, () => {
      const d = AppSettings.normalize({ coverFrameSeconds: 42 });
      expect(d.coverFrameSeconds).assertEqual(42);
      expect(d.themeMode).assertEqual('system');
    });

    it('rejectsInvalidValues', 0, () => {
      const d = AppSettings.normalize({
        coverFrameSeconds: -1,
        themeMode: 'neon',
        browseSortMode: 'random',
        doubleTapSeekMs: 1234,
        seekStepMs: 0,
        defaultSpeed: 99,
        autoHideControlsMs: 1,
        playerOrientation: 'diagonal'
      });
      expect(d.coverFrameSeconds).assertEqual(10);
      expect(d.themeMode).assertEqual('system');
      expect(d.browseSortMode).assertEqual('name');
      expect(d.doubleTapSeekMs).assertEqual(10000);
      expect(d.seekStepMs).assertEqual(10000);
      expect(d.defaultSpeed).assertEqual(1);
      expect(d.autoHideControlsMs).assertEqual(3000);
      expect(d.playerOrientation).assertEqual('auto');
    });

    it('roundTripsValidValues', 0, () => {
      const d = AppSettings.normalize({
        coverFrameSeconds: 8,
        themeMode: 'dark',
        browseSortMode: 'mtime',
        browseGridView: false,
        browseOnlyPlayable: true,
        doubleTapSeekMs: 30000,
        seekStepMs: 15000,
        defaultSpeed: 1.25,
        rememberSpeed: true,
        autoPlayNext: false,
        autoHideControlsMs: 6000,
        playerOrientation: 'landscape'
      });
      expect(d.themeMode).assertEqual('dark');
      expect(d.browseSortMode).assertEqual('mtime');
      expect(d.browseGridView).assertFalse();
      expect(d.browseOnlyPlayable).assertTrue();
      expect(d.doubleTapSeekMs).assertEqual(30000);
      expect(d.seekStepMs).assertEqual(15000);
      expect(d.defaultSpeed).assertEqual(1.25);
      expect(d.rememberSpeed).assertTrue();
      expect(d.autoPlayNext).assertFalse();
      expect(d.autoHideControlsMs).assertEqual(6000);
      expect(d.playerOrientation).assertEqual('landscape');
    });
  });
}
