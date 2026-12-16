import { describe, it, expect } from '@ohos/hypium';
import { decodeSubtitle } from '../../../main/ets/service/subtitle/SubtitleCodec';

function bytesBuffer(values: number[]): ArrayBuffer {
  const arr = new Uint8Array(values.length);
  for (let i = 0; i < values.length; i++) {
    arr[i] = values[i];
  }
  return arr.buffer;
}

export default function subtitleCodecTest() {
  describe('SubtitleCodec', () => {
    it('decodesUtf8WithBomAndStripsBom', 0, () => {
      const bytes = [0xEF, 0xBB, 0xBF, 0x68, 0x65, 0x6C, 0x6C, 0x6F];
      expect(decodeSubtitle(bytesBuffer(bytes))).assertEqual('hello');
    });

    it('decodesUtf8Chinese', 0, () => {
      // UTF-8 bytes for 中文字幕
      const bytes = [
        0xE4, 0xB8, 0xAD, 0xE6, 0x96, 0x87,
        0xE5, 0xAD, 0x97, 0xE5, 0xB9, 0x95
      ];
      expect(decodeSubtitle(bytesBuffer(bytes))).assertEqual('中文字幕');
    });

    it('decodesUtf16LeWithBomChinese', 0, () => {
      // BOM LE + 你好 (U+4F60, U+597D)
      const bytes = [0xFF, 0xFE, 0x60, 0x4F, 0x7D, 0x59];
      expect(decodeSubtitle(bytesBuffer(bytes))).assertEqual('你好');
    });

    it('decodesUtf16BeWithBomChinese', 0, () => {
      // BOM BE + 你好 (U+4F60, U+597D)
      const bytes = [0xFE, 0xFF, 0x4F, 0x60, 0x59, 0x7D];
      expect(decodeSubtitle(bytesBuffer(bytes))).assertEqual('你好');
    });

    it('decodesGbkToGb18030Chinese', 0, () => {
      // GBK bytes for 你好
      const bytes = [0xC4, 0xE3, 0xBA, 0xC3];
      expect(decodeSubtitle(bytesBuffer(bytes))).assertEqual('你好');
    });

    it('decodesEmptyInput', 0, () => {
      expect(decodeSubtitle(bytesBuffer([]))).assertEqual('');
    });
  });
}
