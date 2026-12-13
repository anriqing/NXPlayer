import { describe, it, expect } from '@ohos/hypium';
import { ContainerProbe } from '../main/ets/service/compat/ContainerProbe';

function ascii(s: string): number[] {
  const out: number[] = [];
  for (let i = 0; i < s.length; i++) {
    out.push(s.charCodeAt(i));
  }
  return out;
}

function append(base: number[], add: number[]): number[] {
  const out = base.slice();
  for (const v of add) {
    out.push(v);
  }
  return out;
}

function buffer(values: number[]): ArrayBuffer {
  const bytes = new Uint8Array(values.length);
  for (let i = 0; i < values.length; i++) {
    bytes[i] = values[i];
  }
  return bytes.buffer;
}

function flvSample(videoCodec: number, audioFormat: number): number[] {
  let flv: number[] = ascii('FLV');
  flv = append(flv, [1, 5, 0, 0, 0, 9]);
  flv = append(flv, [0, 0, 0, 0]);
  flv = append(flv, [9, 0, 0, 5, 0, 0, 0, 0, 0, 0, 0]);
  flv = append(flv, [(videoCodec === 7 ? 0x17 : 0x12), 0, 0, 0, 0]);
  flv = append(flv, [0, 0, 0, 16]);
  flv = append(flv, [8, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0]);
  flv = append(flv, [(audioFormat << 4) | 0x0F, 0]);
  flv = append(flv, [0, 0, 0, 13]);
  return flv;
}

function tsPacket(pid: number, pusi: boolean, payload: number[]): number[] {
  const packet: number[] = new Array<number>(188).fill(0xFF);
  packet[0] = 0x47;
  packet[1] = (pusi ? 0x40 : 0) | ((pid >> 8) & 0x1F);
  packet[2] = pid & 0xFF;
  packet[3] = 0x10;
  for (let i = 0; i < payload.length && 4 + i < 188; i++) {
    packet[4 + i] = payload[i];
  }
  return packet;
}

export default function containerProbeTest() {
  describe('ContainerProbe', () => {
    it('detectsMp4AndCodecs', 0, () => {
      let head: number[] = [0, 0, 0, 16];
      head = append(head, ascii('ftyp'));
      head = append(head, ascii('isom'));
      head = append(head, [0, 0, 0, 0]);
      head = append(head, [0, 0, 0, 48]);
      head = append(head, ascii('stsd'));
      head = append(head, [0, 0, 0, 0]);
      head = append(head, [0, 0, 0, 2]);
      head = append(head, [0, 0, 0, 16]);
      head = append(head, ascii('avc1'));
      head = append(head, [0, 0, 0, 0]);
      head = append(head, [0, 0, 0, 0]);
      head = append(head, [0, 0, 0, 16]);
      head = append(head, ascii('mp4a'));
      head = append(head, [0, 0, 0, 0]);
      head = append(head, [0, 0, 0, 0]);
      const result = ContainerProbe.sniff(buffer(head), undefined, head.length);
      expect(result.container).assertEqual('mp4');
      expect(result.videoCodecs.includes('h264')).assertTrue();
      expect(result.audioCodecs.join(',')).assertEqual('aac');
    });

    it('detectsMatroskaHevcAc3', 0, () => {
      let head: number[] = [0x1A, 0x45, 0xDF, 0xA3];
      head = append(head, ascii('matroska'));
      head = append(head, ascii('V_MPEGH/ISO/HEVC'));
      head = append(head, ascii('A_AC3'));
      const result = ContainerProbe.sniff(buffer(head), undefined, head.length);
      expect(result.container).assertEqual('mkv');
      expect(result.videoCodecs.includes('hevc')).assertTrue();
      expect(result.audioCodecs.includes('ac3')).assertTrue();
    });

    it('detectsAviRmvbWmvTs', 0, () => {
      let avi: number[] = ascii('RIFF');
      avi = append(avi, [0, 0, 0, 0]);
      avi = append(avi, ascii('AVI '));
      expect(ContainerProbe.sniff(buffer(avi), undefined, avi.length).container).assertEqual('avi');

      const rm = ascii('.RMF');
      expect(ContainerProbe.sniff(buffer(rm), undefined, rm.length).container).assertEqual('rmvb');

      const wmv = [0x30, 0x26, 0xB2, 0x75, 0x8E, 0x66, 0xCF, 0x11,
        0xA6, 0xD9, 0x00, 0xAA, 0x00, 0x62, 0xCE, 0x6C];
      expect(ContainerProbe.sniff(buffer(wmv), undefined, wmv.length).container).assertEqual('wmv');

      const ts: number[] = [];
      for (let i = 0; i < 376; i++) {
        ts.push(i % 188 === 0 ? 0x47 : 0);
      }
      expect(ContainerProbe.sniff(buffer(ts), undefined, ts.length).container).assertEqual('ts');
    });

    it('parsesSeparateVideoAndAudioTracks', 0, () => {
      let head: number[] = [0, 0, 0, 16];
      head = append(head, ascii('ftyp'));
      head = append(head, ascii('isom'));
      head = append(head, [0, 0, 0, 0]);
      // Video trak stsd.
      head = append(head, [0, 0, 0, 32]);
      head = append(head, ascii('stsd'));
      head = append(head, [0, 0, 0, 0, 0, 0, 0, 1]);
      head = append(head, [0, 0, 0, 16]);
      head = append(head, ascii('avc1'));
      head = append(head, [0, 0, 0, 0, 0, 0, 0, 0]);
      // Audio trak stsd.
      head = append(head, [0, 0, 0, 32]);
      head = append(head, ascii('stsd'));
      head = append(head, [0, 0, 0, 0, 0, 0, 0, 1]);
      head = append(head, [0, 0, 0, 16]);
      head = append(head, ascii('ac-3'));
      head = append(head, [0, 0, 0, 0, 0, 0, 0, 0]);
      const result = ContainerProbe.sniff(buffer(head), undefined, head.length);
      expect(result.container).assertEqual('mp4');
      expect(result.videoCodecs.join(',')).assertEqual('h264');
      expect(result.audioCodecs.join(',')).assertEqual('ac3');
    });

    it('detectsMoreMp4Fourccs', 0, () => {
      let head: number[] = [0, 0, 0, 16];
      head = append(head, ascii('ftyp'));
      head = append(head, ascii('isom'));
      head = append(head, [0, 0, 0, 0]);
      head = append(head, [0, 0, 0, 96]);
      head = append(head, ascii('stsd'));
      head = append(head, [0, 0, 0, 0, 0, 0, 0, 5]);
      head = append(head, [0, 0, 0, 16]);
      head = append(head, ascii('mp4v'));
      head = append(head, [0, 0, 0, 0, 0, 0, 0, 0]);
      head = append(head, [0, 0, 0, 16]);
      head = append(head, ascii('s263'));
      head = append(head, [0, 0, 0, 0, 0, 0, 0, 0]);
      head = append(head, [0, 0, 0, 16]);
      head = append(head, ascii('mjpg'));
      head = append(head, [0, 0, 0, 0, 0, 0, 0, 0]);
      head = append(head, [0, 0, 0, 16]);
      head = append(head, ascii('samr'));
      head = append(head, [0, 0, 0, 0, 0, 0, 0, 0]);
      head = append(head, [0, 0, 0, 16]);
      head = append(head, ascii('fLaC'));
      head = append(head, [0, 0, 0, 0, 0, 0, 0, 0]);
      const result = ContainerProbe.sniff(buffer(head), undefined, head.length);
      expect(result.videoCodecs.join(',')).assertEqual('mpeg4,h263,mjpeg');
      expect(result.audioCodecs.join(',')).assertEqual('amr,flac');
    });

    it('detectsMoreMatroskaCodecs', 0, () => {
      let head: number[] = [0x1A, 0x45, 0xDF, 0xA3];
      head = append(head, ascii('matroska'));
      head = append(head, ascii('V_MPEG4/ISO/ASP'));
      head = append(head, ascii('V_MS/VFW/FOURCC'));
      head = append(head, ascii('WMV3'));
      head = append(head, ascii('A_FLAC'));
      head = append(head, ascii('A_MPEG/L2'));
      const result = ContainerProbe.sniff(buffer(head), undefined, head.length);
      expect(result.videoCodecs.join(',')).assertEqual('mpeg4,wmv3');
      expect(result.audioCodecs.join(',')).assertEqual('mp2,flac');
    });

    it('detectsAviCodecs', 0, () => {
      let avi: number[] = ascii('RIFF');
      avi = append(avi, [0, 0, 0, 0]);
      avi = append(avi, ascii('AVI '));
      avi = append(avi, ascii('LIST'));
      avi = append(avi, [0, 0, 0, 0]);
      avi = append(avi, ascii('hdrl'));
      avi = append(avi, ascii('strh'));
      avi = append(avi, [0, 0, 0, 56]);
      avi = append(avi, ascii('vids'));
      avi = append(avi, ascii('XVID'));
      avi = append(avi, new Array<number>(48).fill(0));
      avi = append(avi, ascii('strf'));
      avi = append(avi, [0, 0, 0, 40]);
      avi = append(avi, [40, 0, 0, 0]);
      avi = append(avi, [0, 0, 0, 0, 0, 0, 0, 0]);
      avi = append(avi, [1, 0, 24, 0]);
      avi = append(avi, ascii('XVID'));
      avi = append(avi, new Array<number>(20).fill(0));
      avi = append(avi, ascii('strh'));
      avi = append(avi, [0, 0, 0, 56]);
      avi = append(avi, ascii('auds'));
      avi = append(avi, [0, 0, 0, 0]);
      avi = append(avi, new Array<number>(48).fill(0));
      avi = append(avi, ascii('strf'));
      avi = append(avi, [0, 0, 0, 18]);
      avi = append(avi, [0x55, 0x00]);
      avi = append(avi, new Array<number>(16).fill(0));
      const result = ContainerProbe.sniff(buffer(avi), undefined, avi.length);
      expect(result.container).assertEqual('avi');
      expect(result.videoCodecs.join(',')).assertEqual('mpeg4');
      expect(result.audioCodecs.join(',')).assertEqual('mp3');
    });

    it('detectsRealMediaCodecs', 0, () => {
      let rm: number[] = ascii('.RMF');
      rm = append(rm, ascii('RV40'));
      rm = append(rm, ascii('cook'));
      const result = ContainerProbe.sniff(buffer(rm), undefined, rm.length);
      expect(result.container).assertEqual('rmvb');
      expect(result.videoCodecs.join(',')).assertEqual('rv40');
      expect(result.audioCodecs.join(',')).assertEqual('cook');
    });

    it('detectsFlvCodecs', 0, () => {
      const avc: number[] = flvSample(7, 10);
      const avcResult = ContainerProbe.sniff(buffer(avc), undefined, avc.length);
      expect(avcResult.container).assertEqual('flv');
      expect(avcResult.videoCodecs.join(',')).assertEqual('h264');
      expect(avcResult.audioCodecs.join(',')).assertEqual('aac');

      const spark: number[] = flvSample(2, 2);
      const sparkResult = ContainerProbe.sniff(buffer(spark), undefined, spark.length);
      expect(sparkResult.videoCodecs.join(',')).assertEqual('flv1');
      expect(sparkResult.audioCodecs.join(',')).assertEqual('mp3');
    });

    it('detectsTsPmtCodecs', 0, () => {
      const pat: number[] = tsPacket(0, true, [
        0x00, 0x00, 0xB0, 0x0D, 0x00, 0x01, 0xC1, 0x00, 0x00,
        0x00, 0x01, 0xE1, 0x00, 0x00, 0x00, 0x00, 0x00
      ]);
      const pmt: number[] = tsPacket(0x100, true, [
        0x00, 0x02, 0xB0, 0x17, 0x00, 0x01, 0xC1, 0x00, 0x00,
        0x01, 0x01, 0xF0, 0x00,
        0x1B, 0x01, 0x01, 0xF0, 0x00,
        0x0F, 0x01, 0x02, 0xF0, 0x00,
        0x00, 0x00, 0x00, 0x00
      ]);
      const head = append(pat, pmt);
      const result = ContainerProbe.sniff(buffer(head), undefined, head.length);
      expect(result.container).assertEqual('ts');
      expect(result.videoCodecs.includes('h264')).assertTrue();
      expect(result.audioCodecs.includes('aac')).assertTrue();
    });

    it('detectsAsfWmv3', 0, () => {
      let wmv: number[] = [0x30, 0x26, 0xB2, 0x75, 0x8E, 0x66, 0xCF, 0x11,
        0xA6, 0xD9, 0x00, 0xAA, 0x00, 0x62, 0xCE, 0x6C];
      wmv = append(wmv, ascii('WMV3'));
      const result = ContainerProbe.sniff(buffer(wmv), undefined, wmv.length);
      expect(result.container).assertEqual('wmv');
      expect(result.videoCodecs.includes('wmv3')).assertTrue();
    });

    it('unknownOnGarbage', 0, () => {
      const result = ContainerProbe.sniff(buffer([0, 1, 2, 3, 4]), undefined, 5);
      expect(result.container).assertEqual('unknown');
    });
  });
}
