import { describe, it, expect } from '@ohos/hypium';
import { FileType } from '../main/ets/utils/FileType';

export default function fileTypeTest() {
  describe('FileType', () => {
    it('isPlayable', 0, () => {
      expect(FileType.isPlayable('a.MKV')).assertTrue();
      expect(FileType.isPlayable('b.ts')).assertTrue();
      expect(FileType.isPlayable('c.m2ts')).assertTrue();
      expect(FileType.isPlayable('d.m4v')).assertTrue();
      expect(FileType.isPlayable('e.avi')).assertFalse();
      expect(FileType.isPlayable('noext')).assertFalse();
    });
    it('isVideo', 0, () => {
      expect(FileType.isVideo('a.rmvb')).assertTrue();
      expect(FileType.isVideo('a.txt')).assertFalse();
    });
    it('contentType', 0, () => {
      expect(FileType.contentType('a.mkv')).assertEqual('video/x-matroska');
      expect(FileType.contentType('a.ts')).assertEqual('video/mp2t');
      expect(FileType.contentType('a.mp4')).assertEqual('video/mp4');
    });
  });
}
