import { describe, it, expect } from '@ohos/hypium';
import { FileType } from '../main/ets/utils/FileType';

export default function fileTypeTest() {
  describe('FileType', () => {
    it('isPlayable', 0, () => {
      expect(FileType.isPlayable('a.MKV')).assertTrue();
      expect(FileType.isPlayable('b.ts')).assertTrue();
      expect(FileType.isPlayable('c.m2ts')).assertTrue();
      expect(FileType.isPlayable('d.m4v')).assertTrue();
      expect(FileType.isPlayable('e.avi')).assertTrue();
      expect(FileType.isPlayable('f.wmv')).assertTrue();
      expect(FileType.isPlayable('g.rmvb')).assertTrue();
      expect(FileType.isPlayable('h.flv')).assertTrue();
      expect(FileType.isPlayable('i.webm')).assertTrue();
      expect(FileType.isPlayable('j.mov')).assertTrue();
      expect(FileType.isPlayable('k.3gp')).assertTrue();
      expect(FileType.isPlayable('l.mpg')).assertTrue();
      expect(FileType.isPlayable('m.vob')).assertTrue();
      expect(FileType.isPlayable('n.f4v')).assertTrue();
      expect(FileType.isPlayable('o.iso')).assertFalse();
      expect(FileType.isPlayable('noext')).assertFalse();
    });
    it('isVideo', 0, () => {
      expect(FileType.isVideo('a.rmvb')).assertTrue();
      expect(FileType.isVideo('b.avi')).assertTrue();
      expect(FileType.isVideo('c.iso')).assertFalse();
      expect(FileType.isVideo('d.txt')).assertFalse();
    });
    it('contentType', 0, () => {
      expect(FileType.contentType('a.mkv')).assertEqual('video/x-matroska');
      expect(FileType.contentType('a.ts')).assertEqual('video/mp2t');
      expect(FileType.contentType('a.mp4')).assertEqual('video/mp4');
      expect(FileType.contentType('a.avi')).assertEqual('video/x-msvideo');
      expect(FileType.contentType('a.rmvb')).assertEqual('video/vnd.rn-realvideo');
      expect(FileType.contentType('a.flv')).assertEqual('video/x-flv');
      expect(FileType.contentType('a.mov')).assertEqual('video/quicktime');
      expect(FileType.contentType('a.3gp')).assertEqual('video/3gpp');
      expect(FileType.contentType('a.f4v')).assertEqual('video/x-f4v');
    });
  });
}
