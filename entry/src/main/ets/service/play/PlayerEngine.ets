import { media } from '@kit.MediaKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { PlaybackTarget, TargetKind } from '../media/MediaSource';

// Thin wrapper around AVPlayer that owns a single playback session: surface
// attachment, URL selection (fd:// vs http), state-driven prepare/play and the
// transport controls the player page exposes. One instance per player page.
export interface PlayerCallbacks {
  onState: (state: string) => void;
  onError: (message: string) => void;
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
    if (this.player !== undefined && this.player.state === 'initialized') {
      this.player.surfaceId = surfaceId;
      this.requestPrepare();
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
      callbacks.onState(state);
      if (state === 'initialized') {
        // Wait for the surface before preparing; if it is already known, bind it
        // now (this is the only state where surfaceId may be assigned).
        if (this.surfaceId !== '') {
          player.surfaceId = this.surfaceId;
          this.requestPrepare();
        }
      } else if (state === 'prepared') {
        player.play();
      }
    });
    player.on('error', (err: BusinessError) => {
      callbacks.onError(`无法播放（错误码 ${err.code}）`);
    });
    player.url = target.kind === TargetKind.HTTP ? target.url : `fd://${target.fd}`;
  }

  play(): void {
    this.player?.play();
  }

  pause(): void {
    this.player?.pause();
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
    if (this.player !== undefined) {
      try {
        await this.player.seek(ms, media.SeekMode.SEEK_PREV_SYNC);
      } catch (err) {
        console.warn(`seek 失败: ${(err as BusinessError).message}`);
      }
    }
  }

  // API 26 exposes setPlaybackRate(rate: number) for arbitrary speeds;
  // setPlaybackSpeed does not exist on this SDK's AVPlayer.
  // `rate` is a playback speed multiplier (1.0 is normal speed), clamped to the
  // range AVPlayer reliably supports.
  async setSpeed(rate: number): Promise<void> {
    if (this.player !== undefined) {
      const clamped = Math.min(8.0, Math.max(0.125, rate));
      this.player.setPlaybackRate(clamped);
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
