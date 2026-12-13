import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';
import { window } from '@kit.ArkUI';
import { AppContext } from '../common/AppContext';
import { PlayerParams, Routes } from '../common/NavigationRoutes';
import { PlayerEngine, PlayerCallbacks } from '../service/play/PlayerEngine';
import { PlayerWindowService } from '../service/play/PlayerWindowService';
import { VolumeController } from '../service/play/VolumeController';
import { MediaSource, PlaybackTarget } from '../service/media/MediaSource';
import { CompatService } from '../service/compat/CompatService';
import { FileType } from '../utils/FileType';
import { MediaSourceFactory } from '../service/media/MediaSourceFactory';
import { SmbClientFactory } from '../service/smb/SmbClientFactory';
import { SmbCredential } from '../service/smb/SmbClient';
import { PlayerControls } from '../components/PlayerControls';
import { PlayerOsd } from '../components/PlayerOsd';
import { AppTheme } from '../service/theme/AppTheme';
import { SpeedDialog } from '../components/SpeedDialog';
import { MediaInfoSheet } from '../components/MediaInfoSheet';
import { ChapterSheet } from '../components/ChapterSheet';
import { TimecodeDialog } from '../components/TimecodeDialog';
import { CaptureService, CaptureToken } from '../service/media/CaptureService';
import { Chapter } from '../model/Types';
import { ProgressStore, shouldResume } from '../service/play/ProgressStore';
import { QueueItem } from '../service/play/PlaybackQueue';
import { PreviewSession } from '../service/thumb/PreviewStripService';
import { MediaItem } from '../model/Types';
import { Limits } from '../common/Constants';
import { TimeFormat } from '../utils/TimeFormat';
import { PlayerOrientation } from '../service/library/AppSettings';
import { shouldReconnect, reconnectDelayMs } from '../service/play/ReconnectPolicy';
import { clampVolume, volumePercent } from '../utils/VolumeMapping';
import { tapZoneFor } from '../utils/TapZone';
import { pasteboard } from '@kit.BasicServicesKit';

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
  // Index into setScaleIndex()'s modes; 0 is SCALED_ASPECT (letterbox default).
  @State scaleIndex: number = 0;
  @State showMore: boolean = false;
  @State queueVisible: boolean = false;
  @State queueItems: QueueItem[] = [];
  @State title: string = '';
  @State previewUris: string[] = [];
  @State previewIntervalMs: number = 0;
  @State previewCount: number = 0;
  @State osdMode: string = 'none';
  @State osdText: string = '';
  @State osdPercent: number = -1;
  @State buffering: boolean = false;
  @State reconnecting: boolean = false;
  @State reconnectText: string = '';
  private reconnectAttempt: number = 0;
  private reconnectTimer: number = -1;
  @State orientationMode: PlayerOrientation = 'auto';
  @State videoWidth: number = 0;
  @State videoHeight: number = 0;
  @State remainingMode: boolean = false;
  @State showSpeedDialog: boolean = false;
  @State hasPrev: boolean = false;
  @State hasNext: boolean = false;
  @State infoVisible: boolean = false;
  @State infoContainer: string = '';
  @State infoVideoCodec: string = '';
  @State infoAudioCodec: string = '';
  @State chapterVisible: boolean = false;
  @State chapterLoading: boolean = false;
  @State chapters: Chapter[] = [];
  @State timecodeVisible: boolean = false;
  @State frameStepMode: boolean = false;
  @State capturing: boolean = false;
  @State captureText: string = '';
  @State captureProgress: number = 0;
  @State captureTotal: number = 1;
  @State systemVolume: number = 0;
  @State systemVolumeMin: number = 0;
  @State systemVolumeMax: number = 15;
  @State systemVolumeReady: boolean = false;
  private captureToken: CaptureToken = new CaptureToken();
  private audioVolumeManager: audio.AudioVolumeManager | undefined = undefined;
  private applySystemVolume(level: number): void {
    audio.getAudioManager().setVolume(audio.AudioVolumeType.MEDIA, level)
      .catch((e: Error) => {
        console.warn(`设置系统音量失败: ${e.message}`);
        // Fallback for devices that reject the system-volume call: use the
        // player's relative volume mapped from the device level.
        this.engine.setVolume(volumePercent(level, this.systemVolumeMin,
          this.systemVolumeMax) / 100);
      });
  }

  private volumeListener = (event: audio.StreamVolumeEvent): void => {
    this.systemVolume = clampVolume(event.volume, this.systemVolumeMin, this.systemVolumeMax);
    console.info(`系统音量变化: ${event.volume}`);
    if (this.osdMode === 'volume') {
      this.osdPercent = volumePercent(this.systemVolume, this.systemVolumeMin, this.systemVolumeMax);
    }
  };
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
  private controlsMenuOpen: boolean = false;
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
  private previewDurationMs: number = 0;
  private lastObservedDurationMs: number = 0;
  private durationStableTicks: number = 0;
  private previewRequestTimer: number = -1;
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
  private windowService: PlayerWindowService = new PlayerWindowService();
  private osdTimer: number = -1;

  private initSystemVolume(): void {
    try {
      const manager = audio.getAudioManager().getVolumeManager();
      const usage = audio.StreamUsage.STREAM_USAGE_MUSIC;
      const min = manager.getMinVolumeByStream(usage);
      const max = manager.getMaxVolumeByStream(usage);
      const current = manager.getVolumeByStream(usage);
      if (max <= min) {
        this.systemVolumeReady = false;
        return;
      }
      this.audioVolumeManager = manager;
      this.systemVolumeMin = min;
      this.systemVolumeMax = max;
      this.systemVolume = clampVolume(current, min, max);
      this.systemVolumeReady = true;
      console.info(`系统音量初始化: min=${min} max=${max} current=${current}`);
      manager.on('streamVolumeChange', usage, this.volumeListener);
    } catch (e) {
      console.warn(`初始化系统音量失败: ${(e as Error).message}`);
      this.systemVolumeReady = false;
    }
  }

  async aboutToAppear(): Promise<void> {
    this.title = this.params.path;
    this.orientationMode = AppContext.settings.getPlayerOrientation();
    this.initSystemVolume();
    this.syncQueueFlags();
    const ctx = AppContext.ctx;
    if (ctx !== undefined) {
      this.windowService.attach(ctx).then(() => {
        this.windowService.applyOrientation(this.orientationMode);
      }).catch((err: Error) => {
        console.warn(`初始化全屏失败: ${err.message}`);
      });
    }
    await this.startPlayback();
  }

  private syncQueueFlags(): void {
    this.hasPrev = AppContext.queue.hasPrevious();
    this.hasNext = AppContext.queue.hasNext();
  }

  // (Re)builds the whole playback pipeline: resolve source, open the stream and
  // prepare the engine. Called once on appear and again by 「重试」, which resets
  // the previous engine/stream/session first.
  private async startPlayback(): Promise<void> {
    this.error = '';
    this.playbackStarted = false;
    this.refiningError = false;
    this.lastObservedDurationMs = 0;
    this.durationStableTicks = 0;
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
      const ext = FileType.ext(this.params.path);
      if (mediaSource.sourceKind() === 'smb' && (ext === 'rm' || ext === 'rmvb')) {
        this.getUIContext().getPromptAction().showToast({
          message: 'SMB 上的 RM/RMVB 可能无法正常播放，建议先复制到本地'
        });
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
      const preflightItem: MediaItem = {
        sourceId: this.params.sourceId,
        path: this.params.path,
        name: this.basename(this.params.path),
        size: this.fileSize,
        isDir: false,
        playable: true
      };
      if (CompatService.shouldProbe(preflightItem.name)) {
        AppContext.compat.check(mediaSource, preflightItem).then((decision) => {
          if (!this.disposed && decision.verdict === 'warning') {
            this.getUIContext().getPromptAction().showToast({ message: decision.reason });
          }
        }).catch((err: Error) => {
          console.warn(`兼容性检查失败: ${err.message}`);
        });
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
            this.buffering = true;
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
            this.buffering = false;
            this.reconnectAttempt = 0;
            this.reconnecting = false;
            this.reconnectText = '';
            this.error = '';
            AppContext.thumb.setPlayerPlaying(true);
            AppContext.preview.setPlayerPlaying(true);
            AppContext.scan.setPlaybackActive(true);
            this.scheduleControlsHide();
          } else if (state === 'error') {
            // AVPlayer entered its fatal error state: playback cannot continue,
            // so surface the overlay even if the error callback has not filled
            // in text yet.
            this.playing = false;
            this.buffering = false;
            AppContext.thumb.setPlayerPlaying(false);
            AppContext.preview.setPlayerPlaying(false);
            AppContext.scan.setPlaybackActive(false);
            this.clearControlsTimer();
            if (this.error === '' && !this.reconnecting) {
              this.error = this.playbackStarted ? '播放中断：网络或文件不可用' : '无法播放';
            }
          } else if (state === 'paused' || state === 'completed' || state === 'released') {
            this.playing = false;
            this.buffering = false;
            AppContext.thumb.setPlayerPlaying(false);
            AppContext.preview.setPlayerPlaying(false);
            AppContext.scan.setPlaybackActive(false);
            this.clearControlsTimer();
            if (state === 'completed' && !this.disposed && AppContext.queue.hasNext() &&
              AppContext.settings.getAutoPlayNext()) {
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
          // Any other error interrupts playback. A mid-playback drop is usually
          // the network, so retry a bounded number of times before surfacing
          // the error overlay.
          this.playing = false;
          this.buffering = false;
          AppContext.thumb.setPlayerPlaying(false);
          AppContext.preview.setPlayerPlaying(false);
          AppContext.scan.setPlaybackActive(false);
          if (shouldReconnect(this.reconnectAttempt, this.playbackStarted, code)) {
            this.reconnectAttempt += 1;
            this.scheduleReconnect();
            return;
          }
          this.reconnecting = false;
          this.reconnectText = '';
          this.error = this.playbackStarted ? '播放中断：网络或文件不可用' : message;
          if (!this.playbackStarted) {
            this.refineError();
          }
        },
        onBuffering: (value: boolean) => {
          this.buffering = value;
        },
        onVideoSize: (width: number, height: number) => {
          this.videoWidth = width;
          this.videoHeight = height;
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
        const observed = this.engine.duration();
        if (observed > 0) {
          this.durationMs = observed;
          if (Math.abs(observed - this.lastObservedDurationMs) <= 500) {
            this.durationStableTicks += 1;
          } else {
            this.lastObservedDurationMs = observed;
            this.durationStableTicks = 0;
          }
          // Wait for the duration to settle: a transient/partial value would
          // build a strip that only covers the beginning of the video.
          if (!this.previewStarted && this.durationStableTicks >= 2 && this.source !== undefined) {
            this.startPreview();
          } else if (this.previewStarted && this.previewDurationMs > 0 &&
            Math.abs(observed - this.previewDurationMs) > 2000 &&
            this.durationStableTicks >= 2) {
            this.cancelPreview();
            this.startPreview();
          }
        }
        this.saveProgress(false);
      }, 500);
      this.setKeepScreenOn(true);
    } catch (e) {
      if (!this.disposed) {
        if (shouldReconnect(this.reconnectAttempt, this.playbackStarted, 0)) {
          this.reconnectAttempt += 1;
          this.scheduleReconnect();
        } else {
          this.reconnecting = false;
          this.reconnectText = '';
          this.error = `无法打开视频：${(e as Error).message}`;
        }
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
    this.previewDurationMs = this.durationMs;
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

  private requestPreviewAt(positionMs: number): void {
    if (this.previewCount <= 0 || this.previewIntervalMs <= 0) {
      return;
    }
    const index = Math.min(this.previewCount - 1,
      Math.max(0, Math.floor(positionMs / this.previewIntervalMs)));
    if (this.previewRequestTimer >= 0) {
      clearTimeout(this.previewRequestTimer);
    }
    this.previewRequestTimer = setTimeout(() => {
      this.previewRequestTimer = -1;
      AppContext.preview.request(index);
    }, 120);
  }

  private cancelPreview(): void {
    this.previewStarted = false;
    this.previewDurationMs = 0;
    this.previewEpoch++;
    if (this.previewRequestTimer >= 0) {
      clearTimeout(this.previewRequestTimer);
      this.previewRequestTimer = -1;
    }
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
    this.chapters = [];
    this.chapterVisible = false;
    this.frameStepMode = false;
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
    this.syncQueueFlags();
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
    if (this.audioVolumeManager !== undefined) {
      try {
        this.audioVolumeManager.off('streamVolumeChange', this.volumeListener);
      } catch (e) {
        console.warn(`注销系统音量监听失败: ${(e as Error).message}`);
      }
      this.audioVolumeManager = undefined;
    }
    this.windowService.restore();
    this.clearOsdTimer();
    if (this.reconnectTimer >= 0) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = -1;
    }
    this.reconnecting = false;
    this.frameStepMode = false;
    this.captureToken.cancel();
    AppContext.scan.setPlaybackActive(false);
    AppContext.thumb.setPlayerPlaying(false);
    AppContext.preview.setPlayerPlaying(false);
    // Stop holding the screen on; runs while `disposed` is still false so the
    // guard below lets the call through.
    this.setKeepScreenOn(false);
    // Save while the engine is still alive, before the release below. After
    // `disposed` is set no further progress is written. Forced so the final
    // position always reaches disk regardless of the throttle window.
    this.saveProgress(true);
    AppStorage.setOrCreate('historyRefreshToken', Date.now());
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
    if (this.controlsMenuOpen) {
      return;
    }
    if (!this.showControls || !this.playing || this.locked) {
      return;
    }
    this.controlsTimer = setTimeout(() => {
      this.controlsTimer = -1;
      if (this.showControls && this.playing && !this.locked) {
        this.showControls = false;
      }
    }, AppContext.settings.getAutoHideControlsMs());
  }

  private clearControlsTimer(): void {
    if (this.controlsTimer >= 0) {
      clearTimeout(this.controlsTimer);
      this.controlsTimer = -1;
    }
  }

  private onControlsMenuOpen(open: boolean): void {
    this.controlsMenuOpen = open;
    if (open) {
      this.clearControlsTimer();
    } else if (!this.showSpeedDialog) {
      this.scheduleControlsHide();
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
      this.showOsd('speed', '2.0× 松开恢复', -1, 60000);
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
      const deltaSeconds = Math.round((this.positionMs - this.seekBaseMs) / 1000);
      const sign = deltaSeconds >= 0 ? '+' : '';
      this.showOsd('seek',
        `${TimeFormat.duration(this.positionMs)}  ${sign}${deltaSeconds}s`, -1, 900);
    } else if (point.x < this.windowWidth / 2) {
      if (Math.abs(dyStep) >= 1) {
        this.adjustBrightness(-dyStep / 500).catch((err: Error) => {
          console.warn(`调节亮度失败: ${err.message}`);
        });
        this.showOsd('brightness', '', this.brightnessLevel * 100, 900);
      }
    } else {
      // System media volume (0..device max) through AudioManager.setVolume, so
      // the gesture can go above the level the system volume happened to be at.
      // One device step per 8vp, leftover carries forward.
      this.volumeAccum += dyStep;
      if (this.systemVolumeReady) {
        const steps = Math.trunc(Math.abs(this.volumeAccum) / 8);
        if (steps > 0) {
          const before = this.systemVolume;
          const down = this.volumeAccum > 0;
          this.systemVolume = clampVolume(this.systemVolume + (down ? -steps : steps),
            this.systemVolumeMin, this.systemVolumeMax);
          this.volumeAccum += down ? -steps * 8 : steps * 8;
          if (before !== this.systemVolume) {
            this.applySystemVolume(this.systemVolume);
            console.info(`系统音量手势: ${before} -> ${this.systemVolume}`);
          }
        }
        this.showOsd('volume', '', volumePercent(this.systemVolume,
          this.systemVolumeMin, this.systemVolumeMax), 900);
      } else {
        // Fallback for devices without the system volume panel: this is the
        // player's relative volume and cannot exceed the system level.
        while (Math.abs(this.volumeAccum) >= 8) {
          if (this.volumeAccum > 0) {
            this.volume.decrease();
            this.volumeAccum -= 8;
          } else {
            this.volume.increase();
            this.volumeAccum += 8;
          }
        }
        this.showOsd('volume', '应用音量', this.volume.current() * 100, 900);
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
      this.showOsd('speed', `${this.speed}×`, -1, 600);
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
      const step = AppContext.settings.getDoubleTapSeekMs();
      const zone = tapZoneFor(point.x, this.windowWidth);
      if (zone === 'back') {
        this.jump(-step);
        this.showOsd('seek', `« ${Math.round(step / 1000)}s`, -1, 600);
      } else if (zone === 'forward') {
        this.jump(step);
        this.showOsd('seek', `${Math.round(step / 1000)}s »`, -1, 600);
      } else {
        const wasPlaying = this.playing;
        this.togglePlayback();
        this.showOsd('play', wasPlaying ? '已暂停' : '继续播放', -1, 600);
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

  private togglePlayback(): void {
    this.frameStepMode = false;
    if (this.playing) {
      this.engine.pause();
      this.saveProgress(true);
    } else {
      this.engine.play();
    }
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
      const remembered = AppContext.settings.getRememberSpeed()
        ? AppContext.playbackPrefs.get(this.params.sourceId, this.params.path)
        : undefined;
      this.speed = remembered === undefined ? AppContext.settings.getDefaultSpeed() : remembered;
      if (Math.abs(this.speed - 1) > 0.001) {
        this.engine.setSpeed(this.speed).catch((err: Error) => {
          console.warn(`恢复倍速失败: ${err.message}`);
        });
      }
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

  private setScaleIndex(index: number): void {
    const modes: media.VideoScaleType[] = [
      media.VideoScaleType.VIDEO_SCALE_TYPE_SCALED_ASPECT,
      media.VideoScaleType.VIDEO_SCALE_TYPE_FIT_CROP,
      media.VideoScaleType.VIDEO_SCALE_TYPE_FIT
    ];
    this.scaleIndex = Math.max(0, Math.min(modes.length - 1, index));
    this.engine.setScale(modes[this.scaleIndex]);
  }

  private scaleLabelText(): string {
    return ['自适应', '填充', '拉伸'][this.scaleIndex];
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

  private scheduleReconnect(): void {
    if (this.disposed) {
      return;
    }
    this.error = '';
    this.reconnecting = true;
    this.reconnectText = `连接异常，正在重连（${this.reconnectAttempt}/2）`;
    this.saveProgress(true);
    if (this.reconnectTimer >= 0) {
      clearTimeout(this.reconnectTimer);
    }
    const delay = reconnectDelayMs(this.reconnectAttempt);
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = -1;
      if (this.disposed) {
        this.reconnecting = false;
        return;
      }
      this.retryPlaybackAsync().catch((err: Error) => {
        console.warn(`自动重连失败: ${err.message}`);
        this.reconnecting = false;
        this.error = '重连失败，请检查网络后重试';
      });
    }, delay);
  }

  private clearOsdTimer(): void {
    if (this.osdTimer >= 0) {
      clearTimeout(this.osdTimer);
      this.osdTimer = -1;
    }
  }

  private showOsd(mode: string, text: string, percent: number, holdMs: number = 700): void {
    this.osdMode = mode;
    this.osdText = text;
    this.osdPercent = percent;
    this.clearOsdTimer();
    this.osdTimer = setTimeout(() => {
      this.osdTimer = -1;
      this.osdMode = 'none';
    }, holdMs);
  }

  private orientationLabelText(): string {
    if (this.orientationMode === 'landscape') {
      return '横屏';
    }
    return this.orientationMode === 'portrait' ? '竖屏' : '自动';
  }

  private setOrientationMode(mode: PlayerOrientation): void {
    this.orientationMode = mode;
    AppContext.settings.setPlayerOrientation(mode);
    AppContext.settings.save();
    this.windowService.applyOrientation(mode).catch((err: Error) => {
      console.warn(`切换方向失败: ${err.message}`);
    });
    this.showOsd('orientation', `方向：${this.orientationLabelText()}`, -1, 900);
  }

  private applySpeed(speed: number, remember: boolean): void {
    this.speed = speed;
    this.engine.setSpeed(speed).catch((err: Error) => {
      console.warn(`设置倍速失败: ${err.message}`);
    });
    if (remember) {
      AppContext.playbackPrefs.put(this.params.sourceId, this.params.path, speed);
      AppContext.playbackPrefs.save();
    }
  }

  private closeSpeedDialog(): void {
    this.showSpeedDialog = false;
    this.controlsMenuOpen = false;
    this.scheduleControlsHide();
  }

  private currentItem(): MediaItem {
    return {
      sourceId: this.params.sourceId,
      path: this.params.path,
      name: this.basename(this.params.path),
      size: this.fileSize,
      isDir: false,
      playable: true
    };
  }

  private isFavorite(): boolean {
    return AppContext.favorites.has(this.params.sourceId, this.params.path);
  }

  private toggleFavorite(): void {
    const item = this.currentItem();
    const favorite = AppContext.favorites.toggle({
      sourceId: item.sourceId,
      path: item.path,
      name: item.name,
      size: item.size,
      addedAt: Date.now()
    });
    AppContext.favorites.save();
    AppStorage.setOrCreate('favoritesRefreshToken', Date.now());
    this.getUIContext().getPromptAction().showToast({
      message: favorite ? '已加入收藏' : '已取消收藏'
    });
  }

  private async openInfo(): Promise<void> {
    const item = this.currentItem();
    const meta = AppContext.meta.get(item.sourceId, item.path, item.size);
    this.infoContainer = '';
    this.infoVideoCodec = '';
    this.infoAudioCodec = '';
    this.infoVisible = true;
    if (this.source === undefined) {
      return;
    }
    try {
      const decision = await AppContext.compat.check(this.source, item);
      const probe = decision.probe;
      if (probe !== undefined) {
        this.infoContainer = probe.container;
        this.infoVideoCodec = probe.videoCodecs.join(' / ');
        this.infoAudioCodec = probe.audioCodecs.join(' / ');
      }
      if (this.videoWidth === 0 && meta !== undefined && meta.width !== undefined) {
        this.videoWidth = meta.width;
      }
      if (this.videoHeight === 0 && meta !== undefined && meta.height !== undefined) {
        this.videoHeight = meta.height;
      }
    } catch (e) {
      console.warn(`读取视频信息失败: ${(e as Error).message}`);
    }
  }

  private async playPrevious(): Promise<void> {
    if (this.advancing) {
      return;
    }
    if (!AppContext.queue.hasPrevious()) {
      this.getUIContext().getPromptAction().showToast({ message: '已经是第一项' });
      return;
    }
    const previous = AppContext.queue.previous();
    if (previous !== undefined) {
      await this.switchTo(previous);
    }
  }

  private seekBy(deltaMs: number): void {
    this.touchControls();
    this.jump(deltaMs);
    const seconds = Math.round(deltaMs / 1000);
    this.showOsd('seek', seconds >= 0 ? `+${seconds}s` : `${seconds}s`, -1, 700);
  }

  private openGlobalSettings(): void {
    this.pathStack.pushPath({ name: Routes.SETTINGS_GENERAL });
  }

  private async openChapters(): Promise<void> {
    if (this.source === undefined) {
      return;
    }
    this.chapterVisible = true;
    if (this.chapters.length > 0) {
      return;
    }
    this.chapterLoading = true;
    try {
      this.chapters = await AppContext.chapters.probe(this.params.sourceId, this.source,
        this.params.path, this.fileSize);
    } catch (e) {
      this.chapters = [];
    } finally {
      this.chapterLoading = false;
    }
  }

  private currentChapterIndex(): number {
    let index = -1;
    for (let i = 0; i < this.chapters.length; i++) {
      if (this.positionMs >= this.chapters[i].startMs) {
        index = i;
      } else {
        break;
      }
    }
    return index;
  }

  private seekToChapter(ms: number): void {
    this.engine.seekAccurate(ms).catch((err: Error) => {
      console.warn(`章节跳转失败: ${err.message}`);
    });
    this.positionMs = ms;
    this.showOsd('seek', TimeFormat.duration(ms), -1, 800);
  }

  private seekToTimecode(ms: number): void {
    this.timecodeVisible = false;
    this.engine.seekAccurate(ms).catch((err: Error) => {
      console.warn(`时间码跳转失败: ${err.message}`);
    });
    this.positionMs = ms;
    this.showOsd('seek', TimeFormat.duration(ms), -1, 800);
  }

  private toggleFrameStep(): void {
    this.frameStepMode = !this.frameStepMode;
    if (this.frameStepMode) {
      this.engine.pause();
      this.showControls = true;
      this.clearControlsTimer();
    }
  }

  private frameStep(delta: number): void {
    const current = this.engine.position();
    const max = this.durationMs > 0 ? this.durationMs : current;
    const next = Math.max(0, Math.min(max, current + delta));
    this.engine.seekAccurate(next).catch((err: Error) => {
      console.warn(`逐帧失败: ${err.message}`);
    });
    this.positionMs = next;
    this.showOsd('seek', TimeFormat.duration(next), -1, 700);
  }

  private async screenshot(): Promise<void> {
    const source = this.source;
    if (source === undefined) {
      return;
    }
    await this.windowService.exitImmersive();
    try {
      const saved = await AppContext.capture.captureScreenshot(source, this.params.path,
        this.positionMs, this.basename(this.params.path));
      this.getUIContext().getPromptAction().showToast({
        message: saved ? '截图已保存' : '已取消'
      });
    } catch (err) {
      console.warn(`截图失败: ${(err as Error).message}`);
      this.getUIContext().getPromptAction().showToast({ message: '截图失败' });
    } finally {
      await this.windowService.enterImmersive();
    }
  }

  private async makeGif(): Promise<void> {
    const source = this.source;
    if (source === undefined || this.capturing) {
      return;
    }
    this.capturing = true;
    const wasPlaying = this.playing;
    if (wasPlaying) {
      this.engine.pause();
    }
    this.captureToken = new CaptureToken();
    this.captureText = '正在生成 GIF';
    this.captureProgress = 0;
    this.captureTotal = CaptureService.GIF_MAX_FRAMES;
    await this.windowService.exitImmersive();
    try {
      const saved = await AppContext.capture.captureGif(source, this.params.path,
        this.positionMs, this.durationMs, this.basename(this.params.path),
        (done: number, total: number) => {
          this.captureProgress = done;
          this.captureTotal = total;
          this.captureText = `GIF ${done}/${total}`;
        }, this.captureToken);
      this.getUIContext().getPromptAction().showToast({
        message: saved ? 'GIF 已保存' : '已取消'
      });
    } catch (e) {
      console.warn(`GIF 生成失败: ${(e as Error).message}`);
      this.getUIContext().getPromptAction().showToast({ message: 'GIF 生成失败' });
    } finally {
      this.capturing = false;
      await this.windowService.enterImmersive();
      if (wasPlaying && !this.disposed) {
        this.engine.play();
      }
    }
  }

  private moveQueueItem(index: number, delta: number): void {
    const target = index + delta;
    if (target < 0 || target >= this.queueItems.length) {
      return;
    }
    AppContext.queue.move(index, target);
    this.queueItems = AppContext.queue.list();
    this.syncQueueFlags();
  }

  private async clearQueue(): Promise<void> {
    const result = await this.getUIContext().getPromptAction().showDialog({
      title: '清空播放队列',
      message: '当前播放不受影响，队列中的其余条目将被移除。',
      buttons: [{ text: '取消', color: '#666666' }, { text: '清空', color: AppTheme.colors(true).danger }]
    });
    if (result.index !== 1) {
      return;
    }
    AppContext.queue.clear();
    this.queueItems = [];
    this.queueVisible = false;
    this.syncQueueFlags();
  }

  private copyCurrentPath(): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.params.path);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      this.getUIContext().getPromptAction().showToast({ message: '路径已复制' });
    }).catch((err: Error) => {
      this.getUIContext().getPromptAction().showToast({ message: '复制失败' });
    });
  }

  private sourceLabel(): string {
    const source = AppContext.sourceStore.get(this.params.sourceId);
    return source === undefined ? '' : source.label;
  }

  private bitrateText(): string {
    const duration = this.engine.duration();
    if (duration <= 0 || this.fileSize <= 0) {
      return '';
    }
    const bps = this.fileSize * 8 / (duration / 1000);
    return `${(bps / 1000000).toFixed(1)} Mbps`;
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
            seekStepMs: AppContext.settings.getSeekStepMs(),
            remainingMode: this.remainingMode,
            buffering: this.buffering,
            orientationLabel: this.orientationLabelText(),
            scaleLabel: this.scaleLabelText(),
            hasPrev: this.hasPrev,
            hasNext: this.hasNext,
            speedOptions: [0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4],
            previewUris: this.previewUris,
            previewIntervalMs: this.previewIntervalMs,
            previewCount: this.previewCount,
            onMenuOpenChange: (open: boolean) => this.onControlsMenuOpen(open),
            onBack: () => this.pathStack.pop(),
            onTogglePlay: () => {
              this.touchControls();
              this.togglePlayback();
            },
            onSeek: (ms: number) => {
              this.touchControls();
              this.engine.seek(ms).catch((err: Error) => {
                console.warn(`seek 失败: ${err.message}`);
              });
              this.positionMs = ms;
              this.requestPreviewAt(ms);
            },
            onSeekStateChange: (dragging: boolean) => {
              this.touchControls();
              this.isDragging = dragging;
              if (dragging) {
                this.requestPreviewAt(this.positionMs);
              }
            },
            onSeekBy: (deltaMs: number) => {
              this.seekBy(deltaMs);
            },
            onSpeed: (speed: number) => {
              this.touchControls();
              this.applySpeed(speed, AppContext.settings.getRememberSpeed());
            },
            onCustomSpeed: () => {
              this.touchControls();
              this.controlsMenuOpen = true;
              this.clearControlsTimer();
              this.showSpeedDialog = true;
            },
            onScaleMode: (index: number) => {
              this.touchControls();
              this.setScaleIndex(index);
            },
            onOrientationMode: (mode: string) => {
              this.touchControls();
              this.setOrientationMode(mode as PlayerOrientation);
            },
            onToggleTimeMode: () => {
              this.remainingMode = !this.remainingMode;
              this.touchControls();
            },
            onPrev: () => {
              this.touchControls();
              this.playPrevious().catch((err: Error) => {
                console.warn(`上一集失败: ${err.message}`);
              });
            },
            onNext: () => {
              this.touchControls();
              this.playNext().catch((err: Error) => {
                console.warn(`下一集失败: ${err.message}`);
              });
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
          Stack({ alignContent: Alignment.TopEnd }) {
            Column()
              .width('100%').height('100%')
              .backgroundColor('#66000000')
              .onClick(() => this.showMore = false)
            Scroll() {
              Column({ space: 6 }) {
            Button('视频信息').width('100%').height(36).fontSize(13).onClick(() => {
              this.showMore = false;
              this.openInfo().catch((err: Error) => {
                console.warn(`打开信息失败: ${err.message}`);
              });
            })
            Button(this.isFavorite() ? '取消收藏' : '加入收藏').width('100%').height(36).fontSize(13).onClick(() => {
              this.showMore = false;
              this.toggleFavorite();
            })
            Button('全局设置').width('100%').height(36).fontSize(13).onClick(() => {
              this.showMore = false;
              this.openGlobalSettings();
            })
            Button('章节').width('100%').height(36).fontSize(13).onClick(() => {
              this.showMore = false;
              this.openChapters().catch((err: Error) => {
                console.warn(`打开章节失败: ${err.message}`);
              });
            })
            Button('跳转到时间').width('100%').height(36).fontSize(13).onClick(() => {
              this.showMore = false;
              this.timecodeVisible = true;
            })
            Button(this.frameStepMode ? '退出逐帧' : '逐帧模式').width('100%').height(36).fontSize(13).onClick(() => {
              this.showMore = false;
              this.toggleFrameStep();
            })
            Button('截图').width('100%').height(36).fontSize(13).onClick(() => {
              this.showMore = false;
              this.screenshot().catch((err: Error) => {
                console.warn(`截图失败: ${err.message}`);
              });
            })
            Button('生成 GIF（3 秒）').width('100%').height(36).fontSize(13).onClick(() => {
              this.showMore = false;
              this.makeGif().catch((err: Error) => {
                console.warn(`生成 GIF 失败: ${err.message}`);
              });
            })
            Button('用当前画面作封面').width('100%').height(36).fontSize(13).onClick(() => {
              this.showMore = false;
              this.setCoverFromCurrent().catch((err: Error) => {
                console.warn(`设置封面失败: ${err.message}`);
              });
            })
            Button('回到封面帧').width('100%').height(36).fontSize(13).onClick(() => {
              this.showMore = false;
              this.jumpToCover().catch((err: Error) => {
                console.warn(`跳转封面帧失败: ${err.message}`);
              });
            })
            Button('从头播放').width('100%').height(36).fontSize(13).onClick(() => {
              this.showMore = false;
              this.restartFromBeginning();
            })
            if (AppContext.queue.hasNext()) {
              Button('下一集').width('100%').height(36).fontSize(13).onClick(() => {
                this.showMore = false;
                this.playNext().catch((err: Error) => {
                  console.warn(`下一集失败: ${err.message}`);
                });
              })
            }
            if (AppContext.queue.list().length > 0) {
              Button('播放队列').width('100%').height(36).fontSize(13).onClick(() => {
                this.showMore = false;
                this.queueItems = AppContext.queue.list();
                this.queueVisible = true;
              })
            }
            Button('关闭').width('100%').height(36).fontSize(13).onClick(() => this.showMore = false)
              }
              .width('100%')
              .padding(12)
            }
            .width(this.windowWidth < 600 ? 200 : 250)
            .constraintSize({ maxHeight: '80%' })
            .margin({ top: 64, right: 10 })
            .backgroundColor('#CC000000')
            .borderRadius(12)
            .scrollBar(BarState.Auto)
          }.width('100%').height('100%')
        }
        if (this.queueVisible) {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              Text('播放队列').fontSize(16).fontColor(Color.White).layoutWeight(1)
              Button('清空').fontSize(11).height(24).backgroundColor('#33FFFFFF')
                .onClick(() => {
                  this.clearQueue().catch((err: Error) => {
                    console.warn(`清空队列失败: ${err.message}`);
                  });
                })
              Button('关闭').onClick(() => this.queueVisible = false)
            }.width('100%')
            List({ space: 6 }) {
              ForEach(this.queueItems, (item: QueueItem, index: number) => {
                ListItem() {
                  Row({ space: 8 }) {
                    Text(item.name).fontSize(13).fontColor(Color.White).maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                    if (index === AppContext.queue.currentIndex()) {
                      Text('播放中').fontSize(10).fontColor(AppTheme.colors(true).accentText)
                    }
                    Button('↑').fontSize(10).height(22).backgroundColor('#33FFFFFF')
                      .enabled(index > 0)
                      .hitTestBehavior(HitTestMode.Block)
                      .onClick((event: ClickEvent) => {
                        const ev = event as ClickEventWithPropagation;
                        if (ev.stopPropagation !== undefined) {
                          ev.stopPropagation();
                        }
                        this.moveQueueItem(index, -1);
                      })
                    Button('↓').fontSize(10).height(22).backgroundColor('#33FFFFFF')
                      .enabled(index < this.queueItems.length - 1)
                      .hitTestBehavior(HitTestMode.Block)
                      .onClick((event: ClickEvent) => {
                        const ev = event as ClickEventWithPropagation;
                        if (ev.stopPropagation !== undefined) {
                          ev.stopPropagation();
                        }
                        this.moveQueueItem(index, 1);
                      })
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
                        this.syncQueueFlags();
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

        if (this.reconnecting) {
          Column({ space: 10 }) {
            LoadingProgress().width(40).height(40).color(Color.White)
            Text(this.reconnectText).fontSize(14).fontColor(Color.White)
          }
          .width('100%').height('100%')
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#33000000')
          .hitTestBehavior(HitTestMode.None)
        }

        if (this.buffering && !this.reconnecting) {
          Column() {
            LoadingProgress().width(40).height(40).color(Color.White)
          }
          .width('100%').height('100%')
          .justifyContent(FlexAlign.Center)
          .hitTestBehavior(HitTestMode.None)
        }

        if (this.osdMode !== 'none') {
          Column() {
            PlayerOsd({
              mode: this.osdMode,
              text: this.osdText,
              percent: this.osdPercent
            })
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .hitTestBehavior(HitTestMode.None)
        }

        if (this.showSpeedDialog) {
          Stack() {
            Column()
              .width('100%').height('100%').backgroundColor('#66000000')
              .onClick(() => this.closeSpeedDialog())
            SpeedDialog({
              show: $showSpeedDialog,
              current: this.speed,
              onPick: (speed: number) => {
                this.applySpeed(speed, AppContext.settings.getRememberSpeed());
                this.closeSpeedDialog();
              },
              onCancel: () => this.closeSpeedDialog()
            })
          }.width('100%').height('100%').alignContent(Alignment.Center)
        }

        if (this.infoVisible) {
          Stack() {
            Column()
              .width('100%').height('100%').backgroundColor('#66000000')
              .onClick(() => this.infoVisible = false)
            MediaInfoSheet({
              title: this.basename(this.params.path),
              sourceLabel: this.sourceLabel(),
              path: this.params.path,
              fileSize: this.fileSize,
              durationMs: this.engine.duration(),
              videoWidth: this.videoWidth,
              videoHeight: this.videoHeight,
              container: this.infoContainer,
              videoCodec: this.infoVideoCodec,
              audioCodec: this.infoAudioCodec,
              bitrate: this.bitrateText(),
              onCopyPath: () => this.copyCurrentPath(),
              onClose: () => this.infoVisible = false
            })
          }.width('100%').height('100%').alignContent(Alignment.Center)
        }

        if (this.frameStepMode) {
          Row({ space: 12 }) {
            Button('« 上一帧').onClick(() => this.frameStep(-33))
            Text(TimeFormat.duration(this.positionMs)).fontSize(13).fontColor(Color.White)
            Button('下一帧 »').onClick(() => this.frameStep(33))
            Button('退出').onClick(() => this.frameStepMode = false)
          }
          .padding(10)
          .backgroundColor('#CC000000')
          .borderRadius(10)
          .position({ x: '24%', y: '76%' })
        }

        if (this.chapterVisible) {
          Stack() {
            Column()
              .width('100%').height('100%').backgroundColor('#66000000')
              .onClick(() => this.chapterVisible = false)
            ChapterSheet({
              chapters: this.chapters,
              currentIndex: this.currentChapterIndex(),
              loading: this.chapterLoading,
              onSeek: (ms: number) => this.seekToChapter(ms),
              onClose: () => this.chapterVisible = false
            })
          }.width('100%').height('100%').alignContent(Alignment.Center)
        }

        if (this.timecodeVisible) {
          Stack() {
            Column()
              .width('100%').height('100%').backgroundColor('#66000000')
              .onClick(() => this.timecodeVisible = false)
            TimecodeDialog({
              show: $timecodeVisible,
              durationMs: this.durationMs,
              onConfirm: (ms: number) => this.seekToTimecode(ms),
              onCancel: () => this.timecodeVisible = false
            })
          }.width('100%').height('100%').alignContent(Alignment.Center)
        }

        if (this.capturing) {
          Column({ space: 10 }) {
            Text(this.captureText).fontSize(14).fontColor(Color.White)
            Progress({
              value: this.captureProgress,
              total: Math.max(1, this.captureTotal),
              type: ProgressType.Linear
            }).width(220).color(AppTheme.colors(true).accent)
            Button('取消').onClick(() => this.captureToken.cancel())
          }
          .padding(16)
          .backgroundColor('#CC000000')
          .borderRadius(12)
          .position({ x: '36%', y: '40%' })
        }
      }.width('100%').height('100%').backgroundColor(Color.Black)
    }
    .hideTitleBar(true)
    .backgroundColor(Color.Black)
  }
}
