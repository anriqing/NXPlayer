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
import { PlaybackQueue } from '../service/play/PlaybackQueue';
import { CompatService } from '../service/compat/CompatService';
import { SearchService } from '../service/library/SearchService';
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
  static queue: PlaybackQueue = new PlaybackQueue();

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
    AppContext.thumb = new ThumbnailService();
    AppContext.thumb.configure(context.cacheDir);
    AppContext.thumb.setDefaultFrameSeconds(AppContext.settings.getCoverFrameSeconds());
    AppContext.cover = new CoverService();
    AppContext.cover.configure(files);
    AppContext.cover.load();
    AppContext.preview = new PreviewStripService();
    AppContext.preview.configure(context.cacheDir);
    AppContext.compat = new CompatService();
    AppContext.compat.configure(`${files}/compat.json`);
    AppContext.search = new SearchService();
    AppContext.search.configure(AppContext.recentIndex);
    AppContext.queue = new PlaybackQueue();
  }
}
