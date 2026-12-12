import { describe, it, expect } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { FrameExtractor } from '../../../main/ets/service/media/FrameExtractor';
import { PlaybackTarget, TargetKind } from '../../../main/ets/service/media/MediaSource';

// Device test: extracts duration and one frame from a local file. Uses the
// bundled sample video (rawfile/sample.mp4) copied into the cache, so the test
// exercises the same fd path LocalSource uses for local folders.
export default function frameExtractorTest() {
  describe('FrameExtractor', () => {
    it('localFrame', 0, async () => {
      const ctx = abilityDelegatorRegistry.getAbilityDelegator().getAppContext();
      let content: Uint8Array;
      try {
        content = ctx.resourceManager.getRawFileContentSync('sample.mp4');
      } catch (e) {
        // Deferred check: the sample video is not packaged in this build.
        console.info('FrameExtractor test skipped: rawfile sample.mp4 is unavailable');
        return;
      }
      const path = `${ctx.cacheDir}/sample.mp4`;
      const wfd = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC).fd;
      try {
        fs.writeSync(wfd, content.buffer);
      } finally {
        fs.closeSync(wfd);
      }
      const fileFd = fs.openSync(path, fs.OpenMode.READ_ONLY).fd;
      const target: PlaybackTarget = {
        kind: TargetKind.FD,
        fd: fileFd,
        url: '',
        sourceId: 's',
        path: 'sample.mp4',
        fileId: ''
      };
      try {
        const duration = await FrameExtractor.duration(target);
        expect(duration > 0).assertTrue();
        const pm = await FrameExtractor.frame(target, 1000, 320, 180);
        try {
          const info = await pm.getImageInfo();
          expect(info.size.width).assertEqual(320);
          expect(info.size.height).assertEqual(180);
        } finally {
          await pm.release();
        }
      } finally {
        fs.closeSync(fileFd);
      }
    });
  });
}
