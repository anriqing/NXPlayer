import { describe, it, expect } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { media } from '@kit.MediaKit';
import { LocalHttpServer } from '../../../main/ets/service/http/LocalHttpServer';
import { RangeReader } from '../../../main/ets/service/http/ReadAheadCache';

// Serves an in-memory copy of the bundled sample video through the same
// loopback HTTP proxy SMB playback uses, then probes it with
// AVMetadataExtractor. This gates the SMB thumbnail/cover path end to end:
// cleartext loopback policy, the local HTTP server, Range responses, and
// URL-sourced metadata/frame extraction.
class MemoryReader implements RangeReader {
  private bytes: Uint8Array;

  constructor(bytes: Uint8Array) {
    this.bytes = bytes;
  }

  async read(offset: number, length: number): Promise<ArrayBuffer> {
    return this.bytes.slice(offset, offset + length).buffer;
  }
}

export default function smbExtractorTest() {
  describe('SmbExtractor', () => {
    it('urlMetadataAndFrame', 0, async () => {
      const ctx = abilityDelegatorRegistry.getAbilityDelegator().getAppContext();
      const content = ctx.resourceManager.getRawFileContentSync('sample.mp4');
      const server = new LocalHttpServer();
      let extractor: media.AVMetadataExtractor | undefined = undefined;
      try {
        await server.ensureStarted();
        const id = server.register('sample.mp4', content.length, new MemoryReader(content));
        extractor = await media.createAVMetadataExtractor();
        await extractor.setUrlSource(server.url(id));
        const meta = await extractor.fetchMetadata();
        const duration = meta.duration === undefined ? 0 : Number(meta.duration);
        expect(duration > 0).assertTrue();
        const pm = await extractor.fetchFrameByTime(1000 * 1000,
          media.AVImageQueryOptions.AV_IMAGE_QUERY_CLOSEST, { width: 320, height: 180 });
        try {
          const info = await pm.getImageInfo();
          expect(info.size.width > 0).assertTrue();
        } finally {
          await pm.release();
        }
      } finally {
        if (extractor !== undefined) {
          try {
            await extractor.release();
          } catch (e) {
            // A failed release must not mask the assertions above.
          }
        }
        await server.stop();
      }
    });
  });
}
