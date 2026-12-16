import { describe, it, expect } from '@ohos/hypium';
import {
  activeCuesAt,
  detectSubtitleEncoding,
  parseSubtitle,
  SubtitleCue,
} from '../main/ets/utils/SubtitleParser';

export default function subtitleParserTest() {
  describe('SubtitleParser', () => {
    it('parsesBasicSrtWithTagsAndCrlf', 0, () => {
      const cues = parseSubtitle(
        '1\r\n00:00:01,500 --> 00:00:03,000\r\n<i>你好</i>\r\n世界\r\n', 'srt');
      expect(cues.length).assertEqual(1);
      expect(cues[0].startMs).assertEqual(1500);
      expect(cues[0].endMs).assertEqual(3000);
      expect(cues[0].text).assertEqual('你好\n世界');
    });

    it('sortsOutOfOrderSrtCues', 0, () => {
      const text = '2\n00:00:05,000 --> 00:00:06,000\nsecond\n\n'
        + '1\n00:00:01,000 --> 00:00:02,000\nfirst\n';
      const cues = parseSubtitle(text, 'srt');
      expect(cues.length).assertEqual(2);
      expect(cues[0].text).assertEqual('first');
      expect(cues[1].text).assertEqual('second');
    });

    it('acceptsDotMillisecondAndNoIndexSrt', 0, () => {
      const text = '00:00:02.250 --> 00:00:04.500\nno index\n';
      const cues = parseSubtitle(text, 'srt');
      expect(cues.length).assertEqual(1);
      expect(cues[0].startMs).assertEqual(2250);
      expect(cues[0].endMs).assertEqual(4500);
      expect(cues[0].text).assertEqual('no index');
    });

    it('parsesVttIgnoringHeaderNoteIdAndSettings', 0, () => {
      const text = 'WEBVTT\n\n'
        + 'NOTE this is a comment\nsecond line\n\n'
        + 'cue-id-1\n'
        + '00:05.000 --> 00:07.000 align:start position:10%\n'
        + 'short time\n';
      const cues = parseSubtitle(text, 'vtt');
      expect(cues.length).assertEqual(1);
      expect(cues[0].startMs).assertEqual(5000);
      expect(cues[0].endMs).assertEqual(7000);
      expect(cues[0].text).assertEqual('short time');
    });

    it('parsesAssWithReorderedFormatAndCommas', 0, () => {
      const text = '[Script Info]\nTitle: test\n\n[Events]\n'
        + 'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n'
        + 'Dialogue: 0,0:00:01.50,0:00:04.00,Default,,0,0,0,,{\\an8}顶部\\N第二行, 带逗号\n';
      const cues = parseSubtitle(text, 'ass');
      expect(cues.length).assertEqual(1);
      expect(cues[0].startMs).assertEqual(1500);
      expect(cues[0].endMs).assertEqual(4000);
      expect(cues[0].text).assertEqual('顶部\n第二行, 带逗号');
    });

    it('parsesSsaDialogueAndHspaces', 0, () => {
      const text = '[Events]\n'
        + 'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n'
        + 'Dialogue: 0,0:00:02.00,0:00:03.25,Default,,0,0,0,,a\\hb{\\i1}c\n';
      const cues = parseSubtitle(text, 'ssa');
      expect(cues.length).assertEqual(1);
      expect(cues[0].startMs).assertEqual(2000);
      expect(cues[0].endMs).assertEqual(3250);
      expect(cues[0].text).assertEqual('a bc');
    });

    it('detectsEncodingFromBomAndUtf8Validation', 0, () => {
      expect(detectSubtitleEncoding(new Uint8Array([0xEF, 0xBB, 0xBF, 0x41]))).assertEqual('utf-8');
      expect(detectSubtitleEncoding(new Uint8Array([0xFF, 0xFE, 0x41, 0x00]))).assertEqual('utf-16le');
      expect(detectSubtitleEncoding(new Uint8Array([0xFE, 0xFF, 0x00, 0x41]))).assertEqual('utf-16be');
      // UTF-8 bytes for 中文: E4 B8 AD E6 96 87
      const utf8 = new Uint8Array([0xE4, 0xB8, 0xAD, 0xE6, 0x96, 0x87]);
      expect(detectSubtitleEncoding(utf8)).assertEqual('utf-8');
      // GBK bytes for 中文
      const gbk = new Uint8Array([0xD6, 0xD0, 0xCE, 0xC4]);
      expect(detectSubtitleEncoding(gbk)).assertEqual('gb18030');
    });

    it('rejectsOverlongAndSurrogateUtf8', 0, () => {
      expect(detectSubtitleEncoding(new Uint8Array([0xC0, 0xAF]))).assertEqual('gb18030');
      expect(detectSubtitleEncoding(new Uint8Array([0xED, 0xA0, 0x80]))).assertEqual('gb18030');
    });

    it('returnsEmptyOnGarbageAndEmptyInput', 0, () => {
      expect(parseSubtitle('garbage', 'srt').length).assertEqual(0);
      expect(parseSubtitle('', 'srt').length).assertEqual(0);
      expect(parseSubtitle('just text', 'ass').length).assertEqual(0);
      expect(parseSubtitle('00:00:05,000 --> 00:00:05,000\nzero\n', 'srt').length).assertEqual(0);
    });

    it('queriesActiveCues', 0, () => {
      const cues: SubtitleCue[] = [
        { startMs: 1000, endMs: 3000, text: 'A' },
        { startMs: 1500, endMs: 4000, text: 'B' },
      ];
      expect(activeCuesAt(cues, 1000)).assertEqual('A');
      expect(activeCuesAt(cues, 3000)).assertEqual('B');
      expect(activeCuesAt(cues, 4000)).assertEqual('');
      expect(activeCuesAt(cues, 2000)).assertEqual('A\nB');
      expect(activeCuesAt(cues, 500)).assertEqual('');
      expect(activeCuesAt(cues, 9999)).assertEqual('');
    });

    it('limitsOverlappingCuesToFour', 0, () => {
      const cues: SubtitleCue[] = [
        { startMs: 0, endMs: 5000, text: '1' },
        { startMs: 0, endMs: 5000, text: '2' },
        { startMs: 0, endMs: 5000, text: '3' },
        { startMs: 0, endMs: 5000, text: '4' },
        { startMs: 0, endMs: 5000, text: '5' },
      ];
      expect(activeCuesAt(cues, 1000)).assertEqual('1\n2\n3\n4');
    });
  });
}
