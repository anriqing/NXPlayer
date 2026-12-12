import { media } from '@kit.MediaKit';
import { image } from '@kit.ImageKit';
import { PlaybackTarget, TargetKind } from './MediaSource';

// Extracts metadata and single frames from a playback target. Local files are
// read through fd-based extractors; SMB entries arrive as HTTP targets pointing
// at the local proxy, so the URL source path is used for them. Every extractor
// is released in finally so failed probes never leak native resources.
export class FrameExtractor {
  // Duration in milliseconds, or 0 when the metadata has none.
  static async duration(target: PlaybackTarget): Promise<number> {
    const extractor = await media.createAVMetadataExtractor();
    try {
      if (target.kind === TargetKind.HTTP) {
        await extractor.setUrlSource(target.url);
      } else {
        extractor.fdSrc = { fd: target.fd };
      }
      const meta = await extractor.fetchMetadata();
      const value = meta.duration === undefined ? 0 : Number(meta.duration);
      return Number.isFinite(value) ? value : 0;
    } finally {
      // Await so the fd is fully released before the caller reuses it (e.g.
      // duration() then frame() on the same PlaybackTarget).
      try {
        await extractor.release();
      } catch (e) {
        // A failed release must not mask the extracted result.
      }
    }
  }

  static async frame(target: PlaybackTarget, positionMs: number, width: number,
    height: number): Promise<image.PixelMap> {
    const timeUs = Math.max(0, positionMs) * 1000;
    if (target.kind === TargetKind.HTTP) {
      const extractor = await media.createAVMetadataExtractor();
      try {
        await extractor.setUrlSource(target.url);
        return await extractor.fetchFrameByTime(timeUs, media.AVImageQueryOptions.AV_IMAGE_QUERY_CLOSEST, {
          width: width,
          height: height
        });
      } finally {
        try {
          await extractor.release();
        } catch (e) {
          // A failed release must not mask the extracted frame.
        }
      }
    }
    const generator = await media.createAVImageGenerator();
    try {
      generator.fdSrc = { fd: target.fd };
      return await generator.fetchFrameByTime(timeUs, media.AVImageQueryOptions.AV_IMAGE_QUERY_CLOSEST, {
        width: width,
        height: height
      });
    } finally {
      try {
        await generator.release();
      } catch (e) {
        // A failed release must not mask the extracted frame.
      }
    }
  }

  // 10% into the video, capped at 5 minutes; 0 when the duration is unknown.
  static defaultPosition(durationMs: number): number {
    if (durationMs <= 0) {
      return 0;
    }
    return Math.min(durationMs * 0.1, 300000);
  }
}
