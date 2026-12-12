import { AppContext } from '../common/AppContext';
import { PlayerParams } from '../common/NavigationRoutes';
import { PlayerEngine, PlayerCallbacks } from '../service/play/PlayerEngine';
import { MediaSource, PlaybackTarget } from '../service/media/MediaSource';
import { MediaSourceFactory } from '../service/media/MediaSourceFactory';
import { SmbCredential } from '../service/smb/SmbClient';
import { PlayerControls } from '../components/PlayerControls';

// Full-screen playback page. Owns the PlayerEngine plus the source stream it
// opened; on disappear the engine is released first, then the source stream is
// unregistered (order matters: AVPlayer may still read from the fd).
@Component
export struct PlayerPage {
  params: PlayerParams = { sourceId: '', path: '' };
  @Consume('pathStack') pathStack: NavPathStack;
  @State positionMs: number = 0;
  @State durationMs: number = 0;
  @State playing: boolean = false;
  @State showControls: boolean = true;
  @State error: string = '';
  private engine: PlayerEngine = new PlayerEngine();
  private source: MediaSource | undefined = undefined;
  private currentTarget: PlaybackTarget | undefined = undefined;
  private timer: number = -1;
  private xController: XComponentController = new XComponentController();

  async aboutToAppear(): Promise<void> {
    const source = AppContext.sourceStore.get(this.params.sourceId);
    if (source === undefined) {
      this.error = '来源不存在';
      return;
    }
    const credential = await AppContext.credentials.get(source.id);
    const cred: SmbCredential = credential === undefined
      ? { user: '', password: '', domain: '' }
      : credential;
    this.source = await MediaSourceFactory.create(source, AppContext.httpServer, cred);
    const target = await this.source.openForPlayback(this.params.path);
    this.currentTarget = target;
    const callbacks: PlayerCallbacks = {
      onState: (state: string) => {
        if (state === 'prepared') {
          this.durationMs = this.engine.duration();
          this.playing = true;
        }
        if (state === 'completed') {
          this.playing = false;
        }
      },
      onError: (message: string) => {
        this.error = message;
      }
    };
    await this.engine.prepare(target, callbacks);
    this.timer = setInterval(() => {
      this.positionMs = this.engine.position();
      if (this.engine.duration() > 0) {
        this.durationMs = this.engine.duration();
      }
    }, 500);
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
    }
    const target = this.currentTarget;
    this.currentTarget = undefined;
    this.engine.release().then(async () => {
      if (this.source !== undefined && target !== undefined) {
        await this.source.releasePlayback(target);
      }
    });
  }

  private jump(deltaMs: number): void {
    const next = Math.max(0, Math.min(this.durationMs, this.engine.position() + deltaMs));
    this.engine.seek(next);
    this.positionMs = next;
  }

  build() {
    NavDestination() {
      Stack() {
        XComponent({ id: 'video', type: XComponentType.SURFACE, controller: this.xController })
          .width('100%').height('100%')
          .onLoad(() => {
            this.engine.attachSurface(this.xController.getXComponentSurfaceId());
          })
          .onClick(() => this.showControls = !this.showControls)
        if (this.error !== '') {
          Column({ space: 12 }) {
            Text(this.error).fontColor(Color.White)
            Button('返回').onClick(() => this.pathStack.pop())
          }
        } else if (this.showControls) {
          PlayerControls({
            title: this.params.path,
            positionMs: this.positionMs,
            durationMs: this.durationMs,
            playing: this.playing,
            onBack: () => this.pathStack.pop(),
            onTogglePlay: () => {
              if (this.playing) {
                this.engine.pause();
                this.playing = false;
              } else {
                this.engine.play();
                this.playing = true;
              }
            },
            onSeek: (ms: number) => {
              this.engine.seek(ms);
              this.positionMs = ms;
            },
            onJump: (deltaMs: number) => this.jump(deltaMs)
          })
        }
      }.width('100%').height('100%').backgroundColor(Color.Black)
    }
    .hideTitleBar(true)
    .backgroundColor(Color.Black)
  }
}
