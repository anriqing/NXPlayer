import { Chapter } from '../../model/Types';

interface Vint {
  value: number;
  length: number;
}

const ID_SEGMENT: number = 0x18538067;
const ID_CHAPTERS: number = 0x1043A770;
const ID_EDITION: number = 0x45B9;
const ID_ATOM: number = 0xB6;
const ID_DISPLAY: number = 0x80;
const ID_TIME_START: number = 0x91;
const ID_CHAP_STRING: number = 0x85;
const MAX_ELEMENTS: number = 50000;
const MAX_DEPTH: number = 12;

// Chapter extraction for MKV (EBML) and MP4 (Nero chpl). Parsing is tolerant:
// malformed or unsupported files return an empty list rather than throwing.
export class ChapterProbe {
  static parseMkv(bytes: Uint8Array): Chapter[] {
    try {
      const chapters = ChapterProbe.findChapters(bytes, 0, bytes.length, 0);
      chapters.sort((a: Chapter, b: Chapter) => a.startMs - b.startMs);
      return chapters;
    } catch (e) {
      return [];
    }
  }

  static parseMp4(bytes: Uint8Array): Chapter[] {
    try {
      const marker = ChapterProbe.findAscii(bytes, 'chpl');
      if (marker < 4) {
        return [];
      }
      const atomStart = marker - 4;
      let size = ChapterProbe.readU32(bytes, atomStart);
      if (size < 8) {
        size = bytes.length - atomStart;
      }
      const payload = marker + 4;
      const count = bytes[payload + 8];
      let offset = payload + 9;
      const chapters: Chapter[] = [];
      for (let i = 0; i < count && i < 200; i++) {
        if (offset + 9 > bytes.length) {
          break;
        }
        const units = ChapterProbe.readU64(bytes, offset);
        offset += 8;
        const titleLen = bytes[offset];
        offset += 1;
        if (offset + titleLen > bytes.length) {
          break;
        }
        const title = ChapterProbe.decodeUtf8(bytes, offset, offset + titleLen);
        offset += titleLen;
        chapters.push({ startMs: Math.floor(units / 10000), title: title });
      }
      return chapters;
    } catch (e) {
      return [];
    }
  }

  private static findChapters(bytes: Uint8Array, start: number, end: number,
    depth: number): Chapter[] {
    if (depth > MAX_DEPTH) {
      return [];
    }
    let offset = start;
    let guard = 0;
    while (offset < end && guard < MAX_ELEMENTS) {
      guard += 1;
      const id = ChapterProbe.readId(bytes, offset, end);
      if (id === undefined) {
        break;
      }
      const size = ChapterProbe.readSize(bytes, offset + id.length, end);
      if (size === undefined) {
        break;
      }
      const dataStart = offset + id.length + size.length;
      const dataEnd = size.value < 0 ? end : Math.min(end, dataStart + size.value);
      if (id.value === ID_CHAPTERS) {
        return ChapterProbe.collectAtoms(bytes, dataStart, dataEnd, 0);
      }
      if ((id.value === ID_SEGMENT || id.value === ID_EDITION) && dataEnd > dataStart) {
        const nested = ChapterProbe.findChapters(bytes, dataStart, dataEnd, depth + 1);
        if (nested.length > 0) {
          return nested;
        }
      }
      if (dataEnd <= offset) {
        break;
      }
      offset = dataEnd;
    }
    return [];
  }

  private static collectAtoms(bytes: Uint8Array, start: number, end: number,
    depth: number): Chapter[] {
    if (depth > 6) {
      return [];
    }
    const result: Chapter[] = [];
    let offset = start;
    let guard = 0;
    while (offset < end && guard < MAX_ELEMENTS) {
      guard += 1;
      const id = ChapterProbe.readId(bytes, offset, end);
      if (id === undefined) {
        break;
      }
      const size = ChapterProbe.readSize(bytes, offset + id.length, end);
      if (size === undefined) {
        break;
      }
      const dataStart = offset + id.length + size.length;
      const dataEnd = size.value < 0 ? end : Math.min(end, dataStart + size.value);
      if (id.value === ID_ATOM) {
        const chapter = ChapterProbe.parseAtom(bytes, dataStart, dataEnd);
        if (chapter !== undefined) {
          result.push(chapter);
        }
      } else if (id.value === ID_EDITION || id.value === ID_DISPLAY) {
        const nested = ChapterProbe.collectAtoms(bytes, dataStart, dataEnd, depth + 1);
        for (const chapter of nested) {
          result.push(chapter);
        }
      }
      if (dataEnd <= offset) {
        break;
      }
      offset = dataEnd;
    }
    return result;
  }

  private static parseAtom(bytes: Uint8Array, start: number, end: number): Chapter | undefined {
    let time = -1;
    let title = '';
    let offset = start;
    let guard = 0;
    while (offset < end && guard < 5000) {
      guard += 1;
      const id = ChapterProbe.readId(bytes, offset, end);
      if (id === undefined) {
        break;
      }
      const size = ChapterProbe.readSize(bytes, offset + id.length, end);
      if (size === undefined) {
        break;
      }
      const dataStart = offset + id.length + size.length;
      const dataEnd = size.value < 0 ? end : Math.min(end, dataStart + size.value);
      if (id.value === ID_TIME_START) {
        time = ChapterProbe.readUint(bytes, dataStart, dataEnd);
      } else if (id.value === ID_DISPLAY) {
        title = ChapterProbe.readChapString(bytes, dataStart, dataEnd);
      }
      if (dataEnd <= offset) {
        break;
      }
      offset = dataEnd;
    }
    return time < 0 ? undefined : { startMs: time, title: title };
  }

  private static readChapString(bytes: Uint8Array, start: number, end: number): string {
    let offset = start;
    let guard = 0;
    while (offset < end && guard < 1000) {
      guard += 1;
      const id = ChapterProbe.readId(bytes, offset, end);
      if (id === undefined) {
        break;
      }
      const size = ChapterProbe.readSize(bytes, offset + id.length, end);
      if (size === undefined) {
        break;
      }
      const dataStart = offset + id.length + size.length;
      const dataEnd = size.value < 0 ? end : Math.min(end, dataStart + size.value);
      if (id.value === ID_CHAP_STRING) {
        return ChapterProbe.decodeUtf8(bytes, dataStart, dataEnd);
      }
      if (dataEnd <= offset) {
        break;
      }
      offset = dataEnd;
    }
    return '';
  }

  private static readId(bytes: Uint8Array, offset: number, end: number): Vint | undefined {
    if (offset >= end) {
      return undefined;
    }
    const first = bytes[offset];
    if (first === 0) {
      return undefined;
    }
    let zeros = 0;
    while (zeros < 4 && ((first << zeros) & 0x80) === 0) {
      zeros += 1;
    }
    const length = zeros + 1;
    if (offset + length > end) {
      return undefined;
    }
    let value = 0;
    for (let i = 0; i < length; i++) {
      value = value * 256 + bytes[offset + i];
    }
    return { value: value, length: length };
  }

  private static readSize(bytes: Uint8Array, offset: number, end: number): Vint | undefined {
    if (offset >= end) {
      return undefined;
    }
    const first = bytes[offset];
    let zeros = 0;
    while (zeros < 8 && ((first << zeros) & 0x80) === 0) {
      zeros += 1;
    }
    const length = zeros + 1;
    if (offset + length > end) {
      return undefined;
    }
    const mask = 0xFF >> (zeros + 1);
    let value = first & mask;
    let allOnes = value === mask;
    for (let i = 1; i < length; i++) {
      const b = bytes[offset + i];
      value = value * 256 + b;
      if (b !== 0xFF) {
        allOnes = false;
      }
    }
    return { value: allOnes ? -1 : value, length: length };
  }

  private static readUint(bytes: Uint8Array, start: number, end: number): number {
    let value = 0;
    for (let i = start; i < end && i < start + 8; i++) {
      value = value * 256 + bytes[i];
    }
    return value;
  }

  private static readU32(bytes: Uint8Array, offset: number): number {
    if (offset + 4 > bytes.length) {
      return 0;
    }
    return bytes[offset] * 16777216 + bytes[offset + 1] * 65536 +
      bytes[offset + 2] * 256 + bytes[offset + 3];
  }

  private static readU64(bytes: Uint8Array, offset: number): number {
    if (offset + 8 > bytes.length) {
      return 0;
    }
    const high = ChapterProbe.readU32(bytes, offset);
    const low = ChapterProbe.readU32(bytes, offset + 4);
    return high * 4294967296 + low;
  }

  private static findAscii(bytes: Uint8Array, text: string): number {
    const first = text.charCodeAt(0);
    for (let i = 0; i + text.length <= bytes.length; i++) {
      if (bytes[i] !== first) {
        continue;
      }
      let match = true;
      for (let j = 1; j < text.length; j++) {
        if (bytes[i + j] !== text.charCodeAt(j)) {
          match = false;
          break;
        }
      }
      if (match) {
        return i;
      }
    }
    return -1;
  }

  // Minimal UTF-8 decoder: avoids depending on TextDecoder availability while
  // still handling Chinese chapter titles.
  private static decodeUtf8(bytes: Uint8Array, start: number, end: number): string {
    let out = '';
    let i = start;
    while (i < end) {
      const b = bytes[i];
      i += 1;
      if (b < 0x80) {
        out += String.fromCharCode(b);
      } else if ((b & 0xE0) === 0xC0 && i < end) {
        out += String.fromCharCode(((b & 0x1F) << 6) | (bytes[i] & 0x3F));
        i += 1;
      } else if ((b & 0xF0) === 0xE0 && i + 1 < end) {
        out += String.fromCharCode(((b & 0x0F) << 12) |
          ((bytes[i] & 0x3F) << 6) | (bytes[i + 1] & 0x3F));
        i += 2;
      } else if ((b & 0xF8) === 0xF0 && i + 2 < end) {
        const code = ((b & 0x07) << 18) | ((bytes[i] & 0x3F) << 12) |
          ((bytes[i + 1] & 0x3F) << 6) | (bytes[i + 2] & 0x3F);
        const adjusted = code - 0x10000;
        out += String.fromCharCode(0xD800 + (adjusted >> 10));
        out += String.fromCharCode(0xDC00 + (adjusted & 0x3FF));
        i += 3;
      } else {
        out += '?';
      }
    }
    return out;
  }
}
