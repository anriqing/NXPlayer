import { ContainerKind, ProbeResult } from '../../model/Compat';

interface CodecPair {
  key: string;
  codec: string;
}

const MKV_VIDEO: CodecPair[] = [
  { key: 'V_MPEG4/ISO/AVC', codec: 'h264' },
  { key: 'V_MPEGH/ISO/HEVC', codec: 'hevc' },
  { key: 'V_VP9', codec: 'vp9' },
  { key: 'V_VP8', codec: 'vp8' },
  { key: 'V_AV1', codec: 'av1' },
  { key: 'V_REAL/RV40', codec: 'rv40' }
];

const MKV_AUDIO: CodecPair[] = [
  { key: 'A_AAC', codec: 'aac' },
  { key: 'A_AC3', codec: 'ac3' },
  { key: 'A_EAC3', codec: 'eac3' },
  { key: 'A_DTS', codec: 'dts' },
  { key: 'A_MPEG/L3', codec: 'mp3' },
  { key: 'A_OPUS', codec: 'opus' },
  { key: 'A_TRUEHD', codec: 'truehd' },
  { key: 'A_VORBIS', codec: 'vorbis' }
];

const MP4_VIDEO: CodecPair[] = [
  { key: 'avc1', codec: 'h264' },
  { key: 'avc3', codec: 'h264' },
  { key: 'hvc1', codec: 'hevc' },
  { key: 'hev1', codec: 'hevc' },
  { key: 'vp09', codec: 'vp9' },
  { key: 'av01', codec: 'av1' }
];

const MP4_AUDIO: CodecPair[] = [
  { key: 'mp4a', codec: 'aac' },
  { key: 'ac-3', codec: 'ac3' },
  { key: 'ec-3', codec: 'eac3' },
  { key: 'dtsc', codec: 'dts' },
  { key: '.mp3', codec: 'mp3' },
  { key: 'Opus', codec: 'opus' },
  { key: 'alac', codec: 'alac' }
];

// Header-only container/codec sniffing. This is deliberately tolerant: it only
// decides whether a file is worth handing to AVPlayer and what to tell the user
// when it is not. Any parse failure degrades to 'unknown'.
export class ContainerProbe {
  static sniff(head: ArrayBuffer, tail: ArrayBuffer | undefined, fileSize: number): ProbeResult {
    const bytes = new Uint8Array(head);
    if (bytes.length === 0) {
      return { container: 'unknown', videoCodecs: [], audioCodecs: [] };
    }
    const container = ContainerProbe.detect(bytes);
    if (container === 'mp4' || container === 'mov') {
      const merged = ContainerProbe.merge(bytes, tail);
      const video: string[] = [];
      const audio: string[] = [];
      ContainerProbe.parseStsd(merged, video, audio);
      return { container: container, videoCodecs: video, audioCodecs: audio };
    }
    if (container === 'mkv' || container === 'webm') {
      const video: string[] = [];
      const audio: string[] = [];
      for (const pair of MKV_VIDEO) {
        if (ContainerProbe.find(bytes, pair.key) >= 0) {
          video.push(pair.codec);
        }
      }
      for (const pair of MKV_AUDIO) {
        if (ContainerProbe.find(bytes, pair.key) >= 0) {
          audio.push(pair.codec);
        }
      }
      return { container: container, videoCodecs: video, audioCodecs: audio };
    }
    return { container: container, videoCodecs: [], audioCodecs: [] };
  }

  private static detect(b: Uint8Array): ContainerKind {
    if (b.length >= 12 && ContainerProbe.match(b, 4, 'ftyp')) {
      return ContainerProbe.match(b, 8, 'qt  ') ? 'mov' : 'mp4';
    }
    if (b.length >= 4 && b[0] === 0x1A && b[1] === 0x45 && b[2] === 0xDF && b[3] === 0xA3) {
      // DocType sits at the start of the EBML header; an occurrence deeper in
      // the file is a title/tag, not the container type.
      const webmAt = ContainerProbe.find(b, 'webm');
      return webmAt >= 0 && webmAt < 64 ? 'webm' : 'mkv';
    }
    if (b.length >= 12 && ContainerProbe.match(b, 0, 'RIFF') && ContainerProbe.match(b, 8, 'AVI ')) {
      return 'avi';
    }
    if (b.length >= 4 && ContainerProbe.match(b, 0, '.RMF')) {
      return 'rmvb';
    }
    if (b.length >= 16 && b[0] === 0x30 && b[1] === 0x26 && b[2] === 0xB2 && b[3] === 0x75 &&
      b[4] === 0x8E && b[5] === 0x66 && b[6] === 0xCF && b[7] === 0x11) {
      return 'wmv';
    }
    if (b.length >= 3 && ContainerProbe.match(b, 0, 'FLV')) {
      return 'flv';
    }
    if (b.length >= 189 && b[0] === 0x47 &&
      (b[188] === 0x47 || (b.length >= 193 && b[192] === 0x47))) {
      return 'ts';
    }
    // M2TS wraps each 188-byte packet in a 4-byte timestamp prefix.
    if (b.length >= 197 && b[4] === 0x47 && b[196] === 0x47) {
      return 'ts';
    }
    return 'unknown';
  }

  private static merge(head: Uint8Array, tail: ArrayBuffer | undefined): Uint8Array {
    if (tail === undefined) {
      return head;
    }
    const t = new Uint8Array(tail);
    const out = new Uint8Array(head.length + t.length);
    out.set(head, 0);
    out.set(t, head.length);
    return out;
  }

  // Every track has its own stsd box, so walk all of them: the first one is
  // usually video and a single-box scan would miss the audio sample entries.
  private static parseStsd(b: Uint8Array, video: string[], audio: string[]): void {
    let from = 0;
    while (from < b.length) {
      const pos = ContainerProbe.findFrom(b, 'stsd', from);
      if (pos < 4 || pos + 16 > b.length) {
        return;
      }
      const boxStart = pos - 4;
      const boxSize = ContainerProbe.u32(b, boxStart);
      const end = boxSize > 0 ? Math.min(b.length, boxStart + boxSize) : b.length;
      const count = ContainerProbe.u32(b, pos + 8);
      let p = pos + 12;
      for (let i = 0; i < count && p + 8 <= end; i++) {
        const entrySize = ContainerProbe.u32(b, p);
        const fourcc = ContainerProbe.ascii(b, p + 4, 4);
        ContainerProbe.addFourcc(fourcc, video, audio);
        if (entrySize < 8) {
          break;
        }
        p += entrySize;
      }
      from = pos + 4;
    }
  }

  private static addFourcc(fourcc: string, video: string[], audio: string[]): void {
    for (const pair of MP4_VIDEO) {
      if (pair.key === fourcc) {
        video.push(pair.codec);
        return;
      }
    }
    for (const pair of MP4_AUDIO) {
      if (pair.key === fourcc) {
        audio.push(pair.codec);
        return;
      }
    }
  }

  private static u32(b: Uint8Array, p: number): number {
    if (p < 0 || p + 4 > b.length) {
      return 0;
    }
    return ((b[p] << 24) | (b[p + 1] << 16) | (b[p + 2] << 8) | b[p + 3]) >>> 0;
  }

  private static ascii(b: Uint8Array, p: number, n: number): string {
    let s = '';
    for (let i = 0; i < n && p + i < b.length; i++) {
      s += String.fromCharCode(b[p + i]);
    }
    return s;
  }

  private static match(b: Uint8Array, p: number, text: string): boolean {
    if (p < 0 || p + text.length > b.length) {
      return false;
    }
    for (let i = 0; i < text.length; i++) {
      if (b[p + i] !== text.charCodeAt(i)) {
        return false;
      }
    }
    return true;
  }

  private static find(b: Uint8Array, text: string): number {
    return ContainerProbe.findFrom(b, text, 0);
  }

  private static findFrom(b: Uint8Array, text: string, start: number): number {
    const n = text.length;
    for (let i = Math.max(0, start); i + n <= b.length; i++) {
      if (ContainerProbe.match(b, i, text)) {
        return i;
      }
    }
    return -1;
  }
}
