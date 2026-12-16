import { naturalCompare } from './NaturalCompare';

const SUBTITLE_EXTS: string[] = ['srt', 'ass', 'ssa', 'vtt'];
const CHINESE_TAG_RE = /(^|[._\- ])(zh|chs|cht|chi|sc|tc|gb|简体|繁体|中字)/;
const CHINESE_END_TAGS: string[] = ['zh', 'chs', 'cht', 'chi', 'sc', 'tc', 'gb', '简体', '繁体', '中字'];

interface SubtitleCandidate {
  name: string;
  group: number;
  order: number;
}

function stripLastExtension(name: string): string {
  const dot = name.lastIndexOf('.');
  if (dot < 0) {
    return name;
  }
  return name.substring(0, dot);
}

function isBoundaryChar(ch: string): boolean {
  return ch === '.' || ch === '_' || ch === '-' || ch === ' ';
}

function isChineseTagged(lowerBase: string): boolean {
  if (CHINESE_TAG_RE.test(lowerBase)) {
    return true;
  }
  for (let i = 0; i < CHINESE_END_TAGS.length; i++) {
    if (lowerBase.endsWith(CHINESE_END_TAGS[i])) {
      return true;
    }
  }
  return false;
}

function matchesVideoBase(lowerVideo: string, lowerCandidate: string): boolean {
  if (lowerCandidate.startsWith(lowerVideo)) {
    if (lowerCandidate.length === lowerVideo.length) {
      return true;
    }
    return isBoundaryChar(lowerCandidate.charAt(lowerVideo.length));
  }
  return false;
}

export function isSubtitleFile(name: string): boolean {
  if (!name || name.length === 0) {
    return false;
  }
  const dot = name.lastIndexOf('.');
  if (dot < 0 || dot === name.length - 1) {
    return false;
  }
  const ext = name.substring(dot + 1).toLowerCase();
  for (let i = 0; i < SUBTITLE_EXTS.length; i++) {
    if (ext === SUBTITLE_EXTS[i]) {
      return true;
    }
  }
  return false;
}

export function subtitleCandidates(videoName: string, files: string[]): string[] {
  if (!videoName || videoName.length === 0 || !files || files.length === 0) {
    return [];
  }
  const lowerVideo = stripLastExtension(videoName).toLowerCase();
  if (lowerVideo.length === 0) {
    return [];
  }
  const entries: SubtitleCandidate[] = [];
  for (let i = 0; i < files.length; i++) {
    const file = files[i];
    if (!isSubtitleFile(file)) {
      continue;
    }
    const base = stripLastExtension(file);
    const lowerCandidate = base.toLowerCase();
    if (!matchesVideoBase(lowerVideo, lowerCandidate)) {
      continue;
    }
    let group = 2;
    if (lowerCandidate === lowerVideo) {
      group = 0;
    } else if (isChineseTagged(lowerCandidate)) {
      group = 1;
    }
    entries.push({ name: file, group: group, order: i });
  }
  entries.sort((a: SubtitleCandidate, b: SubtitleCandidate): number => {
    if (a.group !== b.group) {
      return a.group - b.group;
    }
    const cmp = naturalCompare(a.name, b.name);
    if (cmp !== 0) {
      return cmp;
    }
    return a.order - b.order;
  });
  const result: string[] = [];
  for (let i = 0; i < entries.length; i++) {
    result.push(entries[i].name);
  }
  return result;
}
