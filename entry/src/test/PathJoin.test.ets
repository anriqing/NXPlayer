import { describe, it, expect } from '@ohos/hypium';
import { joinRelative } from '../main/ets/service/media/MediaSource';

export default function pathJoinTest() {
  describe('PathJoin', () => {
    it('emptyParent', 0, () => {
      expect(joinRelative('', 'a.mkv')).assertEqual('a.mkv');
    });
    it('nested', 0, () => {
      expect(joinRelative('剧集/S02', 'a.mkv')).assertEqual('剧集/S02/a.mkv');
    });
    it('trailingSlash', 0, () => {
      expect(joinRelative('剧集/', 'a.mkv')).assertEqual('剧集/a.mkv');
    });
  });
}
