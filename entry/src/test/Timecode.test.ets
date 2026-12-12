import { describe, it, expect } from '@ohos/hypium';
import { parseTimecode } from '../main/ets/utils/Timecode';

export default function timecodeTest() {
  describe('Timecode', () => {
    it('parsesHoursMinutesSeconds', 0, () => {
      expect(parseTimecode('01:23:45')).assertEqual(5025000);
      expect(parseTimecode('02:30')).assertEqual(150000);
      expect(parseTimecode('90')).assertEqual(90000);
    });
    it('rejectsMalformed', 0, () => {
      expect(parseTimecode('abc') === undefined).assertTrue();
      expect(parseTimecode('1:99') === undefined).assertTrue();
      expect(parseTimecode('') === undefined).assertTrue();
      expect(parseTimecode('-5') === undefined).assertTrue();
      expect(parseTimecode('1:2:3:4') === undefined).assertTrue();
    });
  });
}
