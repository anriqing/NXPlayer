export type TrackDescription = Record<string, Object>;

export interface TrackOption {
  index: number;
  kind: 'audio' | 'subtitle';
  mime: string;
  language: string;
  name: string;
  channels?: number;
  sampleRate?: number;
  selected: boolean;
}

export interface MediaTracks {
  audio: TrackOption[];
  subtitles: TrackOption[];
}

export interface AudioTrackPref {
  trackIndex: number;
  language?: string;
  name?: string;
}

const TRACK_TYPE_AUDIO = 0;
const TRACK_TYPE_SUBTITLE = 2;

function readString(desc: TrackDescription, key: string): string {
  const value = desc[key];
  return typeof value === 'string' ? value as string : '';
}

function readNumber(desc: TrackDescription, key: string): number | undefined {
  const value = desc[key];
  return typeof value === 'number' ? value as number : undefined;
}

function displayName(
  rawName: string,
  language: string,
  kind: 'audio' | 'subtitle',
  ordinal: number
): string {
  if (rawName.length > 0) {
    return rawName;
  }
  if (language.length > 0) {
    return language;
  }
  return (kind === 'audio' ? '音轨 ' : '字幕 ') + ordinal.toString();
}

export function mapTracks(descriptions: TrackDescription[], selected: number[]): MediaTracks {
  const audio: TrackOption[] = [];
  const subtitles: TrackOption[] = [];
  for (let i = 0; i < descriptions.length; i++) {
    const desc = descriptions[i];
    const index = readNumber(desc, 'track_index');
    const type = readNumber(desc, 'track_type');
    if (index === undefined || type === undefined) {
      continue;
    }
    let kind: 'audio' | 'subtitle';
    if (type === TRACK_TYPE_AUDIO) {
      kind = 'audio';
    } else if (type === TRACK_TYPE_SUBTITLE) {
      kind = 'subtitle';
    } else {
      continue;
    }
    const ordinal = kind === 'audio' ? audio.length + 1 : subtitles.length + 1;
    const mime = readString(desc, 'codec_mime');
    const language = readString(desc, 'language');
    const name = displayName(readString(desc, 'track_name'), language, kind, ordinal);
    const option: TrackOption = {
      index: index,
      kind: kind,
      mime: mime,
      language: language,
      name: name,
      selected: selected.indexOf(index) >= 0
    };
    if (kind === 'audio') {
      const channels = readNumber(desc, 'channel_count');
      if (channels !== undefined && channels > 0) {
        option.channels = channels;
      }
      const sampleRate = readNumber(desc, 'sample_rate');
      if (sampleRate !== undefined && sampleRate > 0) {
        option.sampleRate = sampleRate;
      }
      audio.push(option);
    } else {
      subtitles.push(option);
    }
  }
  return { audio: audio, subtitles: subtitles };
}

export function codecLabel(mime: string): string {
  const trimmed = mime.trim();
  if (trimmed.length === 0) {
    return '';
  }
  let segment = trimmed;
  const slash = trimmed.lastIndexOf('/');
  if (slash >= 0) {
    segment = trimmed.substring(slash + 1);
  }
  const lower = segment.toLowerCase();
  if (lower === 'mp4a-latm') {
    return 'AAC';
  }
  if (lower === 'ac-3' || lower === 'ac3') {
    return 'AC3';
  }
  if (lower === 'eac3') {
    return 'EAC3';
  }
  if (lower === 'opus') {
    return 'OPUS';
  }
  if (lower === 'flac') {
    return 'FLAC';
  }
  if (lower === 'dts') {
    return 'DTS';
  }
  return lower.toUpperCase();
}

export function restorableAudioTrack(
  pref: AudioTrackPref | undefined,
  tracks: MediaTracks
): number | undefined {
  if (pref === undefined) {
    return undefined;
  }
  if (tracks.audio.length <= 1) {
    return undefined;
  }
  let target: TrackOption | undefined = undefined;
  for (let i = 0; i < tracks.audio.length; i++) {
    if (tracks.audio[i].index === pref.trackIndex) {
      target = tracks.audio[i];
      break;
    }
  }
  if (target === undefined) {
    return undefined;
  }
  const prefName = pref.name !== undefined ? pref.name : '';
  const prefLanguage = pref.language !== undefined ? pref.language : '';
  if (prefName.length > 0 || prefLanguage.length > 0) {
    const nameMatches = prefName.length > 0 && target.name === prefName;
    const languageMatches = prefLanguage.length > 0 && target.language === prefLanguage;
    if (!nameMatches && !languageMatches) {
      return undefined;
    }
  }
  return target.index;
}
