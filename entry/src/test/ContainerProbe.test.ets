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

    it('unknownOnGarbage', 0, () => {
      const result = ContainerProbe.sniff(buffer([0, 1, 2, 3, 4]), undefined, 5);
      expect(result.container).assertEqual('unknown');
    });
  });
}
