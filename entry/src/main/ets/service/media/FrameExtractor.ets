import { media } from '@kit.MediaKit';
import { image } from '@kit.ImageKit';
import { PlaybackTarget, TargetKind } from './MediaSource';
import { withTimeout } from '../../utils/Async';
import { Limits } from '../../common/Constants';

export interface MediaProbe {
  durationMs: number;
  width: number;
  height: number;
}

// Extracts metadata and single frames from a playback target. Local files are
// read through fd-based extractors; SMB entries arrive as HTTP targets pointing
// at the local proxy, so the URL source path is used for them. Every extractor
// is released in finally so failed probes never leak native resources, and each
// native call is bounded so a slow file cannot hang its caller indefinitely.
export class FrameExtractor {
  // Duration and resolution in one pass. Unsupported fields come back as 0.
  static async probe(target: PlaybackTarget): Promise<MediaProbe> {
    const extractor = await media.createAVMetadataExtractor();
    try {
      return await withTimeout((async (): Promise<MediaProbe> => {
        if (target.kind === TargetKind.HTTP) {
          await extractor.setUrlSource(target.url);
        } else {
          extractor.fdSrc = { fd: target.fd };
        }
        const meta = await extractor.fetchMetadata();
        const duration = meta.duration === undefined ? 0 : Number(meta.duration);
        const width = meta.videoWidth === undefined ? 0 : Number(meta.videoWidth);
        const height = meta.videoHeight === undefined ? 0 : Number(meta.videoHeight);
        return {
          durationMs: Number.isFinite(duration) ? duration : 0,
          width: Number.isFinite(width) ? width : 0,
          height: Number.isFinite(height) ? height : 0
        };
      })(), Limits.DURATION_TIMEOUT_MS, '读取元数据');
    } finally {
      // Await so the fd is fully released before the caller reuses it (e.g.
      // probe() then frame() on the same PlaybackTarget).
      try {
        await extractor.release();
      } catch (e) {
        // A failed release must not mask the extracted result.
      }
    }
  }

  static async duration(target: PlaybackTarget): Promise<number> {
    return (await FrameExtractor.probe(target)).durationMs;
  }

  // Returns the frame at positionMs at the video's original size, then scales it
  // down (never up) so its longest side is at most max(width, height). Asking
  // the SDK for a fixed width/height would stretch non-16:9 (e.g. vertical)
  // video, so the size request is left empty and the aspect ratio is preserved.
  static async frame(target: PlaybackTarget, positionMs: number, width: number,
    height: number): Promise<image.PixelMap> {
    const timeUs = Math.max(0, positionMs) * 1000;
    // Empty params: omit width/height so the SDK returns the frame at its
    // original size. A fixed size request would distort the aspect ratio.
    const params: media.PixelMapParams = {};
    let pixelMap: image.PixelMap;
    if (target.kind === TargetKind.HTTP) {
      const extractor = await media.createAVMetadataExtractor();
      try {
        pixelMap = await withTimeout((async (): Promise<image.PixelMap> => {
          await extractor.setUrlSource(target.url);
          return extractor.fetchFrameByTime(timeUs,
            media.AVImageQueryOptions.AV_IMAGE_QUERY_CLOSEST, params);
        })(), Limits.FRAME_TIMEOUT_MS, '取帧');
      } finally {
        try {
          await extractor.release();
        } catch (e) {
          // A failed release must not mask the extracted frame.
        }
      }
    } else {
      const generator = await media.createAVImageGenerator();
      try {
        pixelMap = await withTimeout((async (): Promise<image.PixelMap> => {
          generator.fdSrc = { fd: target.fd };
          return generator.fetchFrameByTime(timeUs,
            media.AVImageQueryOptions.AV_IMAGE_QUERY_CLOSEST, params);
        })(), Limits.FRAME_TIMEOUT_MS, '取帧');
      } finally {
        try {
          await generator.release();
        } catch (e) {
          // A failed release must not mask the extracted frame.
        }
      }
    }
    try {
      const info = await pixelMap.getImageInfo();
      const maxDim = Math.max(width, height);
      const longest = Math.max(info.size.width, info.size.height);
      const scale = Math.min(1, maxDim / longest);
      if (scale < 1) {
        await pixelMap.scale(scale, scale);
      }
      return pixelMap;
    } catch (e) {
      // Never leak the decoded frame if measuring/scaling it fails.
      try {
        await pixelMap.release();
      } catch (releaseErr) {
        // Best effort; the original error is what the caller needs.
      }
      throw e as Error;
    }
  }

  static async frameOriginal(target: PlaybackTarget, positionMs: number): Promise<image.PixelMap> {
    return FrameExtractor.frame(target, positionMs, Number.MAX_SAFE_INTEGER,
      Number.MAX_SAFE_INTEGER);
  }

  // Extracts a bounded sequence of frames, one at a time. Cancellation is checked
  // between frames so a user can stop a GIF without waiting for all of them.
  static async frameSequence(target: PlaybackTarget, startMs: number, intervalMs: number,
    count: number, maxSide: number, isCancelled: () => boolean,
    onFrame: (index: number) => void): Promise<image.PixelMap[]> {
    const frames: image.PixelMap[] = [];
    try {
      for (let i = 0; i < count; i++) {
        if (isCancelled()) {
          break;
        }
        frames.push(await FrameExtractor.frame(target, startMs + i * intervalMs,
          maxSide, maxSide));
        onFrame(i + 1);
      }
      return frames;
    } catch (e) {
      for (const frame of frames) {
        try {
          await frame.release();
        } catch (releaseErr) {
          // Best effort; the original error is what the caller needs.
        }
      }
      throw e as Error;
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
