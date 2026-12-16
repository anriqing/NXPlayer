import { describe, it, expect } from '@ohos/hypium';
import {
  SubtitleChoice,
  SubtitleChoiceAuto,
  SubtitleChoiceOff,
  SubtitleChoiceEmbedded,
  SubtitleChoiceExternal,
  SubtitleChoiceLocalFile,
  SubtitlePreference,
  SUBTITLE_OFFSET_MIN_MS,
  SUBTITLE_OFFSET_MAX_MS,
  SUBTITLE_OFFSET_STEP_MS,
  clampOffset
} from '../main/ets/service/subtitle/SubtitleTypes';
import { SubtitleStartDecision, decideSubtitleStart } from '../main/ets/utils/SubtitleDecision';

const MATCHED_TOAST = '上次选择的字幕不可用，已自动匹配同名字幕';
const CLOSED_TOAST = '上次选择的字幕不可用，已关闭字幕';

function autoChoice(): SubtitleChoiceAuto {
  const choice: SubtitleChoiceAuto = { kind: 'auto' };
  return choice;
}

function offChoice(): SubtitleChoiceOff {
  const choice: SubtitleChoiceOff = { kind: 'off' };
  return choice;
}

function embeddedChoice(trackIndex: number): SubtitleChoiceEmbedded {
  const choice: SubtitleChoiceEmbedded = { kind: 'embedded', trackIndex: trackIndex };
  return choice;
}

function externalChoice(path: string): SubtitleChoiceExternal {
  const choice: SubtitleChoiceExternal = { kind: 'external', path: path };
  return choice;
}

function localFileChoice(fileId: string, label: string): SubtitleChoiceLocalFile {
  const choice: SubtitleChoiceLocalFile = { kind: 'localFile', fileId: fileId, label: label };
  return choice;
}

function prefOf(choice: SubtitleChoice): SubtitlePreference {
  const pref: SubtitlePreference = {
    subtitle: choice,
    offsetMs: 0,
    updatedAt: 1000
  };
  return pref;
}

export default function subtitleDecisionTest() {
  describe('SubtitleDecision', () => {
    it('autoLoadsFirstCandidateWhenNoPref', 0, () => {
      const result: SubtitleStartDecision = decideSubtitleStart({
        pref: undefined,
        candidates: ['a.srt', 'a.zh.srt'],
        autoLoad: true,
        embeddedAvailable: false,
        localFileExists: false
      });
      expect(result.action).assertEqual('autoExternal');
      expect(result.externalPath).assertEqual('a.srt');
      expect(result.clearPref).assertFalse();
      expect(result.toast === undefined).assertTrue();
    });

    it('noPrefNoCandidatesStaysOff', 0, () => {
      const result: SubtitleStartDecision = decideSubtitleStart({
        pref: undefined,
        candidates: [],
        autoLoad: true,
        embeddedAvailable: false,
        localFileExists: false
      });
      expect(result.action).assertEqual('off');
      expect(result.clearPref).assertFalse();
      expect(result.toast === undefined).assertTrue();
    });

    it('autoPrefRespectsAutoLoadFlag', 0, () => {
      const offResult: SubtitleStartDecision = decideSubtitleStart({
        pref: prefOf(autoChoice()),
        candidates: ['a.srt'],
        autoLoad: false,
        embeddedAvailable: false,
        localFileExists: false
      });
      expect(offResult.action).assertEqual('off');
      expect(offResult.clearPref).assertFalse();
      expect(offResult.toast === undefined).assertTrue();

      const autoResult: SubtitleStartDecision = decideSubtitleStart({
        pref: prefOf(autoChoice()),
        candidates: ['a.srt'],
        autoLoad: true,
        embeddedAvailable: false,
        localFileExists: false
      });
      expect(autoResult.action).assertEqual('autoExternal');
      expect(autoResult.externalPath).assertEqual('a.srt');
      expect(autoResult.clearPref).assertFalse();
    });

    it('prefOffNeverAutoMatches', 0, () => {
      const result: SubtitleStartDecision = decideSubtitleStart({
        pref: prefOf(offChoice()),
        candidates: ['a.srt'],
        autoLoad: true,
        embeddedAvailable: true,
        localFileExists: true
      });
      expect(result.action).assertEqual('off');
      expect(result.clearPref).assertFalse();
      expect(result.toast === undefined).assertTrue();
    });

    it('externalPrefPresentIsHonored', 0, () => {
      const result: SubtitleStartDecision = decideSubtitleStart({
        pref: prefOf(externalChoice('a.srt')),
        candidates: ['a.srt', 'a.zh.srt'],
        autoLoad: false,
        embeddedAvailable: false,
        localFileExists: false
      });
      expect(result.action).assertEqual('external');
      expect(result.externalPath).assertEqual('a.srt');
      expect(result.clearPref).assertFalse();
      expect(result.toast === undefined).assertTrue();
    });

    it('externalPrefMissingFallsBackToFirstCandidate', 0, () => {
      const result: SubtitleStartDecision = decideSubtitleStart({
        pref: prefOf(externalChoice('gone.srt')),
        candidates: ['b.srt'],
        autoLoad: false,
        embeddedAvailable: false,
        localFileExists: false
      });
      expect(result.action).assertEqual('autoExternal');
      expect(result.externalPath).assertEqual('b.srt');
      expect(result.clearPref).assertTrue();
      expect(result.toast).assertEqual(MATCHED_TOAST);
    });

    it('externalPrefMissingWithNoCandidatesClosesSubtitles', 0, () => {
      const result: SubtitleStartDecision = decideSubtitleStart({
        pref: prefOf(externalChoice('gone.srt')),
        candidates: [],
        autoLoad: true,
        embeddedAvailable: false,
        localFileExists: false
      });
      expect(result.action).assertEqual('off');
      expect(result.clearPref).assertTrue();
      expect(result.toast).assertEqual(CLOSED_TOAST);
    });

    it('localFilePrefPresentHonored', 0, () => {
      const result: SubtitleStartDecision = decideSubtitleStart({
        pref: prefOf(localFileChoice('abc', 'my.srt')),
        candidates: ['a.srt'],
        autoLoad: true,
        embeddedAvailable: false,
        localFileExists: true
      });
      expect(result.action).assertEqual('localFile');
      expect(result.clearPref).assertFalse();
      expect(result.externalPath === undefined).assertTrue();
      expect(result.toast === undefined).assertTrue();
    });

    it('localFilePrefMissingFallsBackWithToasts', 0, () => {
      const matched: SubtitleStartDecision = decideSubtitleStart({
        pref: prefOf(localFileChoice('abc', 'my.srt')),
        candidates: ['b.srt'],
        autoLoad: false,
        embeddedAvailable: false,
        localFileExists: false
      });
      expect(matched.action).assertEqual('autoExternal');
      expect(matched.externalPath).assertEqual('b.srt');
      expect(matched.clearPref).assertTrue();
      expect(matched.toast).assertEqual(MATCHED_TOAST);

      const closed: SubtitleStartDecision = decideSubtitleStart({
        pref: prefOf(localFileChoice('abc', 'my.srt')),
        candidates: [],
        autoLoad: true,
        embeddedAvailable: false,
        localFileExists: false
      });
      expect(closed.action).assertEqual('off');
      expect(closed.clearPref).assertTrue();
      expect(closed.toast).assertEqual(CLOSED_TOAST);
    });

    it('embeddedPrefAvailableReturnsTrackIndex', 0, () => {
      const result: SubtitleStartDecision = decideSubtitleStart({
        pref: prefOf(embeddedChoice(3)),
        candidates: ['a.srt'],
        autoLoad: false,
        embeddedAvailable: true,
        localFileExists: false
      });
      expect(result.action).assertEqual('embedded');
      expect(result.trackIndex).assertEqual(3);
      expect(result.clearPref).assertFalse();
      expect(result.toast === undefined).assertTrue();
    });

    it('embeddedPrefUnavailableFallsBackWithToasts', 0, () => {
      const matched: SubtitleStartDecision = decideSubtitleStart({
        pref: prefOf(embeddedChoice(2)),
        candidates: ['b.srt'],
        autoLoad: false,
        embeddedAvailable: false,
        localFileExists: false
      });
      expect(matched.action).assertEqual('autoExternal');
      expect(matched.externalPath).assertEqual('b.srt');
      expect(matched.clearPref).assertTrue();
      expect(matched.toast).assertEqual(MATCHED_TOAST);

      const closed: SubtitleStartDecision = decideSubtitleStart({
        pref: prefOf(embeddedChoice(2)),
        candidates: [],
        autoLoad: true,
        embeddedAvailable: false,
        localFileExists: false
      });
      expect(closed.action).assertEqual('off');
      expect(closed.clearPref).assertTrue();
      expect(closed.toast).assertEqual(CLOSED_TOAST);
    });

    it('clampOffsetBoundsAndNonFinite', 0, () => {
      expect(SUBTITLE_OFFSET_MIN_MS).assertEqual(-60000);
      expect(SUBTITLE_OFFSET_MAX_MS).assertEqual(60000);
      expect(SUBTITLE_OFFSET_STEP_MS).assertEqual(500);
      expect(clampOffset(-70000)).assertEqual(-60000);
      expect(clampOffset(70000)).assertEqual(60000);
      expect(clampOffset(1500)).assertEqual(1500);
      expect(clampOffset(-250)).assertEqual(-250);
      expect(clampOffset(Number.NaN)).assertEqual(0);
      expect(clampOffset(Number.POSITIVE_INFINITY)).assertEqual(0);
      expect(clampOffset(Number.NEGATIVE_INFINITY)).assertEqual(0);
    });
  });
}
