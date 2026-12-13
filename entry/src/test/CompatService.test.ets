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

    it('mkvHevcAc3IsPlayable', 0, () => {
      const decision = CompatService.evaluate(probe('mkv', ['hevc'], ['ac3']), 'a.mkv', false);
      expect(decision.verdict).assertEqual('playable');
    });

    it('aviMpeg4IsPlayable', 0, () => {
      expect(CompatService.evaluate(probe('avi', ['mpeg4'], ['mp3']), 'a.avi', false).verdict)
        .assertEqual('playable');
    });

    it('wmv3IsPlayable', 0, () => {
      expect(CompatService.evaluate(probe('wmv', ['wmv3'], ['wmav2']), 'a.wmv', false).verdict)
        .assertEqual('playable');
    });

    it('wmv2Warns', 0, () => {
      const decision = CompatService.evaluate(probe('wmv', ['wmv2'], ['wmav2']), 'a.wmv', false);
      expect(decision.verdict).assertEqual('warning');
      expect(decision.reason.length > 0).assertTrue();
    });

    it('wvc1Warns', 0, () => {
      expect(CompatService.evaluate(probe('wmv', ['wvc1'], []), 'a.wmv', false).verdict)
        .assertEqual('warning');
    });

    it('flv1Warns', 0, () => {
      expect(CompatService.evaluate(probe('flv', ['flv1'], ['mp3']), 'a.flv', false).verdict)
        .assertEqual('warning');
    });

    it('eac3Warns', 0, () => {
      expect(CompatService.evaluate(probe('mkv', ['h264'], ['eac3']), 'a.mkv', false).verdict)
        .assertEqual('warning');
    });

    it('webmIsPlayable', 0, () => {
      expect(CompatService.evaluate(probe('webm', ['vp9'], ['opus']), 'a.webm', false).verdict)
        .assertEqual('playable');
    });

    it('rmvbRv40IsPlayable', 0, () => {
      expect(CompatService.evaluate(probe('rmvb', ['rv40'], ['cook']), 'a.rmvb', false).verdict)
        .assertEqual('playable');
    });

    it('movH264Upgraded', 0, () => {
      expect(CompatService.evaluate(probe('mov', ['h264'], ['aac']), 'a.mov', false).verdict)
        .assertEqual('playable');
    });

    it('unknownKeepsExtensionRule', 0, () => {
      expect(CompatService.evaluate(probe('unknown', [], []), 'a.mp4', false).verdict)
        .assertEqual('unknown');
    });

    it('probesLegacyContainers', 0, () => {
      expect(CompatService.shouldProbe('a.avi')).assertTrue();
      expect(CompatService.shouldProbe('a.wmv')).assertTrue();
      expect(CompatService.shouldProbe('a.flv')).assertTrue();
      expect(CompatService.shouldProbe('a.rmvb')).assertTrue();
      expect(CompatService.shouldProbe('a.mkv')).assertFalse();
      expect(CompatService.shouldProbe('a.mp4')).assertFalse();
    });

    it('cacheFreshness', 0, () => {
      const record: CompatRecord = {
        key: 'k', size: 10, mtime: 100, verdict: 'playable', reason: '',
        container: 'mp4', videoCodecs: '', audioCodecs: '', updatedAt: 1, version: 2
      };
      expect(CompatService.isFresh(record, 10, 100)).assertTrue();
      expect(CompatService.isFresh(record, 11, 100)).assertFalse();
      expect(CompatService.isFresh(record, 10, 101)).assertFalse();
      const old: CompatRecord = {
        key: 'k', size: 10, mtime: 100, verdict: 'blocked', reason: '',
        container: 'avi', videoCodecs: '', audioCodecs: '', updatedAt: 1
      };
      expect(CompatService.isFresh(old, 10, 100)).assertFalse();
    });
  });
}
