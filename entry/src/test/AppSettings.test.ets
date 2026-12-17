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
      expect(d.subtitleFontScale).assertEqual('medium');
      expect(d.subtitleColor).assertEqual('white');
      expect(d.subtitleOutline).assertTrue();
      expect(d.subtitleBackground).assertEqual('translucent');
      expect(d.subtitleBottomGap).assertEqual('medium');
      expect(d.autoLoadSubtitle).assertTrue();
      expect(d.gestureGuideSeen).assertFalse();
      expect(d.privacyAccepted).assertFalse();
    });

    it('privacyConsentDefaultsFalseAndRoundTrips', 0, () => {
      expect(AppSettings.normalize(undefined).privacyAccepted).assertFalse();
      expect(AppSettings.normalize({ privacyAccepted: true }).privacyAccepted).assertTrue();
      const s = new AppSettings('fake/settings.json');
      expect(s.getPrivacyAccepted()).assertFalse();
      s.setPrivacyAccepted(true);
      expect(s.getPrivacyAccepted()).assertTrue();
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
        playerOrientation: 'diagonal',
        subtitleFontScale: 'huge',
        subtitleColor: 'red',
        subtitleBackground: 'solid',
        subtitleBottomGap: 'top'
      });
      expect(d.coverFrameSeconds).assertEqual(10);
      expect(d.themeMode).assertEqual('system');
      expect(d.browseSortMode).assertEqual('name');
      expect(d.doubleTapSeekMs).assertEqual(10000);
      expect(d.seekStepMs).assertEqual(10000);
      expect(d.defaultSpeed).assertEqual(1);
      expect(d.autoHideControlsMs).assertEqual(3000);
      expect(d.playerOrientation).assertEqual('auto');
      expect(d.subtitleFontScale).assertEqual('medium');
      expect(d.subtitleColor).assertEqual('white');
      expect(d.subtitleBackground).assertEqual('translucent');
      expect(d.subtitleBottomGap).assertEqual('medium');
    });

    it('keepsOldFieldsAndAddsDefaults', 0, () => {
      const d = AppSettings.normalize({ doubleTapSeekMs: 20000 });
      expect(d.doubleTapSeekMs).assertEqual(20000);
      expect(d.subtitleFontScale).assertEqual('medium');
      expect(d.subtitleColor).assertEqual('white');
      expect(d.subtitleOutline).assertTrue();
      expect(d.subtitleBackground).assertEqual('translucent');
      expect(d.subtitleBottomGap).assertEqual('medium');
      expect(d.autoLoadSubtitle).assertTrue();
      expect(d.gestureGuideSeen).assertFalse();
    });

    it('roundTripsSubtitleSettings', 0, () => {
      const d = AppSettings.normalize({
        subtitleFontScale: 'xlarge',
        subtitleColor: 'yellow',
        subtitleOutline: false,
        subtitleBackground: 'black',
        subtitleBottomGap: 'high',
        autoLoadSubtitle: false,
        gestureGuideSeen: true
      });
      expect(d.subtitleFontScale).assertEqual('xlarge');
      expect(d.subtitleColor).assertEqual('yellow');
      expect(d.subtitleOutline).assertFalse();
      expect(d.subtitleBackground).assertEqual('black');
      expect(d.subtitleBottomGap).assertEqual('high');
      expect(d.autoLoadSubtitle).assertFalse();
      expect(d.gestureGuideSeen).assertTrue();
    });

    it('settersRoundTrip', 0, () => {
      const s = new AppSettings('fake/settings.json');
      expect(s.getSubtitleFontScale()).assertEqual('medium');
      expect(s.getSubtitleColor()).assertEqual('white');
      expect(s.getSubtitleOutline()).assertTrue();
      expect(s.getSubtitleBackground()).assertEqual('translucent');
      expect(s.getSubtitleBottomGap()).assertEqual('medium');
      expect(s.getAutoLoadSubtitle()).assertTrue();
      expect(s.getGestureGuideSeen()).assertFalse();
      s.setSubtitleFontScale('large');
      s.setSubtitleColor('yellow');
      s.setSubtitleOutline(false);
      s.setSubtitleBackground('none');
      s.setSubtitleBottomGap('low');
      s.setAutoLoadSubtitle(false);
      s.setGestureGuideSeen(true);
      expect(s.getSubtitleFontScale()).assertEqual('large');
      expect(s.getSubtitleColor()).assertEqual('yellow');
      expect(s.getSubtitleOutline()).assertFalse();
      expect(s.getSubtitleBackground()).assertEqual('none');
      expect(s.getSubtitleBottomGap()).assertEqual('low');
      expect(s.getAutoLoadSubtitle()).assertFalse();
      expect(s.getGestureGuideSeen()).assertTrue();
      expect(s.getPrivacyAccepted()).assertFalse();
      s.setPrivacyAccepted(true);
      expect(s.getPrivacyAccepted()).assertTrue();
      s.setSubtitleFontScale('xlarge');
      s.setSubtitleBackground('black');
      s.setSubtitleBottomGap('high');
      s.setAutoLoadSubtitle(true);
      expect(s.getSubtitleFontScale()).assertEqual('xlarge');
      expect(s.getSubtitleBackground()).assertEqual('black');
      expect(s.getSubtitleBottomGap()).assertEqual('high');
      expect(s.getAutoLoadSubtitle()).assertTrue();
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
