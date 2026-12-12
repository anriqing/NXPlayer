import { describe, it, expect } from '@ohos/hypium';
import { CompatService } from '../main/ets/service/compat/CompatService';
import { CompatRecord, ContainerKind, ProbeResult } from '../main/ets/model/Compat';

function probe(container: ContainerKind, video: string[], audio: string[]): ProbeResult {
  return { container: container, videoCodecs: video, audioCodecs: audio };
}

export default function compatServiceTest() {
  describe('CompatService', () => {
    it('mp4H264AacIsPlayable', 0, () => {
      const decision = CompatService.evaluate(probe('mp4', ['h264'], ['aac']), 'a.mp4', false);
      expect(decision.verdict).assertEqual('playable');
    });

    it('mkvHevcAc3Warns', 0, () => {
      const decision = CompatService.evaluate(probe('mkv', ['hevc'], ['ac3']), 'a.mkv', false);
      expect(decision.verdict).assertEqual('warning');
      expect(decision.reason.length > 0).assertTrue();
    });

    it('aviBlocked', 0, () => {
      expect(CompatService.evaluate(probe('avi', [], []), 'a.avi', false).verdict)
        .assertEqual('blocked');
    });

    it('movH264Upgraded', 0, () => {
      expect(CompatService.evaluate(probe('mov', ['h264'], ['aac']), 'a.mov', false).verdict)
        .assertEqual('playable');
    });

    it('unknownKeepsExtensionRule', 0, () => {
      expect(CompatService.evaluate(probe('unknown', [], []), 'a.mp4', false).verdict)
        .assertEqual('unknown');
    });

    it('cacheFreshness', 0, () => {
      const record: CompatRecord = {
        key: 'k', size: 10, mtime: 100, verdict: 'playable', reason: '',
        container: 'mp4', videoCodecs: '', audioCodecs: '', updatedAt: 1
      };
      expect(CompatService.isFresh(record, 10, 100)).assertTrue();
      expect(CompatService.isFresh(record, 11, 100)).assertFalse();
      expect(CompatService.isFresh(record, 10, 101)).assertFalse();
    });
  });
}
