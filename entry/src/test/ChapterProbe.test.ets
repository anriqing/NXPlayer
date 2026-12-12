import { describe, it, expect } from '@ohos/hypium';
import { ChapterProbe } from '../main/ets/service/compat/ChapterProbe';

function u32(n: number): number[] {
  return [(n >>> 24) & 0xFF, (n >>> 16) & 0xFF, (n >>> 8) & 0xFF, n & 0xFF];
}

function u64(n: number): number[] {
  const high = Math.floor(n / 4294967296);
  const low = n >>> 0;
  return u32(high).concat(u32(low));
}

function element(id: number[], data: number[]): number[] {
  return id.concat([0x80 | data.length]).concat(data);
}

export default function chapterProbeTest() {
  describe('ChapterProbe', () => {
    it('parsesMp4Chpl', 0, () => {
      const title = [73, 110, 116, 114, 111]; // Intro
      const payload = [0, 0, 0, 0, 0, 0, 0, 0, 1]
        .concat(u64(5000 * 10000)).concat([5]).concat(title);
      const atom = u32(8 + payload.length).concat([99, 104, 112, 108]).concat(payload);
      const chapters = ChapterProbe.parseMp4(new Uint8Array(atom));
      expect(chapters.length).assertEqual(1);
      expect(chapters[0].startMs).assertEqual(5000);
      expect(chapters[0].title).assertEqual('Intro');
    });

    it('parsesMkvChapters', 0, () => {
      const title = [73, 110, 116, 114, 111];
      const time = element([0x91], [0, 0, 0, 0, 0, 0, 0x13, 0x88]); // 5000
      const chapString = element([0x85], title);
      const display = element([0x80], chapString);
      const atom = element([0xB6], time.concat(display));
      const edition = element([0x45, 0xB9], atom);
      const chapters = element([0x10, 0x43, 0xA7, 0x70], edition);
      const parsed = ChapterProbe.parseMkv(new Uint8Array(chapters));
      expect(parsed.length).assertEqual(1);
      expect(parsed[0].startMs).assertEqual(5000);
      expect(parsed[0].title).assertEqual('Intro');
    });

    it('returnsEmptyOnBrokenInput', 0, () => {
      expect(ChapterProbe.parseMkv(new Uint8Array([1, 2, 3])).length).assertEqual(0);
      expect(ChapterProbe.parseMp4(new Uint8Array([1, 2, 3])).length).assertEqual(0);
    });
  });
}
