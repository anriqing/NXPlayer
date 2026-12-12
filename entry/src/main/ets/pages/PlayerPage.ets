import { AppContext } from '../common/AppContext';
import { PlayerParams } from '../common/NavigationRoutes';
import { PlayerEngine, PlayerCallbacks } from '../service/play/PlayerEngine';
import { MediaSource, PlaybackTarget } from '../service/media/MediaSource';
import { MediaSourceFactory } from '../service/media/MediaSourceFactory';
import { SmbCredential } from '../service/smb/SmbClient';
import { PlayerControls } from '../components/PlayerControls';
import { ProgressStore, shouldResume } from '../service/play/ProgressStore';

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
  @State isDragging: boolean = false;
  private engine: PlayerEngine = new PlayerEngine();
  private source: MediaSource | undefined = undefined;
  private currentTarget: PlaybackTarget | undefined = undefined;
  private timer: number = -1;
  private disposed: boolean = false;
  private progressKey: string = '';
  private lastSavedMs: number = -1;
  private pendingSeekMs: number = -1;
  private xController: XComponentController = new XComponentController();

  async aboutToAppear(): Promise<void> {
    const source = AppContext.sourceStore.get(this.params.sourceId);
    if (source === undefined) {
      this.error = '来源不存在';
      return;
    }
    try {
      const credential = await AppContext.credentials.get(source.id);
      if (this.disposed) {
        return;
      }
      const cred: SmbCredential = credential === undefined
        ? { user: '', password: '', domain: '' }
        : credential;
      const mediaSource = await MediaSourceFactory.create(source, AppContext.httpServer, cred);
      this.source = mediaSource;
      if (this.disposed) {
        return;
      }
      // Identify the file by size too, so a replaced file never resumes at a
      // stale offset. stat() is cheap (one metadata round trip).
      const info = await mediaSource.stat(this.params.path);
      if (this.disposed) {
        return;
      }
      this.progressKey = await ProgressStore.keyOf(this.params.sourceId, this.params.path, info.size);
      const saved = AppContext.progressStore.get(this.progressKey);
      if (saved !== undefined && shouldResume(saved.positionMs, saved.durationMs)) {
        this.pendingSeekMs = saved.positionMs;
      }
      const target = await mediaSource.openForPlayback(this.params.path);
      if (this.disposed) {
        await mediaSource.releasePlayback(target);
        return;
      }
      this.currentTarget = target;
      const callbacks: PlayerCallbacks = {
        onState: (state: string) => {
          if (state === 'prepared') {
            this.durationMs = this.engine.duration();
            if (this.pendingSeekMs > 0) {
              this.engine.seek(this.pendingSeekMs);
              this.positionMs = this.pendingSeekMs;
              this.getUIContext().getPromptAction().showToast({
                message: `从 ${this.format(this.pendingSeekMs)} 继续播放`
              });
              this.pendingSeekMs = -1;
            }
          } else if (state === 'playing') {
            this.playing = true;
          } else if (state === 'paused' || state === 'completed') {
            this.playing = false;
          }
        },
        onError: (message: string) => {
          this.error = message;
        }
      };
      await this.engine.prepare(target, callbacks);
      if (this.disposed) {
        // The page went away while prepare() was resolving; make sure the
        // AVPlayer and the opened stream do not leak.
        await this.engine.release();
        await mediaSource.releasePlayback(target);
        this.currentTarget = undefined;
        return;
      }
      this.timer = setInterval(() => {
        if (this.isDragging) {
          return;
        }
        this.positionMs = this.engine.position();
        if (this.engine.duration() > 0) {
          this.durationMs = this.engine.duration();
        }
        this.saveProgress();
      }, 500);
    } catch (e) {
      if (!this.disposed) {
        this.error = `无法打开视频：${(e as Error).message}`;
      }
      const target = this.currentTarget;
      this.currentTarget = undefined;
      if (target !== undefined && this.source !== undefined) {
        try {
          await this.source.releasePlayback(target);
        } catch (releaseErr) {
          console.warn(`释放播放流失败: ${(releaseErr as Error).message}`);
        }
      }
      await this.engine.release();
    }
  }

  aboutToDisappear(): void {
    // Save while the engine is still alive, before the release below. After
    // `disposed` is set no further progress is written.
    this.saveProgress();
    this.disposed = true;
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
    const target = this.currentTarget;
    this.currentTarget = undefined;
    this.engine.release().then(async () => {
      if (this.source !== undefined && target !== undefined) {
        await this.source.releasePlayback(target);
      }
    }).catch((err: Error) => {
      console.warn(`释放播放器失败: ${err.message}`);
    });
  }

  private jump(deltaMs: number): void {
    const next = Math.max(0, Math.min(this.durationMs, this.engine.position() + deltaMs));
    this.engine.seek(next).catch((err: Error) => {
      console.warn(`跳转失败: ${err.message}`);
    });
    this.positionMs = next;
  }

  private format(ms: number): string {
    const total = Math.floor(ms / 1000);
    const m = Math.floor(total / 60);
    const s = total % 60;
    return `${m}:${s < 10 ? '0' : ''}${s}`;
  }

  // Persists at most once per second of movement; skips when the duration is
  // unknown, during a slider drag, and after the page has been disposed.
  // lastSavedMs === -1 forces the next call (used by "restart from head").
  private saveProgress(): void {
    if (this.progressKey === '' || this.disposed || this.isDragging) {
      return;
    }
    const pos = this.engine.position();
    const duration = this.engine.duration();
    if (duration <= 0) {
      return;
    }
    if (this.lastSavedMs >= 0 && Math.abs(pos - this.lastSavedMs) < 1000) {
      return;
    }
    this.lastSavedMs = pos;
    AppContext.progressStore.put(this.progressKey, {
      positionMs: pos,
      durationMs: duration,
      updatedAt: Date.now()
    });
    AppContext.progressStore.save();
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
          .gesture(LongPressGesture().onAction(() => {
            // Restart from the head and clear the stored resume point so the
            // next open starts at 0 too.
            this.engine.seek(0);
            this.positionMs = 0;
            this.lastSavedMs = -1;
            this.saveProgress();
          }))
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
              // `playing` is derived from AVPlayer stateChange events; just
              // issue the command and let the engine state drive the icon.
              if (this.playing) {
                this.engine.pause();
                this.saveProgress();
              } else {
                this.engine.play();
              }
            },
            onSeek: (ms: number) => {
              this.engine.seek(ms).catch((err: Error) => {
                console.warn(`seek 失败: ${err.message}`);
              });
              this.positionMs = ms;
            },
            onSeekStateChange: (dragging: boolean) => {
              this.isDragging = dragging;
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
