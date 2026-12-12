import { describe, it, expect } from '@ohos/hypium';
import { parseRange, RangeKind } from '../main/ets/service/http/RangeParser';

export default function rangeParserTest() {
  describe('RangeParser', () => {
    it('none', 0, () => {
      const r = parseRange(undefined, 1000);
      expect(r.kind).assertEqual(RangeKind.NONE);
    });
    it('closed', 0, () => {
      const r = parseRange('bytes=0-99', 1000);
      expect(r.kind).assertEqual(RangeKind.OK);
      expect(r.start).assertEqual(0);
      expect(r.end).assertEqual(99);
    });
    it('openEnd', 0, () => {
      const r = parseRange('bytes=900-', 1000);
      expect(r.start).assertEqual(900);
      expect(r.end).assertEqual(999);
    });
    it('suffix', 0, () => {
      const r = parseRange('bytes=-100', 1000);
      expect(r.start).assertEqual(900);
      expect(r.end).assertEqual(999);
    });
    it('outOfRange', 0, () => {
      expect(parseRange('bytes=1000-1200', 1000).kind).assertEqual(RangeKind.INVALID);
    });
    it('multiRangeRejected', 0, () => {
      expect(parseRange('bytes=0-1,5-6', 1000).kind).assertEqual(RangeKind.INVALID);
    });
    it('garbageRejected', 0, () => {
      expect(parseRange('bytes=abc', 1000).kind).assertEqual(RangeKind.INVALID);
    });
  });
}
