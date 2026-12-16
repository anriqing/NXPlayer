import { common } from '@kit.AbilityKit';
import { setSmbCacheDir } from '@ohos/libsmbclient';
import { setHybridSmbCacheDir } from '../service/smb/HybridSmbAdapter';
import { SourceStore } from '../service/library/SourceStore';
import { CredentialStore } from '../service/library/CredentialStore';
import { LocalHttpServer } from '../service/http/LocalHttpServer';
import { LibraryStore } from '../service/library/LibraryStore';
import { RecentIndexStore } from '../service/library/RecentIndexStore';
import { AppSettings } from '../service/library/AppSettings';
import { ThumbnailService } from '../service/thumb/ThumbnailService';
import { CoverService } from '../service/thumb/CoverService';
import { PreviewStripService } from '../service/thumb/PreviewStripService';
import { ProgressStore } from '../service/play/ProgressStore';
import { HistoryStore } from '../service/play/HistoryStore';
import { PlaybackQueue, QueueSnapshot } from '../service/play/PlaybackQueue';
import { QueueStore } from '../service/play/QueueStore';
import { PlaybackPrefsStore } from '../service/play/PlaybackPrefsStore';
import { MediaMetaStore } from '../service/library/MediaMetaStore';
import { FavoritesStore } from '../service/library/FavoritesStore';
import { ScanCoordinator } from '../service/library/ScanCoordinator';
import { SearchTextIndex } from '../service/library/SearchTextIndex';
import { SearchHistoryStore } from '../service/library/SearchHistoryStore';
import { ChapterService } from '../service/media/ChapterService';
import { CaptureService } from '../service/media/CaptureService';
import { LibraryMutations } from '../service/library/LibraryMutations';
import { CompatService } from '../service/compat/CompatService';
import { SearchService } from '../service/library/SearchService';
import { SubtitlePrefsStore } from '../service/subtitle/SubtitlePrefsStore';
import { Paths } from './Constants';

// Process-wide service locator. EntryAbility.onCreate calls init() before any
// page loads. Default instances exist only so the statics satisfy strict
// property initialization; init() replaces every one of them.
export class AppContext {
  static ctx: common.UIAbilityContext | undefined = undefined;
  static sourceStore: SourceStore = new SourceStore('');
  static credentials: CredentialStore = new CredentialStore();
  static httpServer: LocalHttpServer = new LocalHttpServer();
  static libraryStore: LibraryStore = new LibraryStore();
  // Shared recent-index store so the Recent Added page, BrowsePage and source
  // deletion all read/write the same per-source index files under files/recent.
  static recentIndex: RecentIndexStore = new RecentIndexStore('');
  static settings: AppSettings = new AppSettings('');
  static thumb: ThumbnailService = new ThumbnailService();
  static cover: CoverService = new CoverService();
  static preview: PreviewStripService = new PreviewStripService();
  static progressStore: ProgressStore = new ProgressStore('');
  static historyStore: HistoryStore = new HistoryStore('');
  static compat: CompatService = new CompatService();
  static search: SearchService = new SearchService();
  static searchText: SearchTextIndex = new SearchTextIndex('');
  static searchHistory: SearchHistoryStore = new SearchHistoryStore('');
  static chapters: ChapterService = new ChapterService();
  static capture: CaptureService = new CaptureService();
  static queue: PlaybackQueue = new PlaybackQueue();
  static queueStore: QueueStore = new QueueStore('');
  static meta: MediaMetaStore = new MediaMetaStore('');
  static favorites: FavoritesStore = new FavoritesStore('');
  static playbackPrefs: PlaybackPrefsStore = new PlaybackPrefsStore('');
  static subtitlePrefs: SubtitlePrefsStore = new SubtitlePrefsStore('');
  static scan: ScanCoordinator = new ScanCoordinator(new SourceStore(''), new CredentialStore(),
    new RecentIndexStore(''), new LocalHttpServer());
  static mutations: LibraryMutations = new LibraryMutations();
  private static metaSaveTimer: number = -1;

  // Thumbnail probes arrive in bursts; coalesce their metadata writes.
  static scheduleMetaSave(): void {
    if (AppContext.metaSaveTimer >= 0) {
      clearTimeout(AppContext.metaSaveTimer);
    }
    AppContext.metaSaveTimer = setTimeout(() => {
      AppContext.metaSaveTimer = -1;
      AppContext.meta.save();
    }, 2000);
  }

  static init(context: common.UIAbilityContext): void {
    AppContext.ctx = context;
    // libsmbclient needs a writable cache directory before any connection.
    try {
      setSmbCacheDir(context.cacheDir);
      // TaskPool read workers each have their own libsmbclient module instance,
      // so hand them the same cache dir (see HybridSmbAdapter.readRangeTask).
      setHybridSmbCacheDir(context.cacheDir);
    } catch (e) {
      // Non-fatal here: the SMB adapter reports a clearer error on connect.
    }
    const files = context.filesDir;
    AppContext.sourceStore = new SourceStore(`${files}/sources.json`);
    AppContext.sourceStore.load();
    AppContext.credentials = new CredentialStore();
    AppContext.httpServer = new LocalHttpServer();
    AppContext.libraryStore = new LibraryStore();
    AppContext.recentIndex = new RecentIndexStore(`${files}/${Paths.RECENT_DIR}`);
    AppContext.settings = new AppSettings(`${files}/settings.json`);
    AppContext.settings.load();
    AppContext.progressStore = new ProgressStore(`${files}/progress.json`);
    AppContext.progressStore.load();
    AppContext.historyStore = new HistoryStore(`${files}/history.json`);
    AppContext.historyStore.load();
    AppContext.meta = new MediaMetaStore(`${files}/media-meta.json`);
    AppContext.meta.load();
    AppContext.favorites = new FavoritesStore(`${files}/favorites.json`);
    AppContext.favorites.load();
    AppContext.playbackPrefs = new PlaybackPrefsStore(`${files}/playback-prefs.json`);
    AppContext.playbackPrefs.load();
    AppContext.subtitlePrefs = new SubtitlePrefsStore(`${files}/subtitle-prefs.json`);
    AppContext.subtitlePrefs.load();
    AppContext.queueStore = new QueueStore(`${files}/queue.json`);
    const savedQueue = AppContext.queueStore.load();
    const validItems = savedQueue.items.filter((item) =>
      AppContext.sourceStore.get(item.sourceId) !== undefined);
    const restored: QueueSnapshot = {
      items: validItems,
      index: validItems.length === 0 ? -1 : Math.min(savedQueue.index, validItems.length - 1)
    };
    AppContext.queue.restore(restored);
    AppContext.queue.setChangeListener(() => {
      AppContext.queueStore.save(AppContext.queue.snapshot());
    });
    AppContext.thumb = new ThumbnailService();
    AppContext.thumb.configure(context.cacheDir);
    AppContext.thumb.setDefaultFrameSeconds(AppContext.settings.getCoverFrameSeconds());
    AppContext.thumb.setMetaSink((item, meta) => {
      AppContext.meta.put(item.sourceId, item.path, item.size, {
        durationMs: meta.durationMs,
        width: meta.width > 0 ? meta.width : undefined,
        height: meta.height > 0 ? meta.height : undefined,
        updatedAt: Date.now()
      });
      AppContext.scheduleMetaSave();
    });
    AppContext.cover = new CoverService();
    AppContext.cover.configure(files);
    AppContext.cover.load();
    AppContext.preview = new PreviewStripService();
    AppContext.preview.configure(context.cacheDir);
    AppContext.compat = new CompatService();
    AppContext.compat.configure(`${files}/compat.json`);
    AppContext.search = new SearchService();
    AppContext.search.configure(AppContext.recentIndex);
    AppContext.searchText = new SearchTextIndex(`${files}/search-text.json`);
    AppContext.searchText.load();
    AppContext.searchHistory = new SearchHistoryStore(`${files}/search-history.json`);
    AppContext.searchHistory.load();
    AppContext.chapters = new ChapterService();
    AppContext.capture = new CaptureService();
    AppContext.capture.configure(context);
    AppContext.scan = new ScanCoordinator(AppContext.sourceStore, AppContext.credentials,
      AppContext.recentIndex, AppContext.httpServer);
    AppContext.mutations = new LibraryMutations();
    AppContext.mutations.configure(AppContext.historyStore, AppContext.progressStore,
      AppContext.favorites, AppContext.queue, AppContext.recentIndex, AppContext.libraryStore,
      AppContext.cover, AppContext.thumb, AppContext.meta, AppContext.sourceStore,
      AppContext.credentials, AppContext.playbackPrefs,
      () => {
        AppStorage.setOrCreate('sourcesRefreshToken', Date.now());
      });
  }
}
