import { media } from '@kit.MediaKit';
import { window } from '@kit.ArkUI';
import { AppContext } from '../common/AppContext';
import { PlayerParams } from '../common/NavigationRoutes';
import { PlayerEngine, PlayerCallbacks } from '../service/play/PlayerEngine';
import { VolumeController } from '../service/play/VolumeController';
import { MediaSource, PlaybackTarget } from '../service/media/MediaSource';
import { MediaSourceFactory } from '../service/media/MediaSourceFactory';
import { SmbClientFactory } from '../service/smb/SmbClientFactory';
import { SmbCredential } from '../service/smb/SmbClient';
import { PlayerControls } from '../components/PlayerControls';
import { ProgressStore, shouldResume } from '../service/play/ProgressStore';
import { QueueItem } from '../service/play/PlaybackQueue';
import { PreviewSession } from '../service/thumb/PreviewStripService';
import { MediaItem } from '../model/Types';
import { Limits } from '../common/Constants';
import { TimeFormat } from '../utils/TimeFormat';

interface ClickEventWithPropagation extends ClickEvent {
  stopPropagation?: () => void;
}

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
  @State locked: boolean = false;
  @State speed: number = 1;
  // Index into cycleScale()'s modes; 0 is SCALED_ASPECT (letterbox default).
  @State scaleIndex: number = 0;
  @State showMore: boolean = false;
  @State queueVisible: boolean = false;
  @State queueItems: QueueItem[] = [];
  @State title: string = '';
  @State previewUris: string[] = [];
  @State previewIntervalMs: number = 0;
  @State previewCount: number = 0;
  @StorageProp('windowWidthVp') windowWidth: number = 360;
  private engine: PlayerEngine = new PlayerEngine();
  private volume: VolumeController = new VolumeController((v: number) => this.engine.setVolume(v));
  private seekBaseMs: number = 0;
  private mainWindow: window.Window | undefined = undefined;
  private brightnessLevel: number = 0.5;
  private brightnessLoaded: boolean = false;
  private brightnessSeeding: boolean = false;
  private volumeAccum: number = 0;
  // Manual gesture recognition state. The ArkUI GestureGroup never fired on the
  // XComponent surface (the raw touch stream does), so taps, drags and the
  // long-press are recognized here from onTouch events.
  private touchStartX: number = 0;
  private touchStartY: number = 0;
  private touchPrevX: number = 0;
  private touchPrevY: number = 0;
  private touchStartMs: number = 0;
  private touchMode: string = '';
  private touchMoved: boolean = false;
  private longPressTimer: number = -1;
  private longPressTriggered: boolean = false;
  private lastTapMs: number = 0;
  private lastTapX: number = 0;
  private lastTapY: number = 0;
  private tapTimer: number = -1;
  private source: MediaSource | undefined = undefined;
  private currentTarget: PlaybackTarget | undefined = undefined;
  private timer: number = -1;
  // Auto-hide countdown for the control overlay (only runs while playing and
  // unlocked). Every control interaction and every re-show restarts it.
  private controlsTimer: number = -1;
  private disposed: boolean = false;
  // Once the player reports 'playing', a later AVPlayer error is a mid-playback
  // interruption (network drop / file went away) rather than a failed open.
  private playbackStarted: boolean = false;
  private retrying: boolean = false;
  private advancing: boolean = false;
  private refiningError: boolean = false;
  private previewSession: PreviewSession | undefined = undefined;
  private previewStarted: boolean = false;
  private previewEpoch: number = 0;
  private progressKey: string = '';
  // Size reported by stat(), stored with history rows so the list can show the
  // file identity even though the key itself is size-independent.
  private fileSize: number = 0;
  private lastSavedMs: number = -1;
  private pendingSeekMs: number = -1;
  private resumeSeekPending: boolean = false;
  // Guards against a duplicate 'prepared' event (or a late one after a retry)
  // kicking off the resume-seek-then-play sequence twice.
  private autoPlayScheduled: boolean = false;
  // Set by 从头播放 until the engine actually reports the head position, so the
  // periodic poll / exit save cannot persist the pre-seek position.
  private restartPending: boolean = false;
  private lastDiskSaveAt: number = 0;
  private xController: XComponentController = new XComponentController();

  async aboutToAppear(): Promise<void> {
    this.title = this.params.path;
    await this.startPlayback();
  }

  // (Re)builds the whole playback pipeline: resolve source, open the stream and
  // prepare the engine. Called once on appear and again by 「重试」, which resets
  // the previous engine/stream/session first.
  private async startPlayback(): Promise<void> {
    this.error = '';
    this.playbackStarted = false;
    this.refiningError = false;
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
      // stale offset. stat() is cheap (one metadata round trip), but resume is
      // best-effort: if it fails, play without a resume point rather than
      // failing the whole open.
      try {
        const info = await mediaSource.stat(this.params.path);
        if (this.disposed) {
          return;
        }
        this.fileSize = info.size;
        this.progressKey = await ProgressStore.keyOf(this.params.sourceId, this.params.path, info.size);
        const saved = AppContext.progressStore.get(this.progressKey);
        if (saved !== undefined && shouldResume(saved.positionMs, saved.durationMs)) {
          this.pendingSeekMs = saved.positionMs;
        }
      } catch (statErr) {
        this.progressKey = '';
        console.warn(`读取文件信息失败: ${(statErr as Error).message}`);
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
            if (this.autoPlayScheduled) {
              return;
            }
            this.autoPlayScheduled = true;
            const pending = this.pendingSeekMs;
            this.pendingSeekMs = -1;
            this.startAfterPrepared(pending).catch((err: Error) => {
              console.warn(`自动播放失败: ${err.message}`);
            });
          } else if (state === 'playing') {
            this.playing = true;
            this.playbackStarted = true;
            AppContext.thumb.setPlayerPlaying(true);
            AppContext.preview.setPlayerPlaying(true);
            this.scheduleControlsHide();
          } else if (state === 'error') {
            // AVPlayer entered its fatal error state: playback cannot continue,
            // so surface the overlay even if the error callback has not filled
            // in text yet.
            this.playing = false;
            AppContext.thumb.setPlayerPlaying(false);
            AppContext.preview.setPlayerPlaying(false);
            this.clearControlsTimer();
            if (this.error === '') {
              this.error = this.playbackStarted ? '播放中断：网络或文件不可用' : '无法播放';
            }
          } else if (state === 'paused' || state === 'completed' || state === 'released') {
            this.playing = false;
            AppContext.thumb.setPlayerPlaying(false);
            AppContext.preview.setPlayerPlaying(false);
            this.clearControlsTimer();
            if (state === 'completed' && !this.disposed && AppContext.queue.hasNext()) {
              this.advanceNext().catch((err: Error) => {
                this.getUIContext().getPromptAction().showToast({ message: '无法播放下一项' });
                console.warn(`自动连播失败: ${err.message}`);
              });
            }
          }
        },
        onError: (message: string, code: number) => {
          if (code === 5400106) {
            // Unsupported audio track / codec. If video is already running this
            // must not tear it down; warn and keep the picture going.
            if (this.playbackStarted) {
              this.getUIContext().getPromptAction().showToast({
                message: '音轨/格式部分不受支持，播放可能不完整'
              });
              return;
            }
            this.error = '该视频格式/编码不被系统播放器支持（5400106）';
            this.refineError();
            return;
          }
          // Any other error interrupts playback: stop the UI and let the
          // retry/back overlay appear (a mid-playback drop is typically network
          // or the underlying file going away).
          this.playing = false;
          AppContext.thumb.setPlayerPlaying(false);
          AppContext.preview.setPlayerPlaying(false);
          this.error = this.playbackStarted ? '播放中断：网络或文件不可用' : message;
          if (!this.playbackStarted) {
            this.refineError();
          }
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
        if (this.restartPending && this.engine.position() <= 1000) {
          this.restartPending = false;
        }
        if (this.engine.duration() > 0) {
          this.durationMs = this.engine.duration();
        }
        if (!this.previewStarted && this.durationMs > 0 && this.source !== undefined) {
          this.startPreview();
        }
        this.saveProgress(false);
      }, 500);
      this.setKeepScreenOn(true);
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

  // Tears down whatever the failed attempt left behind and rebuilds from
  // scratch. Dropping the cached media source and SMB session is deliberate: a
  // dead connection would otherwise be handed back by the factories.
  private retryPlayback(): void {
    if (this.retrying) {
      return;
    }
    this.retrying = true;
    this.retryPlaybackAsync().then(() => {
      this.retrying = false;
    }).catch((err: Error) => {
      this.retrying = false;
      console.warn(`重试播放失败: ${err.message}`);
    });
  }

  private async retryPlaybackAsync(): Promise<void> {
    this.cancelPreview();
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
    AppContext.thumb.setPlayerPlaying(false);
    AppContext.preview.setPlayerPlaying(false);
    this.playing = false;
    this.isDragging = false;
    this.positionMs = 0;
    this.durationMs = 0;
    this.fileSize = 0;
    this.lastSavedMs = -1;
    this.pendingSeekMs = -1;
    this.resumeSeekPending = false;
    this.autoPlayScheduled = false;
    this.restartPending = false;
    const target = this.currentTarget;
    this.currentTarget = undefined;
    try {
      await this.engine.release();
    } catch (e) {
      console.warn(`重试: 释放播放器失败: ${e}`);
    }
    if (target !== undefined && this.source !== undefined) {
      try {
        await this.source.releasePlayback(target);
      } catch (e) {
        console.warn(`重试: 释放播放流失败: ${e}`);
      }
    }
    try {
      MediaSourceFactory.drop(this.params.sourceId);
    } catch (e) {
      console.warn(`重试: 释放媒体缓存失败: ${e}`);
    }
    try {
      await SmbClientFactory.drop(this.params.sourceId);
    } catch (e) {
      console.warn(`重试: 断开 SMB 会话失败: ${e}`);
    }
    this.source = undefined;
    await this.startPlayback();
  }

  // Adds the probe's finding to an open-failure message (container/codec/audio
  // risk). Best effort: a failed probe leaves the original message intact.
  private refineError(): void {
    if (this.source === undefined || this.disposed || this.refiningError) {
      return;
    }
    this.refiningError = true;
    const item: MediaItem = {
      sourceId: this.params.sourceId,
      path: this.params.path,
      name: this.basename(this.params.path),
      size: this.fileSize,
      isDir: false,
      playable: true
    };
    AppContext.compat.check(this.source, item).then((decision) => {
      this.refiningError = false;
      if (!this.disposed) {
        this.error = `${this.error}｜${AppContext.compat.describe(decision)}`;
      }
    }).catch((err: Error) => {
      this.refiningError = false;
      console.warn(`兼容性细化失败: ${err.message}`);
    });
  }

  private startPreview(): void {
    if (this.previewStarted || this.source === undefined || this.durationMs <= 0) {
      return;
    }
    this.previewStarted = true;
    const epoch = ++this.previewEpoch;
    const uris: string[] = [];
    let started = false;
    const item: MediaItem = {
      sourceId: this.params.sourceId,
      path: this.params.path,
      name: this.basename(this.params.path),
      size: this.fileSize,
      isDir: false,
      playable: true
    };
    AppContext.preview.start(this.source, item, this.durationMs,
      (index: number, uri: string) => {
        if (this.disposed || epoch !== this.previewEpoch) {
          return;
        }
        uris[index] = uri;
        if (started) {
          this.previewUris = uris.slice();
        }
      }).then((session: PreviewSession) => {
        if (this.disposed || epoch !== this.previewEpoch) {
          session.cancel();
          return;
        }
        started = true;
        for (let i = 0; i < session.count; i++) {
          if (uris[i] === undefined) {
            uris[i] = '';
          }
        }
        this.previewSession = session;
        this.previewCount = session.count;
        this.previewIntervalMs = session.intervalMs;
        this.previewUris = uris.slice();
      }).catch((err: Error) => {
        this.previewStarted = false;
        console.warn(`启动预览失败: ${err.message}`);
      });
  }

  private cancelPreview(): void {
    this.previewStarted = false;
    this.previewEpoch++;
    if (this.previewSession !== undefined) {
      this.previewSession.cancel();
      this.previewSession = undefined;
    }
    this.previewUris = [];
    this.previewCount = 0;
    this.previewIntervalMs = 0;
  }

  // Releases the engine and the source stream, then rebuilds for another file.
  // Mirrors retryPlaybackAsync's teardown; the final progress save is skipped
  // because this session already ended (state 'completed').
  private async teardownPlayback(): Promise<void> {
    this.cancelPreview();
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
    AppContext.thumb.setPlayerPlaying(false);
    AppContext.preview.setPlayerPlaying(false);
    this.playing = false;
    this.isDragging = false;
    this.positionMs = 0;
    this.durationMs = 0;
    this.fileSize = 0;
    this.lastSavedMs = -1;
    this.pendingSeekMs = -1;
    this.resumeSeekPending = false;
    this.autoPlayScheduled = false;
    this.restartPending = false;
    this.playbackStarted = false;
    this.error = '';
    const target = this.currentTarget;
    this.currentTarget = undefined;
    try {
      await this.engine.release();
    } catch (e) {
      console.warn(`切换: 释放播放器失败: ${(e as Error).message}`);
    }
    if (target !== undefined && this.source !== undefined) {
      try {
        await this.source.releasePlayback(target);
      } catch (e) {
        console.warn(`切换: 释放播放流失败: ${(e as Error).message}`);
      }
    }
    this.source = undefined;
  }

  private async switchToUnlocked(item: QueueItem): Promise<void> {
    await this.teardownPlayback();
    this.params = { sourceId: item.sourceId, path: item.path };
    this.title = item.path;
    await this.startPlayback();
  }

  private async switchTo(item: QueueItem): Promise<void> {
    if (this.advancing || this.disposed) {
      return;
    }
    this.advancing = true;
    try {
      await this.switchToUnlocked(item);
    } finally {
      this.advancing = false;
    }
  }

  // Advancing the queue index and rebuilding the pipeline are one guarded
  // operation: a second 'completed' or a queue tap cannot consume the next
  // item while the previous teardown is still awaiting.
  private async advanceNext(): Promise<boolean> {
    if (this.advancing || this.disposed) {
      return false;
    }
    this.advancing = true;
    try {
      const next = AppContext.queue.next();
      if (next === undefined) {
        return false;
      }
      await this.switchToUnlocked(next);
      return true;
    } finally {
      this.advancing = false;
    }
  }

  private async playNext(): Promise<void> {
    if (this.advancing) {
      return;
    }
    if (!AppContext.queue.hasNext()) {
      this.getUIContext().getPromptAction().showToast({ message: '已经是最后一项' });
      return;
    }
    const started = await this.advanceNext();
    if (!started) {
      this.getUIContext().getPromptAction().showToast({ message: '已经是最后一项' });
    }
  }

  aboutToDisappear(): void {
    // Playback is over for this page; let queued thumbnail jobs run unimpeded.
    this.cancelPreview();
    AppContext.thumb.setPlayerPlaying(false);
    AppContext.preview.setPlayerPlaying(false);
    // Stop holding the screen on; runs while `disposed` is still false so the
    // guard below lets the call through.
    this.setKeepScreenOn(false);
    // Save while the engine is still alive, before the release below. After
    // `disposed` is set no further progress is written. Forced so the final
    // position always reaches disk regardless of the throttle window.
    this.saveProgress(true);
    this.disposed = true;
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
    this.clearControlsTimer();
    this.clearLongPressTimer();
    this.clearTapTimer();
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

  // Auto-hide the controls after 3s of playback. Only runs while playing and
  // unlocked: paused or locked sessions keep the overlay up. Idempotent: calling
  // it again restarts the countdown.
  private scheduleControlsHide(): void {
    this.clearControlsTimer();
    if (!this.showControls || !this.playing || this.locked) {
      return;
    }
    this.controlsTimer = setTimeout(() => {
      this.controlsTimer = -1;
      if (this.showControls && this.playing && !this.locked) {
        this.showControls = false;
      }
    }, 3000);
  }

  private clearControlsTimer(): void {
    if (this.controlsTimer >= 0) {
      clearTimeout(this.controlsTimer);
      this.controlsTimer = -1;
    }
  }

  // Any interaction with a control keeps the overlay on screen a little longer.
  private touchControls(): void {
    this.scheduleControlsHide();
  }

  // Reads the touch point carried by the event: changedTouches first (Move/Up
  // only carry the point that changed), falling back to touches.
  private touchPoint(event: TouchEvent): TouchObject | undefined {
    const changed = event.changedTouches;
    if (changed.length > 0) {
      return changed[0];
    }
    const touches = event.touches;
    if (touches.length > 0) {
      return touches[0];
    }
    return undefined;
  }

  private clearLongPressTimer(): void {
    if (this.longPressTimer >= 0) {
      clearTimeout(this.longPressTimer);
      this.longPressTimer = -1;
    }
  }

  private clearTapTimer(): void {
    if (this.tapTimer >= 0) {
      clearTimeout(this.tapTimer);
      this.tapTimer = -1;
    }
  }

  private resetTouchState(): void {
    this.touchMoved = false;
    this.touchMode = '';
    this.isDragging = false;
    this.volumeAccum = 0;
  }

  // Entry point for the XComponent touch stream. Locked sessions ignore every
  // surface gesture; the unlock button lives in the controls overlay.
  private handleSurfaceTouch(event: TouchEvent): void {
    if (this.locked) {
      return;
    }
    const point = this.touchPoint(event);
    if (point === undefined) {
      return;
    }
    if (event.type === TouchType.Down) {
      this.onTouchDown(point);
    } else if (event.type === TouchType.Move) {
      this.onTouchMove(point);
    } else if (event.type === TouchType.Up) {
      this.onTouchUp(point);
    } else if (event.type === TouchType.Cancel) {
      this.onTouchCancel();
    }
  }

  private onTouchDown(point: TouchObject): void {
    this.touchStartX = point.x;
    this.touchStartY = point.y;
    this.touchPrevX = point.x;
    this.touchPrevY = point.y;
    this.touchStartMs = Date.now();
    this.touchMoved = false;
    this.touchMode = '';
    this.longPressTriggered = false;
    this.volumeAccum = 0;
    this.isDragging = false;
    // A new touch supersedes any pending single-tap toggle; lastTapMs is kept
    // so the second tap of a double tap can still be recognized on release.
    this.clearTapTimer();
    const basePos = this.engine.position();
    this.seekBaseMs = basePos > 0 ? basePos : this.positionMs;
    this.clearLongPressTimer();
    // ~500ms without significant movement toggles temporary 2x playback.
    this.longPressTimer = setTimeout(() => {
      this.longPressTimer = -1;
      if (this.touchMoved || this.locked || this.disposed) {
        return;
      }
      this.longPressTriggered = true;
      this.engine.setSpeed(2).catch((err: Error) => {
        console.warn(`设置倍速失败: ${err.message}`);
      });
    }, 500);
  }

  private onTouchMove(point: TouchObject): void {
    const dx = point.x - this.touchStartX;
    const dy = point.y - this.touchStartY;
    if (!this.touchMoved && (Math.abs(dx) > 10 || Math.abs(dy) > 10)) {
      this.touchMoved = true;
      this.clearLongPressTimer();
    }
    if (!this.touchMoved) {
      // Ignore jitter under the movement threshold; keep the baseline fresh so
      // the first increment after recognition is not a jump.
      this.touchPrevX = point.x;
      this.touchPrevY = point.y;
      return;
    }
    const dxStep = point.x - this.touchPrevX;
    const dyStep = point.y - this.touchPrevY;
    if (this.touchMode === '') {
      this.touchMode = Math.abs(dx) > Math.abs(dy) ? 'seek' : 'vertical';
      if (this.touchMode === 'seek') {
        // Freeze the periodic poll so it cannot overwrite the preview.
        this.isDragging = true;
      }
    }
    if (this.touchMode === 'seek') {
      this.positionMs = Math.max(0, Math.min(this.durationMs, this.seekBaseMs + dx * 200));
    } else if (point.x < this.windowWidth / 2) {
      if (Math.abs(dyStep) >= 1) {
        this.adjustBrightness(-dyStep / 500).catch((err: Error) => {
          console.warn(`调节亮度失败: ${err.message}`);
        });
      }
    } else {
      // Accumulate vertical travel so slow drags still step the volume; one
      // 10% step per 8vp, leftover carries forward.
      this.volumeAccum += dyStep;
      while (Math.abs(this.volumeAccum) >= 8) {
        if (this.volumeAccum > 0) {
          this.volume.decrease();
          this.volumeAccum -= 8;
        } else {
          this.volume.increase();
          this.volumeAccum += 8;
        }
      }
    }
    this.touchPrevX = point.x;
    this.touchPrevY = point.y;
  }

  private onTouchUp(point: TouchObject): void {
    this.clearLongPressTimer();
    if (this.longPressTriggered) {
      this.engine.setSpeed(this.speed).catch((err: Error) => {
        console.warn(`恢复倍速失败: ${err.message}`);
      });
      this.resetTouchState();
      this.longPressTriggered = false;
      return;
    }
    if (this.touchMoved) {
      const mode = this.touchMode;
      this.resetTouchState();
      if (mode === 'seek') {
        this.engine.seek(this.positionMs).catch((err: Error) => {
          console.warn(`seek 失败: ${err.message}`);
        });
      }
      return;
    }
    // No movement: tap. Two taps within 400ms and ~100vp are a double tap.
    const now = Date.now();
    if (now - this.lastTapMs <= 400 &&
      Math.abs(point.x - this.lastTapX) <= 100 &&
      Math.abs(point.y - this.lastTapY) <= 100) {
      this.clearTapTimer();
      this.lastTapMs = 0;
      if (point.x < this.windowWidth / 2) {
        this.jump(-10000);
      } else {
        this.jump(10000);
      }
      return;
    }
    this.lastTapMs = now;
    this.lastTapX = point.x;
    this.lastTapY = point.y;
    // Delay the toggle by the double-tap window; a second tap clears this timer
    // (and zeroes lastTapMs), so the controls stay untouched on a double tap.
    const scheduled = now;
    this.clearTapTimer();
    this.tapTimer = setTimeout(() => {
      this.tapTimer = -1;
      if (this.lastTapMs !== scheduled || this.locked || this.disposed) {
        return;
      }
      this.showControls = !this.showControls;
      if (this.showControls) {
        this.scheduleControlsHide();
      } else {
        this.clearControlsTimer();
      }
    }, 400);
  }

  private onTouchCancel(): void {
    this.clearLongPressTimer();
    if (this.longPressTriggered) {
      this.engine.setSpeed(this.speed).catch((err: Error) => {
        console.warn(`恢复倍速失败: ${err.message}`);
      });
    }
    this.resetTouchState();
    this.longPressTriggered = false;
  }

  private jump(deltaMs: number): void {
    const next = Math.max(0, Math.min(this.durationMs, this.engine.position() + deltaMs));
    this.engine.seek(next).catch((err: Error) => {
      console.warn(`跳转失败: ${err.message}`);
    });
    this.positionMs = next;
  }

  // Same NUL-separated key CoverService and ThumbnailService use.
  private coverKey(): string {
    return `${this.params.sourceId}${String.fromCharCode(0)}${this.params.path}`;
  }

  // Errors from the frame extractor can carry the SMB proxy http URL; strip any
  // URL scheme token so a toast never leaks a host, credential or full path.
  private sanitizeFrameError(message: string): string {
    if (message === '') {
      return '未知错误';
    }
    return message.replace(/[a-zA-Z][a-zA-Z0-9+.-]*:\/\/\S+/g, '<url>');
  }

  private commitCover(): void {
    this.getUIContext().getPromptAction().showToast({ message: '已设为封面' });
    AppStorage.setOrCreate('coverRefreshToken', Date.now());
  }

  // Stores the frame currently on screen as this file's cover. The position is
  // clamped below EOF; if extraction fails, retries once at the configured
  // default second before surfacing an error.
  private async setCoverFromCurrent(): Promise<void> {
    if (this.source === undefined) {
      return;
    }
    const duration = this.engine.duration();
    const pos = Math.min(this.engine.position(), Math.max(0, duration - 1000));
    try {
      await AppContext.cover.setCover(this.coverKey(), this.source, this.params.path, pos);
      this.commitCover();
      return;
    } catch (e) {
      console.warn(`取帧失败（当前画面 ${pos}ms）: ${(e as Error).message}`);
    }
    const fallback = Math.min(AppContext.settings.getCoverFrameSeconds() * 1000,
      Math.max(0, duration - 1000));
    try {
      await AppContext.cover.setCover(this.coverKey(), this.source, this.params.path, fallback);
      this.commitCover();
    } catch (e) {
      console.warn(`取帧失败（默认 ${fallback}ms）: ${(e as Error).message}`);
      this.getUIContext().getPromptAction().showToast({
        message: `取帧失败：${this.sanitizeFrameError((e as Error).message)}`
      });
    }
  }

  private async jumpToCover(): Promise<void> {
    const meta = AppContext.cover.get(this.coverKey());
    if (meta === undefined) {
      this.getUIContext().getPromptAction().showToast({ message: '还没有自定义封面' });
      return;
    }
    await this.engine.seek(meta.coverTimeMs);
    this.positionMs = meta.coverTimeMs;
  }

  // Restarts playback and drops the stored resume point so leaving right after
  // (which force-saves the current position) does not resurrect the old one.
  private restartFromBeginning(): void {
    this.pendingSeekMs = -1;
    this.positionMs = 0;
    this.lastSavedMs = 0;
    this.restartPending = true;
    if (this.progressKey !== '') {
      AppContext.progressStore.put(this.progressKey, {
        positionMs: 0,
        durationMs: this.engine.duration(),
        updatedAt: Date.now()
      });
      AppContext.progressStore.save();
    }
    this.engine.seek(0).catch((err: Error) => {
      console.warn(`从头播放失败: ${err.message}`);
    });
    // Never block progress saving forever if the seek never lands; the periodic
    // poll normally clears the flag as soon as the player reports the head.
    setTimeout(() => {
      this.restartPending = false;
    }, 2000);
  }

  // Runs once the player reports 'prepared': seeks to the stored position (if
  // any) and only then starts playback. On the SMB path the seek is still in
  // flight for a while, and issuing play() meanwhile makes AVPlayer reject with
  // 5400102 (operation not allowed), so the two must be sequenced, never
  // parallel. Until the seek resolves, saveProgress() must not persist: AVPlayer
  // still reports the old position, which would overwrite the resume point.
  private async startAfterPrepared(pending: number): Promise<void> {
    if (pending > 0) {
      this.resumeSeekPending = true;
      try {
        await this.engine.seek(pending);
        if (!this.disposed) {
          this.positionMs = this.engine.position();
          this.lastSavedMs = this.positionMs;
          this.getUIContext().getPromptAction().showToast({
            message: `从 ${TimeFormat.duration(pending)} 继续播放`
          });
        }
      } catch (err) {
        console.warn(`续播跳转失败: ${(err as Error).message}`);
      } finally {
        this.resumeSeekPending = false;
      }
    }
    if (!this.disposed) {
      this.engine.play();
    }
  }

  // Persists at most once per second of movement; skips when the duration is
  // unknown, during a slider drag, while a resume seek is in flight, and after
  // the page has been disposed. lastSavedMs === -1 forces the next call. The
  // in-memory record is always updated; the file
  // is rewritten at most every PROGRESS_SAVE_INTERVAL_MS unless forced.
  private saveProgress(force: boolean = false): void {
    if (this.progressKey === '' || this.disposed || this.isDragging ||
      this.resumeSeekPending || this.restartPending) {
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
    // History mirrors the resume point, but only for sessions that actually
    // played: a prepared-but-never-played file must not appear in the list, and
    // duration 0 / head position are excluded above. The guards at the top of
    // this method already cover disposed / dragging / resume-seek / restart.
    if (this.playbackStarted && pos > 0 && duration > 0) {
      AppContext.historyStore.touch({
        sourceId: this.params.sourceId,
        path: this.params.path,
        name: this.basename(this.params.path),
        size: this.fileSize,
        positionMs: pos,
        durationMs: duration,
        updatedAt: Date.now()
      });
    }
    const now = Date.now();
    if (force || now - this.lastDiskSaveAt >= Limits.PROGRESS_SAVE_INTERVAL_MS) {
      AppContext.progressStore.save();
      AppContext.historyStore.save();
      this.lastDiskSaveAt = now;
    }
  }

  private basename(path: string): string {
    const slash = path.lastIndexOf('/');
    return slash >= 0 ? path.substring(slash + 1) : path;
  }

  // Cycles the video scale through the three modes this SDK exposes. The cycle
  // starts at letterbox (SCALED_ASPECT, preserving the aspect ratio), the
  // default applied by PlayerEngine on 'prepared'. FIT_CROP then preserves the
  // aspect ratio while filling the window (cropping the overflow); FIT stretches
  // to fill, distorting non-matching aspect ratios.
  private cycleScale(): void {
    this.scaleIndex = (this.scaleIndex + 1) % 3;
    const modes: media.VideoScaleType[] = [
      media.VideoScaleType.VIDEO_SCALE_TYPE_SCALED_ASPECT,
      media.VideoScaleType.VIDEO_SCALE_TYPE_FIT_CROP,
      media.VideoScaleType.VIDEO_SCALE_TYPE_FIT
    ];
    this.engine.setScale(modes[this.scaleIndex]);
  }

  // Lazily resolves and caches the page window for brightness and keep-screen-on.
  private async getMainWindow(): Promise<window.Window | undefined> {
    if (this.mainWindow !== undefined) {
      return this.mainWindow;
    }
    const ctx = AppContext.ctx;
    if (ctx === undefined) {
      return undefined;
    }
    try {
      this.mainWindow = await window.getLastWindow(ctx);
    } catch (err) {
      console.warn(`获取窗口失败: ${(err as Error).message}`);
      return undefined;
    }
    return this.mainWindow;
  }

  // Adjusts window brightness by an incremental delta. The brightness reported
  // by a window that follows the system is -1, so seed from a sane default then
  // track the level locally.
  private async adjustBrightness(delta: number): Promise<void> {
    const win = await this.getMainWindow();
    if (win === undefined) {
      return;
    }
    if (!this.brightnessLoaded) {
      // Only the first frame that arrives seeds from the window; concurrent
      // frames wait so they do not re-seed with a mid-drag value.
      if (this.brightnessSeeding) {
        return;
      }
      this.brightnessSeeding = true;
      const reported = win.getWindowProperties().brightness;
      this.brightnessLevel = reported >= 0 ? reported : 0.5;
      this.brightnessLoaded = true;
      this.brightnessSeeding = false;
    }
    this.brightnessLevel = Math.max(0.05, Math.min(1, this.brightnessLevel + delta));
    await win.setWindowBrightness(this.brightnessLevel);
  }

  private setKeepScreenOn(on: boolean): void {
    if (this.disposed) {
      return;
    }
    this.getMainWindow().then((win) => {
      if (win === undefined) {
        return;
      }
      // Enabling can resolve after the page disappeared; never re-arm then.
      if (on && this.disposed) {
        return;
      }
      win.setWindowKeepScreenOn(on).catch((err: Error) => {
        console.warn(`设置常亮失败: ${err.message}`);
      });
    }).catch((err: Error) => {
      console.warn(`设置常亮失败: ${err.message}`);
    });
  }

  build() {
    NavDestination() {
      Stack() {
        // Taps and drags are read from the XComponent's raw touch stream: the
        // surface consumes touches, and while a single tap (.onClick) reached
        // the app, the parallel GestureGroup never fired there. Single tap
        // toggles the controls unless locked; double tap seeks; horizontal drag
        // previews a seek; vertical drag adjusts brightness (left half) or
        // volume (right half); a long press plays at 2x until release.
        XComponent({ id: 'video', type: XComponentType.SURFACE, controller: this.xController })
          .width('100%').height('100%')
          .onLoad(() => {
            this.engine.attachSurface(this.xController.getXComponentSurfaceId());
          })
          .onTouch((event: TouchEvent) => this.handleSurfaceTouch(event))
        if (this.error !== '') {
          Column({ space: 12 }) {
            Text(this.error).fontColor(Color.White)
            Row({ space: 12 }) {
              Button('重试').onClick(() => this.retryPlayback())
              Button('返回').onClick(() => this.pathStack.pop())
            }
          }
        } else if (this.showControls || this.locked) {
          PlayerControls({
            title: this.title,
            positionMs: this.positionMs,
            durationMs: this.durationMs,
            playing: this.playing,
            locked: this.locked,
            currentSpeed: this.speed,
            previewUris: this.previewUris,
            previewIntervalMs: this.previewIntervalMs,
            previewCount: this.previewCount,
            onBack: () => this.pathStack.pop(),
            onTogglePlay: () => {
              this.touchControls();
              // `playing` is derived from AVPlayer stateChange events; just
              // issue the command and let the engine state drive the icon.
              if (this.playing) {
                this.engine.pause();
                this.saveProgress(true);
              } else {
                this.engine.play();
              }
            },
            onSeek: (ms: number) => {
              this.touchControls();
              this.engine.seek(ms).catch((err: Error) => {
                console.warn(`seek 失败: ${err.message}`);
              });
              this.positionMs = ms;
            },
            onSeekStateChange: (dragging: boolean) => {
              this.touchControls();
              this.isDragging = dragging;
            },
            onJump: (deltaMs: number) => {
              this.touchControls();
              this.jump(deltaMs);
            },
            onSpeed: (speed: number) => {
              this.touchControls();
              this.speed = speed;
              this.engine.setSpeed(speed).catch((err: Error) => {
                console.warn(`设置倍速失败: ${err.message}`);
              });
            },
            onScale: () => {
              this.touchControls();
              this.cycleScale();
            },
            onLock: () => {
              this.locked = !this.locked;
              if (this.locked) {
                this.clearControlsTimer();
              } else {
                // Coming out of lock, keep the full controls visible briefly.
                this.showControls = true;
                this.scheduleControlsHide();
              }
            },
            onMore: () => {
              this.touchControls();
              this.showMore = !this.showMore;
            },
            onBackgroundTap: () => {
              // Tapping empty space hides the overlay unless locked. When hidden
              // the gesture layer beneath receives the touches.
              if (!this.locked) {
                this.showControls = false;
                this.clearControlsTimer();
              }
            }
          })
        }
        if (this.showMore) {
          Column({ space: 12 }) {
            Button('用当前画面作封面').width('100%').onClick(() => {
              this.showMore = false;
              this.setCoverFromCurrent().catch((err: Error) => {
                console.warn(`设置封面失败: ${err.message}`);
              });
            })
            Button('回到封面帧').width('100%').onClick(() => {
              this.showMore = false;
              this.jumpToCover().catch((err: Error) => {
                console.warn(`跳转封面帧失败: ${err.message}`);
              });
            })
            Button('从头播放').width('100%').onClick(() => {
              this.showMore = false;
              this.restartFromBeginning();
            })
            if (AppContext.queue.hasNext()) {
              Button('下一集').width('100%').onClick(() => {
                this.showMore = false;
                this.playNext().catch((err: Error) => {
                  console.warn(`下一集失败: ${err.message}`);
                });
              })
            }
            if (AppContext.queue.list().length > 0) {
              Button('播放队列').width('100%').onClick(() => {
                this.showMore = false;
                this.queueItems = AppContext.queue.list();
                this.queueVisible = true;
              })
            }
            Button('关闭').width('100%').onClick(() => this.showMore = false)
          }
          .width(180)
          .padding(16)
          .backgroundColor('#CC000000')
          .borderRadius(12)
          .position({ x: '55%', y: '18%' })
        }
        if (this.queueVisible) {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              Text('播放队列').fontSize(16).fontColor(Color.White).layoutWeight(1)
              Button('关闭').onClick(() => this.queueVisible = false)
            }.width('100%')
            List({ space: 6 }) {
              ForEach(this.queueItems, (item: QueueItem, index: number) => {
                ListItem() {
                  Row({ space: 8 }) {
                    Text(item.name).fontSize(13).fontColor(Color.White).maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                    if (index === AppContext.queue.currentIndex()) {
                      Text('播放中').fontSize(10).fontColor('#2a7')
                    }
                    Button('移除')
                      .fontSize(10)
                      .height(22)
                      .backgroundColor('#33FFFFFF')
                      .hitTestBehavior(HitTestMode.Block)
                      .onClick((event: ClickEvent) => {
                        const ev = event as ClickEventWithPropagation;
                        if (ev.stopPropagation !== undefined) {
                          ev.stopPropagation();
                        }
                        AppContext.queue.remove(index);
                        this.queueItems = AppContext.queue.list();
                      })
                  }
                  .width('100%')
                  .padding(8)
                  .backgroundColor(index === AppContext.queue.currentIndex() ? '#33444444' : '#22000000')
                }.onClick(() => {
                  if (index === AppContext.queue.currentIndex()) {
                    this.queueVisible = false;
                    return;
                  }
                  const target = AppContext.queue.jump(index);
                  if (target !== undefined) {
                    this.queueVisible = false;
                    this.switchTo(target).catch((err: Error) => {
                      console.warn(`切换队列项失败: ${err.message}`);
                    });
                  }
                })
              }, (item: QueueItem) => `${item.sourceId}|${item.path}`)
            }.height(260).width('100%')
          }
          .width('80%')
          .padding(16)
          .backgroundColor('#CC111111')
          .borderRadius(12)
          .position({ x: '10%', y: '20%' })
        }
      }.width('100%').height('100%').backgroundColor(Color.Black)
    }
    .hideTitleBar(true)
    .backgroundColor(Color.Black)
  }
}
