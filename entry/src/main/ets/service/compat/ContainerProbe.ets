import { ContainerKind, ProbeResult } from '../../model/Compat';

interface CodecPair {
  key: string;
  codec: string;
}

const MP4_VIDEO: CodecPair[] = [
  { key: 'avc1', codec: 'h264' },
  { key: 'avc3', codec: 'h264' },
  { key: 'hvc1', codec: 'hevc' },
  { key: 'hev1', codec: 'hevc' },
  { key: 'dvh1', codec: 'hevc' },
  { key: 'dvhe', codec: 'hevc' },
  { key: 'vp09', codec: 'vp9' },
  { key: 'av01', codec: 'av1' },
  { key: 'mp4v', codec: 'mpeg4' },
  { key: 's263', codec: 'h263' },
  { key: 'h263', codec: 'h263' },
  { key: 'mjpg', codec: 'mjpeg' },
  { key: 'dvav', codec: 'dvvideo' },
  { key: 'dva1', codec: 'dvvideo' }
];

const MP4_AUDIO: CodecPair[] = [
  { key: 'mp4a', codec: 'aac' },
  { key: 'ac-3', codec: 'ac3' },
  { key: 'ec-3', codec: 'eac3' },
  { key: 'dtsc', codec: 'dts' },
  { key: 'dtsh', codec: 'dts' },
  { key: 'dtsl', codec: 'dts' },
  { key: '.mp3', codec: 'mp3' },
  { key: 'Opus', codec: 'opus' },
  { key: 'alac', codec: 'alac' },
  { key: 'samr', codec: 'amr' },
  { key: 'sawb', codec: 'amr' },
  { key: 'fLaC', codec: 'flac' },
  { key: 'sowt', codec: 'pcm' },
  { key: 'twos', codec: 'pcm' },
  { key: 'lpcm', codec: 'pcm' }
];

const MKV_VIDEO: CodecPair[] = [
  { key: 'V_MPEG4/ISO/AVC', codec: 'h264' },
  { key: 'V_MPEGH/ISO/HEVC', codec: 'hevc' },
  { key: 'V_MPEG4/ISO/ASP', codec: 'mpeg4' },
  { key: 'V_MPEG4/ISO/SP', codec: 'mpeg4' },
  { key: 'V_MPEG2', codec: 'mpeg2' },
  { key: 'V_MPEG1', codec: 'mpeg1' },
  { key: 'V_VP9', codec: 'vp9' },
  { key: 'V_VP8', codec: 'vp8' },
  { key: 'V_AV1', codec: 'av1' },
  { key: 'V_MJPEG', codec: 'mjpeg' },
  { key: 'V_THEORA', codec: 'theora' },
  { key: 'V_REAL/RV40', codec: 'rv40' },
  { key: 'V_REAL/RV30', codec: 'rv30' }
];

const MKV_AUDIO: CodecPair[] = [
  { key: 'A_AAC', codec: 'aac' },
  { key: 'A_AC3', codec: 'ac3' },
  { key: 'A_EAC3', codec: 'eac3' },
  { key: 'A_DTS', codec: 'dts' },
  { key: 'A_MPEG/L3', codec: 'mp3' },
  { key: 'A_MPEG/L2', codec: 'mp2' },
  { key: 'A_OPUS', codec: 'opus' },
  { key: 'A_TRUEHD', codec: 'truehd' },
  { key: 'A_VORBIS', codec: 'vorbis' },
  { key: 'A_FLAC', codec: 'flac' },
  { key: 'A_ALAC', codec: 'alac' },
  { key: 'A_PCM/INT/LIT', codec: 'pcm' }
];

const AVI_VIDEO: CodecPair[] = [
  { key: 'XVID', codec: 'mpeg4' },
  { key: 'DIVX', codec: 'mpeg4' },
  { key: 'DX50', codec: 'mpeg4' },
  { key: 'MP4V', codec: 'mpeg4' },
  { key: 'FMP4', codec: 'mpeg4' },
  { key: 'H264', codec: 'h264' },
  { key: 'X264', codec: 'h264' },
  { key: 'AVC1', codec: 'h264' },
  { key: 'H265', codec: 'hevc' },
  { key: 'HEVC', codec: 'hevc' },
  { key: 'MJPG', codec: 'mjpeg' },
  { key: 'JPEG', codec: 'mjpeg' },
  { key: 'WMV3', codec: 'wmv3' },
  { key: 'WVC1', codec: 'wvc1' },
  { key: 'WMV2', codec: 'wmv2' },
  { key: 'WMV1', codec: 'wmv1' },
  { key: 'MP43', codec: 'msmpeg4v3' },
  { key: 'MP42', codec: 'msmpeg4v2' },
  { key: 'H263', codec: 'h263' },
  { key: 'DVSD', codec: 'dvvideo' }
];

const AVI_AUDIO_TAGS: Map<number, string> = new Map<number, string>([
  [0x0001, 'pcm'],
  [0x0003, 'pcm'],
  [0x0006, 'pcm'],
  [0x0007, 'pcm'],
  [0x0050, 'mp2'],
  [0x0055, 'mp3'],
  [0x00FF, 'aac'],
  [0x0160, 'wmav1'],
  [0x0161, 'wmav2'],
  [0x0162, 'wmapro'],
  [0x2000, 'ac3'],
  [0x2001, 'dts']
]);

const RM_VIDEO: CodecPair[] = [
  { key: 'RV40', codec: 'rv40' },
  { key: 'RV30', codec: 'rv30' },
  { key: 'RV20', codec: 'rv20' },
  { key: 'RV10', codec: 'rv10' }
];

const RM_AUDIO: CodecPair[] = [
  { key: 'cook', codec: 'cook' },
  { key: 'sipr', codec: 'sipr' },
  { key: 'raac', codec: 'aac' },
  { key: 'racp', codec: 'aac' }
];

const ASF_VIDEO: CodecPair[] = [
  { key: 'WMV3', codec: 'wmv3' },
  { key: 'WVC1', codec: 'wvc1' },
  { key: 'WMV2', codec: 'wmv2' },
  { key: 'WMV1', codec: 'wmv1' },
  { key: 'MP43', codec: 'msmpeg4v3' },
  { key: 'MP42', codec: 'msmpeg4v2' }
];

const TS_VIDEO: Map<number, string> = new Map<number, string>([
  [0x01, 'mpeg1'],
  [0x02, 'mpeg2'],
  [0x10, 'mpeg4'],
  [0x1B, 'h264'],
  [0x24, 'hevc'],
  [0x42, 'av1'],
  [0xEA, 'vc1']
]);

const TS_AUDIO: Map<number, string> = new Map<number, string>([
  [0x03, 'mp2'],
  [0x04, 'mp2'],
  [0x0F, 'aac'],
  [0x11, 'aac'],
  [0x81, 'ac3'],
  [0x82, 'dts'],
  [0x83, 'truehd'],
  [0x84, 'truehd'],
  [0x85, 'dts'],
  [0x86, 'dts'],
  [0x87, 'eac3']
]);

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
    const video: string[] = [];
    const audio: string[] = [];
    if (container === 'mp4' || container === 'mov') {
      const merged = ContainerProbe.merge(bytes, tail);
      ContainerProbe.parseStsd(merged, video, audio);
    } else if (container === 'mkv' || container === 'webm') {
      ContainerProbe.parseMatroska(bytes, video, audio);
    } else if (container === 'avi') {
      ContainerProbe.parseAvi(bytes, video, audio);
    } else if (container === 'rmvb') {
      ContainerProbe.parsePairs(bytes, RM_VIDEO, RM_AUDIO, video, audio);
    } else if (container === 'wmv') {
      ContainerProbe.parsePairs(bytes, ASF_VIDEO, [], video, audio);
    } else if (container === 'flv') {
      ContainerProbe.parseFlv(bytes, video, audio);
    } else if (container === 'ts') {
      ContainerProbe.parseTs(bytes, video, audio);
    }
    return { container: container, videoCodecs: video, audioCodecs: audio };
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

  private static parseMatroska(b: Uint8Array, video: string[], audio: string[]): void {
    for (const pair of MKV_VIDEO) {
      if (ContainerProbe.find(b, pair.key) >= 0) {
        ContainerProbe.pushUnique(video, pair.codec);
      }
    }
    for (const pair of MKV_AUDIO) {
      if (ContainerProbe.find(b, pair.key) >= 0) {
        ContainerProbe.pushUnique(audio, pair.codec);
      }
    }
    // V_MS/VFW/FOURCC carries a traditional AVI codec private blob.
    if (ContainerProbe.find(b, 'V_MS/VFW/FOURCC') >= 0) {
      for (const pair of AVI_VIDEO) {
        if (ContainerProbe.find(b, pair.key) >= 0) {
          ContainerProbe.pushUnique(video, pair.codec);
        }
      }
    }
  }

  private static parsePairs(b: Uint8Array, videoPairs: CodecPair[], audioPairs: CodecPair[],
    video: string[], audio: string[]): void {
    for (const pair of videoPairs) {
      if (ContainerProbe.find(b, pair.key) >= 0) {
        ContainerProbe.pushUnique(video, pair.codec);
      }
    }
    for (const pair of audioPairs) {
      if (ContainerProbe.find(b, pair.key) >= 0) {
        ContainerProbe.pushUnique(audio, pair.codec);
      }
    }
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
        ContainerProbe.pushUnique(video, pair.codec);
        return;
      }
    }
    for (const pair of MP4_AUDIO) {
      if (pair.key === fourcc) {
        ContainerProbe.pushUnique(audio, pair.codec);
        return;
      }
    }
  }

  private static parseAvi(b: Uint8Array, video: string[], audio: string[]): void {
    let from = 0;
    while (from < b.length) {
      const pos = ContainerProbe.findFrom(b, 'strh', from);
      if (pos < 0 || pos + 20 > b.length) {
        return;
      }
      const type = ContainerProbe.ascii(b, pos + 8, 4);
      const handler = ContainerProbe.ascii(b, pos + 12, 4);
      const strf = ContainerProbe.findFrom(b, 'strf', pos + 16);
      if (type === 'vids') {
        const codec = ContainerProbe.aviVideoCodec(handler, b, strf);
        if (codec !== '') {
          ContainerProbe.pushUnique(video, codec);
        }
      } else if (type === 'auds') {
        const codec = ContainerProbe.aviAudioCodec(b, strf);
        if (codec !== '') {
          ContainerProbe.pushUnique(audio, codec);
        }
      }
      from = pos + 4;
    }
  }

  private static aviVideoCodec(handler: string, b: Uint8Array, strf: number): string {
    const normalized = handler.toUpperCase();
    for (const pair of AVI_VIDEO) {
      if (pair.key === normalized) {
        return pair.codec;
      }
    }
    if (strf >= 0 && strf + 24 <= b.length) {
      const compression = ContainerProbe.ascii(b, strf + 24, 4).toUpperCase();
      for (const pair of AVI_VIDEO) {
        if (pair.key === compression) {
          return pair.codec;
        }
      }
    }
    return '';
  }

  private static aviAudioCodec(b: Uint8Array, strf: number): string {
    if (strf < 0 || strf + 10 > b.length) {
      return '';
    }
    const tag = b[strf + 8] | (b[strf + 9] << 8);
    return AVI_AUDIO_TAGS.get(tag) ?? '';
  }

  private static parseFlv(b: Uint8Array, video: string[], audio: string[]): void {
    if (b.length < 13) {
      return;
    }
    const headerSize = ContainerProbe.u32(b, 5);
    let pos = headerSize + 4;
    for (let i = 0; i < 32 && pos + 11 <= b.length; i++) {
      const tagType = b[pos];
      const dataSize = (b[pos + 1] << 16) | (b[pos + 2] << 8) | b[pos + 3];
      const dataStart = pos + 11;
      if (dataStart + dataSize > b.length) {
        return;
      }
      if (dataSize > 0) {
        if (tagType === 9) {
          const codec = ContainerProbe.flvVideoCodec(b[dataStart] & 0x0F);
          if (codec !== '') {
            ContainerProbe.pushUnique(video, codec);
          }
        } else if (tagType === 8) {
          const codec = ContainerProbe.flvAudioCodec((b[dataStart] >> 4) & 0x0F);
          if (codec !== '') {
            ContainerProbe.pushUnique(audio, codec);
          }
        }
      }
      pos = dataStart + dataSize + 4;
      if (video.length > 0 && audio.length > 0) {
        return;
      }
    }
  }

  private static flvVideoCodec(id: number): string {
    if (id === 2) {
      return 'flv1';
    }
    if (id === 4) {
      return 'vp6';
    }
    if (id === 5) {
      return 'vp6a';
    }
    if (id === 7) {
      return 'h264';
    }
    return '';
  }

  private static flvAudioCodec(format: number): string {
    if (format === 0 || format === 3) {
      return 'pcm';
    }
    if (format === 1) {
      return 'adpcm';
    }
    if (format === 2 || format === 14) {
      return 'mp3';
    }
    if (format === 10) {
      return 'aac';
    }
    if (format === 11) {
      return 'speex';
    }
    return '';
  }

  private static parseTs(b: Uint8Array, video: string[], audio: string[]): void {
    let start = 0;
    if (b.length >= 197 && b[4] === 0x47 && b[196] === 0x47) {
      start = 4;
    } else if (!(b[0] === 0x47 && b[188] === 0x47)) {
      return;
    }
    for (let p = start; p + 188 <= b.length; p += 188) {
      if (b[p] !== 0x47) {
        continue;
      }
      const pusi = (b[p + 1] & 0x40) !== 0;
      if (!pusi) {
        continue;
      }
      const afc = (b[p + 3] >> 4) & 0x03;
      if ((afc & 0x01) === 0) {
        continue;
      }
      let q = p + 4;
      if ((afc & 0x02) !== 0) {
        q += 1 + b[q];
      }
      if (q + 1 > b.length) {
        continue;
      }
      const section = q + 1 + b[q];
      if (section + 3 > b.length || b[section] !== 0x02) {
        continue;
      }
      ContainerProbe.parsePmt(b, section, video, audio);
    }
  }

  private static parsePmt(b: Uint8Array, section: number, video: string[], audio: string[]): void {
    const sectionLength = ((b[section + 1] & 0x0F) << 8) | b[section + 2];
    let end = section + 3 + sectionLength - 4;
    if (end > b.length) {
      end = b.length;
    }
    if (section + 12 > b.length) {
      return;
    }
    const programInfoLength = ((b[section + 10] & 0x0F) << 8) | b[section + 11];
    let p = section + 12 + programInfoLength;
    while (p + 5 <= end) {
      const streamType = b[p];
      const esInfoLength = ((b[p + 3] & 0x0F) << 8) | b[p + 4];
      const videoCodec = TS_VIDEO.get(streamType);
      if (videoCodec !== undefined) {
        ContainerProbe.pushUnique(video, videoCodec);
      }
      const audioCodec = TS_AUDIO.get(streamType);
      if (audioCodec !== undefined) {
        ContainerProbe.pushUnique(audio, audioCodec);
      }
      p += 5 + esInfoLength;
    }
  }

  private static pushUnique(list: string[], codec: string): void {
    if (!list.includes(codec)) {
      list.push(codec);
    }
  }

  private static u16(b: Uint8Array, p: number): number {
    if (p < 0 || p + 2 > b.length) {
      return 0;
    }
    return (b[p] << 8) | b[p + 1];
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
