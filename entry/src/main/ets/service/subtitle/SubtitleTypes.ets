export interface SubtitleChoiceAuto {
  kind: 'auto';
}

export interface SubtitleChoiceOff {
  kind: 'off';
}

export interface SubtitleChoiceEmbedded {
  kind: 'embedded';
  trackIndex: number;
}

export interface SubtitleChoiceExternal {
  kind: 'external';
  path: string;
}

export interface SubtitleChoiceLocalFile {
  kind: 'localFile';
  fileId: string;
  label: string;
}

export type SubtitleChoice =
  SubtitleChoiceAuto
  | SubtitleChoiceOff
  | SubtitleChoiceEmbedded
  | SubtitleChoiceExternal
  | SubtitleChoiceLocalFile;

export interface AudioChoice {
  trackIndex: number;
  language?: string;
  name?: string;
}

export interface SubtitlePreference {
  subtitle: SubtitleChoice;
  offsetMs: number;
  audio?: AudioChoice;
  updatedAt: number;
}

export const SUBTITLE_OFFSET_MIN_MS = -60000;
export const SUBTITLE_OFFSET_MAX_MS = 60000;
export const SUBTITLE_OFFSET_STEP_MS = 500;

export function clampOffset(ms: number): number {
  if (!Number.isFinite(ms)) {
    return 0;
  }
  if (ms < SUBTITLE_OFFSET_MIN_MS) {
    return SUBTITLE_OFFSET_MIN_MS;
  }
  if (ms > SUBTITLE_OFFSET_MAX_MS) {
    return SUBTITLE_OFFSET_MAX_MS;
  }
  return ms;
}
