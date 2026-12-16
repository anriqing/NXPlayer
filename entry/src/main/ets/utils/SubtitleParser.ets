export interface SubtitleCue {
  startMs: number;
  endMs: number;
  text: string;
}

export type SubtitleEncoding = 'utf-8' | 'utf-16le' | 'utf-16be' | 'gb18030';

export function detectSubtitleEncoding(bytes: Uint8Array): SubtitleEncoding {
  if (bytes.length >= 3 && bytes[0] === 0xEF && bytes[1] === 0xBB && bytes[2] === 0xBF) {
    return 'utf-8';
  }
  if (bytes.length >= 2 && bytes[0] === 0xFF && bytes[1] === 0xFE) {
    return 'utf-16le';
  }
  if (bytes.length >= 2 && bytes[0] === 0xFE && bytes[1] === 0xFF) {
    return 'utf-16be';
  }
  return isValidUtf8(bytes) ? 'utf-8' : 'gb18030';
}

function isContinuation(byte: number): boolean {
  return byte >= 0x80 && byte <= 0xBF;
}

function isValidUtf8(bytes: Uint8Array): boolean {
  let i = 0;
  const len = bytes.length;
  while (i < len) {
    const b = bytes[i];
    if (b < 0x80) {
      i += 1;
      continue;
    }
    let need = 0;
    if (b >= 0xC2 && b <= 0xDF) {
      need = 1;
    } else if (b >= 0xE0 && b <= 0xEF) {
      need = 2;
      if (i + 1 >= len) {
        return false;
      }
      const next = bytes[i + 1];
      if (b === 0xE0) {
        if (next < 0xA0 || next > 0xBF) {
          return false;
        }
      } else if (b === 0xED) {
        if (next < 0x80 || next > 0x9F) {
          return false;
        }
      } else if (!isContinuation(next)) {
        return false;
      }
    } else if (b >= 0xF0 && b <= 0xF4) {
      need = 3;
      if (i + 1 >= len) {
        return false;
      }
      const next = bytes[i + 1];
      if (b === 0xF0) {
        if (next < 0x90 || next > 0xBF) {
          return false;
        }
      } else if (b === 0xF4) {
        if (next < 0x80 || next > 0x8F) {
          return false;
        }
      } else if (!isContinuation(next)) {
        return false;
      }
    } else {
      return false;
    }
    if (i + need >= len) {
      return false;
    }
    for (let k = 1; k <= need; k++) {
      if (!isContinuation(bytes[i + k])) {
        return false;
      }
    }
    i += need + 1;
  }
  return true;
}

export function parseSubtitle(text: string, ext: string): SubtitleCue[] {
  if (!text || text.length === 0) {
    return [];
  }
  const format = ext ? ext.toLowerCase().replace(/^\./, '') : '';
  try {
    if (format === 'srt' || format === 'vtt') {
      return parseTimestampCues(text);
    }
    if (format === 'ass' || format === 'ssa') {
      return parseAss(text);
    }
  } catch (e) {
    return [];
  }
  return [];
}

function normalizeNewlines(text: string): string {
  return text.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
}

function parseTimestamp(raw: string): number {
  const token = raw.trim().split(/\s+/)[0];
  const m = /^(?:(\d+):)?(\d{1,2}):(\d{1,2})[.,](\d{1,3})$/.exec(token);
  if (!m) {
    return -1;
  }
  const hours = m[1] ? parseInt(m[1], 10) : 0;
  const minutes = parseInt(m[2], 10);
  const seconds = parseInt(m[3], 10);
  let frac = m[4];
  while (frac.length < 3) {
    frac += '0';
  }
  const ms = parseInt(frac.slice(0, 3), 10);
  if (isNaN(hours) || isNaN(minutes) || isNaN(seconds) || isNaN(ms)) {
    return -1;
  }
  return ((hours * 60 + minutes) * 60 + seconds) * 1000 + ms;
}

function stripHtmlTags(text: string): string {
  return text.replace(/<[^>]*>/g, '');
}

function parseTimestampCues(text: string): SubtitleCue[] {
  const lines = normalizeNewlines(text).split('\n');
  const entries: SubtitleCue[] = [];
  let i = 0;
  while (i < lines.length) {
    const rawLine = lines[i];
    const trimmed = rawLine.trim();
    if (trimmed.length === 0) {
      i += 1;
      continue;
    }
    const upper = trimmed.toUpperCase();
    if (upper === 'WEBVTT' || upper.startsWith('WEBVTT ') || trimmed.startsWith('NOTE')
      || upper === 'STYLE' || upper === 'REGION') {
      // Skip WEBVTT header and VTT comment/style/region blocks.
      if (upper === 'WEBVTT' || upper.startsWith('WEBVTT ')) {
        i += 1;
        continue;
      }
      i += 1;
      while (i < lines.length && lines[i].trim().length > 0) {
        i += 1;
      }
      continue;
    }
    const arrowIndex = rawLine.indexOf('-->');
    if (arrowIndex < 0) {
      i += 1;
      continue;
    }
    const startMs = parseTimestamp(rawLine.substring(0, arrowIndex));
    const endPart = rawLine.substring(arrowIndex + 3).trim().split(/\s+/)[0];
    const endMs = parseTimestamp(endPart);
    i += 1;
    const textLines: string[] = [];
    while (i < lines.length) {
      const line = lines[i];
      const lineTrim = line.trim();
      if (lineTrim.length === 0) {
        break;
      }
      if (line.indexOf('-->') >= 0) {
        break;
      }
      if (/^\d+$/.test(lineTrim) && i + 1 < lines.length && lines[i + 1].indexOf('-->') >= 0) {
        break;
      }
      textLines.push(stripHtmlTags(line));
      i += 1;
    }
    const cueText = textLines.join('\n').trim();
    if (startMs >= 0 && endMs > startMs && cueText.length > 0) {
      const cue: SubtitleCue = { startMs: startMs, endMs: endMs, text: cueText };
      entries.push(cue);
    }
  }
  return sortCues(entries);
}

function parseAssTime(raw: string): number {
  const token = raw.trim();
  const m = /^(\d+):(\d{1,2}):(\d{1,2})[.:](\d{1,3})$/.exec(token);
  if (!m) {
    return -1;
  }
  const hours = parseInt(m[1], 10);
  const minutes = parseInt(m[2], 10);
  const seconds = parseInt(m[3], 10);
  let frac = m[4];
  while (frac.length < 3) {
    frac += '0';
  }
  const ms = parseInt(frac.slice(0, 3), 10);
  if (isNaN(hours) || isNaN(minutes) || isNaN(seconds) || isNaN(ms)) {
    return -1;
  }
  return ((hours * 60 + minutes) * 60 + seconds) * 1000 + ms;
}

function cleanAssText(text: string): string {
  let out = text.replace(/\{[^}]*\}/g, '');
  out = out.replace(/\\N/g, '\n');
  out = out.replace(/\\n/g, '\n');
  out = out.replace(/\\h/g, ' ');
  return out.trim();
}

function parseAss(text: string): SubtitleCue[] {
  const lines = normalizeNewlines(text).split('\n');
  let inEvents = false;
  let formatFields: string[] = [];
  const entries: SubtitleCue[] = [];
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].trim();
    if (line.length === 0) {
      continue;
    }
    if (line.startsWith('[') && line.endsWith(']')) {
      inEvents = line.toLowerCase() === '[events]';
      continue;
    }
    if (!inEvents) {
      continue;
    }
    const lower = line.toLowerCase();
    if (lower.startsWith('format:')) {
      const spec = line.substring(line.indexOf(':') + 1);
      const parts = spec.split(',');
      const fields: string[] = [];
      for (let k = 0; k < parts.length; k++) {
        fields.push(parts[k].trim().toLowerCase());
      }
      formatFields = fields;
      continue;
    }
    if (!lower.startsWith('dialogue:')) {
      continue;
    }
    const fields = formatFields.length > 0 ? formatFields : DEFAULT_ASS_FORMAT;
    const body = line.substring(line.indexOf(':') + 1);
    const values = splitAssDialogue(body, fields.length);
    if (values.length !== fields.length) {
      continue;
    }
    let startRaw = '';
    let endRaw = '';
    let textRaw = '';
    for (let f = 0; f < fields.length; f++) {
      const name = fields[f];
      if (name === 'start') {
        startRaw = values[f];
      } else if (name === 'end') {
        endRaw = values[f];
      } else if (name === 'text') {
        textRaw = values[f];
      }
    }
    const startMs = parseAssTime(startRaw);
    const endMs = parseAssTime(endRaw);
    const cueText = cleanAssText(textRaw);
    if (startMs >= 0 && endMs > startMs && cueText.length > 0) {
      const cue: SubtitleCue = { startMs: startMs, endMs: endMs, text: cueText };
      entries.push(cue);
    }
  }
  return sortCues(entries);
}

const DEFAULT_ASS_FORMAT: string[] = [
  'layer', 'start', 'end', 'style', 'name',
  'marginl', 'marginr', 'marginv', 'effect', 'text'
];

function splitAssDialogue(body: string, fieldCount: number): string[] {
  const values: string[] = [];
  if (fieldCount <= 0) {
    return values;
  }
  let pos = 0;
  const len = body.length;
  for (let f = 0; f < fieldCount - 1; f++) {
    const comma = body.indexOf(',', pos);
    if (comma < 0 || comma > len) {
      return [];
    }
    values.push(body.substring(pos, comma).trim());
    pos = comma + 1;
  }
  values.push(body.substring(pos));
  return values;
}

function sortCues(cues: SubtitleCue[]): SubtitleCue[] {
  const indexed: number[] = [];
  for (let i = 0; i < cues.length; i++) {
    indexed.push(i);
  }
  indexed.sort((a: number, b: number): number => {
    if (cues[a].startMs !== cues[b].startMs) {
      return cues[a].startMs - cues[b].startMs;
    }
    return a - b;
  });
  const sorted: SubtitleCue[] = [];
  for (let i = 0; i < indexed.length; i++) {
    sorted.push(cues[indexed[i]]);
  }
  return sorted;
}

export function activeCuesAt(cues: SubtitleCue[], timeMs: number): string {
  if (!cues || cues.length === 0) {
    return '';
  }
  // Find the last index with startMs <= timeMs.
  let lo = 0;
  let hi = cues.length - 1;
  let last = -1;
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    if (cues[mid].startMs <= timeMs) {
      last = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  if (last < 0) {
    return '';
  }
  const active: string[] = [];
  for (let i = last; i >= 0; i--) {
    if (cues[i].endMs > timeMs) {
      active.push(cues[i].text);
    }
  }
  if (active.length === 0) {
    return '';
  }
  const max = active.length > 4 ? 4 : active.length;
  const result: string[] = [];
  // active is newest-first; take chronological earliest up to 4.
  const startIndex = active.length - max;
  for (let i = active.length - 1; i >= startIndex; i--) {
    result.push(active[i]);
  }
  return result.join('\n');
}
