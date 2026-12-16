import { SubtitlePreference } from '../service/subtitle/SubtitleTypes';

export interface SubtitleStartInput {
  pref: SubtitlePreference | undefined;
  candidates: string[];
  autoLoad: boolean;
  embeddedAvailable: boolean;
  localFileExists: boolean;
}

export interface SubtitleStartDecision {
  action: 'off' | 'autoExternal' | 'external' | 'localFile' | 'embedded';
  externalPath?: string;
  trackIndex?: number;
  clearPref: boolean;
  toast?: string;
}

const TOAST_MATCHED = '上次选择的字幕不可用，已自动匹配同名字幕';
const TOAST_CLOSED = '上次选择的字幕不可用，已关闭字幕';

function fallbackDecision(candidates: string[]): SubtitleStartDecision {
  if (candidates.length > 0) {
    return {
      action: 'autoExternal',
      externalPath: candidates[0],
      clearPref: true,
      toast: TOAST_MATCHED
    };
  }
  return {
    action: 'off',
    clearPref: true,
    toast: TOAST_CLOSED
  };
}

export function decideSubtitleStart(input: SubtitleStartInput): SubtitleStartDecision {
  const pref = input.pref;
  if (pref === undefined || pref.subtitle.kind === 'auto') {
    if (input.autoLoad && input.candidates.length > 0) {
      return {
        action: 'autoExternal',
        externalPath: input.candidates[0],
        clearPref: false
      };
    }
    return {
      action: 'off',
      clearPref: false
    };
  }

  const choice = pref.subtitle;
  if (choice.kind === 'off') {
    return {
      action: 'off',
      clearPref: false
    };
  }
  if (choice.kind === 'external') {
    if (input.candidates.indexOf(choice.path) >= 0) {
      return {
        action: 'external',
        externalPath: choice.path,
        clearPref: false
      };
    }
    return fallbackDecision(input.candidates);
  }
  if (choice.kind === 'localFile') {
    if (input.localFileExists) {
      return {
        action: 'localFile',
        clearPref: false
      };
    }
    return fallbackDecision(input.candidates);
  }
  if (input.embeddedAvailable) {
    return {
      action: 'embedded',
      trackIndex: choice.trackIndex,
      clearPref: false
    };
  }
  return fallbackDecision(input.candidates);
}
