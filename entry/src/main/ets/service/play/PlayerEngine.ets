import { media } from '@kit.MediaKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { PlaybackTarget, TargetKind } from '../media/MediaSource';

// Thin wrapper around AVPlayer that owns a single playback session: surface
// attachment, URL selection (fd:// vs http), state-driven prepare/play and the
// transport controls the player page exposes. One instance per player page.
export interface PlayerCallbacks {
  onState: (state: string) => void;
  onError: (message: string, code: number) => void;
  onBuffering?: (buffering: boolean) => void;
  onVideoSize?: (width: number, height: number) => void;
}

export class PlayerEngine {
  private player: media.AVPlayer | undefined = undefined;
  private surfaceId: string = '';
  private currentTarget: PlaybackTarget | undefined = undefined;
  // The SDK only accepts surfaceId while the player is in the `initialized`
  // state, and prepare() must be called exactly once. Both the stateChange
  // handler and attachSurface may race to start preparation, so this flag
  // makes whichever path arrives first the winner.
  private preparedRequested: boolean = false;

  attachSurface(surfaceId: string): void {
    this.surfaceId = surfaceId;
    const player = this.player;
    if (player === undefined) {
      return;
    }
    // A recreated XComponent surface (e.g. after rotation) delivers a new id.
    // Bind it whenever the player is past the url-assignment stage; only an
    // 'initialized' player still needs prepare() kicked off.
    const state = player.state;
    if (state === 'initialized') {
      player.surfaceId = surfaceId;
      this.requestPrepare();
    } else if (state === 'prepared' || state === 'playing' || state === 'paused') {
      player.surfaceId = surfaceId;
    }
  }

  private requestPrepare(): void {
    if (this.preparedRequested || this.player === undefined) {
      return;
    }
    this.preparedRequested = true;
    this.player.prepare().catch((err: BusinessError) => {
      console.warn(`prepare 失败: ${err.message}`);
    });
  }

  async prepare(target: PlaybackTarget, callbacks: PlayerCallbacks): Promise<void> {
    this.currentTarget = target;
    this.preparedRequested = false;
    const player = await media.createAVPlayer();
    this.player = player;
    player.on('stateChange', (state: media.AVPlayerState) => {
      // videoScaleType is writable from 'prepared' on. Apply SCALED_ASPECT
      // (letterbox; preserve aspect ratio) before the page is notified, because
      // its 'prepared' handler may call play() immediately, so vertical videos
      // are letterboxed from the first frame. A later manual scale cycle still
      // overrides this.
      if (state === 'prepared') {
        player.videoScaleType = media.VideoScaleType.VIDEO_SCALE_TYPE_SCALED_ASPECT;
      }
      callbacks.onState(state);
      if (state === 'initialized') {
        // Wait for the surface before preparing; if it is already known, bind it
        // now (this is the only state where surfaceId may be assigned).
        if (this.surfaceId !== '') {
          player.surfaceId = this.surfaceId;
          this.requestPrepare();
        }
      }
      // No automatic play() on 'prepared': the page sequences the resume seek
      // (if any) before starting playback. Calling play() while a seek is still
      // in flight is rejected with 5400102 (operation not allowed).
    });
    player.on('error', (err: BusinessError) => {
      callbacks.onError(`无法播放（错误码 ${err.code}）`, err.code);
    });
    try {
      player.on('bufferingUpdate', (info: media.BufferingInfoType) => {
        if (callbacks.onBuffering === undefined) {
          return;
        }
        if (info === media.BufferingInfoType.BUFFERING_START) {
          callbacks.onBuffering(true);
        } else if (info === media.BufferingInfoType.BUFFERING_END) {
          callbacks.onBuffering(false);
        }
      });
    } catch (e) {
      console.warn(`注册缓冲事件失败: ${(e as Error).message}`);
    }
    try {
      player.on('videoSizeChange', (width: number, height: number) => {
        if (callbacks.onVideoSize !== undefined) {
          callbacks.onVideoSize(width, height);
        }
      });
    } catch (e) {
      console.warn(`注册画面尺寸事件失败: ${(e as Error).message}`);
    }
    player.url = target.kind === TargetKind.HTTP ? target.url : `fd://${target.fd}`;
  }

  play(): void {
    const player = this.player;
    if (player === undefined) {
      return;
    }
    const state = player.state;
    if (state === 'completed') {
      // AVPlayer does not restart from 'completed'; rewind, then play on the
      // seekDone event (with a timer fallback for devices that omit it).
      try {
        const resume = (): void => {
          try {
            player.off('seekDone', resume);
          } catch (e) {
            // Already removed or unsupported.
          }
          player.play().catch((err: BusinessError) => {
            console.warn(`重播失败: ${err.message}`);
          });
        };
        player.on('seekDone', resume);
        player.seek(0, media.SeekMode.SEEK_PREV_SYNC);
        setTimeout(() => {
          if (player.state === 'paused' || player.state === 'completed') {
            resume();
          }
        }, 400);
      } catch (e) {
        console.warn(`重播 seek 失败: ${(e as Error).message}`);
      }
      return;
    }
    if (state !== 'prepared' && state !== 'paused') {
      return;
    }
    player.play().catch((err: BusinessError) => {
      console.warn(`play 失败: ${err.message}`);
    });
  }

  pause(): void {
    const player = this.player;
    if (player === undefined) {
      return;
    }
    const state = player.state;
    if (state !== 'playing' && state !== 'paused') {
      return;
    }
    player.pause().catch((err: BusinessError) => {
      console.warn(`pause 失败: ${err.message}`);
    });
  }

  isPlaying(): boolean {
    return this.player?.state === 'playing';
  }

  position(): number {
    return this.player?.currentTime ?? 0;
  }

  duration(): number {
    return this.player?.duration ?? 0;
  }

  async seek(ms: number): Promise<void> {
    const player = this.player;
    if (player === undefined) {
      return;
    }
    const state = player.state;
    if (state !== 'prepared' && state !== 'playing' && state !== 'paused' && state !== 'completed') {
      return;
    }
    try {
      await player.seek(ms, media.SeekMode.SEEK_PREV_SYNC);
    } catch (err) {
      console.warn(`seek 失败: ${(err as BusinessError).message}`);
    }
  }

  async seekAccurate(ms: number): Promise<void> {
    const player = this.player;
    if (player === undefined) {
      return;
    }
    const state = player.state;
    if (state !== 'prepared' && state !== 'playing' && state !== 'paused' &&
      state !== 'completed') {
      return;
    }
    try {
      await player.seek(ms, media.SeekMode.SEEK_CLOSEST);
    } catch (err) {
      console.warn(`精确 seek 失败: ${(err as BusinessError).message}`);
    }
  }

  // API 26 exposes setPlaybackRate(rate: number) for arbitrary speeds;
  // setPlaybackSpeed does not exist on this SDK's AVPlayer.
  // `rate` is a playback speed multiplier (1.0 is normal speed), clamped to the
  // range AVPlayer reliably supports.
  async setSpeed(rate: number): Promise<void> {
    const player = this.player;
    if (player === undefined) {
      return;
    }
    const state = player.state;
    if (state !== 'prepared' && state !== 'playing' && state !== 'paused') {
      return;
    }
    try {
      const clamped = Math.min(8.0, Math.max(0.125, rate));
      await player.setPlaybackRate(clamped);
    } catch (err) {
      console.warn(`设置倍速失败: ${(err as BusinessError).message}`);
    }
  }

  setScale(mode: media.VideoScaleType): void {
    if (this.player !== undefined) {
      this.player.videoScaleType = mode;
    }
  }

  setVolume(volume: number): void {
    if (this.player !== undefined) {
      this.player.setVolume(volume);
    }
  }

  async release(): Promise<void> {
    if (this.player !== undefined) {
      const p = this.player;
      this.player = undefined;
      await p.release();
    }
  }
}
