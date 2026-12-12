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

  attachSurface(surfaceId: string): void {
    this.surfaceId = surfaceId;
    if (this.player !== undefined) {
      this.player.surfaceId = surfaceId;
    }
  }

  async prepare(target: PlaybackTarget, callbacks: PlayerCallbacks): Promise<void> {
    this.currentTarget = target;
    const player = await media.createAVPlayer();
    this.player = player;
    player.on('stateChange', (state: media.AVPlayerState) => {
      callbacks.onState(state);
      if (state === 'initialized') {
        player.prepare();
      } else if (state === 'prepared') {
        player.play();
      }
    });
    player.on('error', (err: BusinessError) => {
      callbacks.onError(`无法播放（错误码 ${err.code}）`);
    });
    if (this.surfaceId !== '') {
      player.surfaceId = this.surfaceId;
    }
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
      await this.player.seek(ms, media.SeekMode.SEEK_PREV_SYNC);
    }
  }

  // API 26 exposes setPlaybackRate(rate: number) for arbitrary speeds;
  // setPlaybackSpeed does not exist on this SDK's AVPlayer.
  async setSpeed(speed: number): Promise<void> {
    if (this.player !== undefined) {
      this.player.setPlaybackRate(speed);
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
