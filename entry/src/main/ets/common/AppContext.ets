import { common } from '@kit.AbilityKit';
import { setSmbCacheDir } from '@ohos/libsmbclient';
import { setHybridSmbCacheDir } from '../service/smb/HybridSmbAdapter';
import { SourceStore } from '../service/library/SourceStore';
import { CredentialStore } from '../service/library/CredentialStore';
import { LocalHttpServer } from '../service/http/LocalHttpServer';
import { LibraryStore } from '../service/library/LibraryStore';
import { ThumbnailService } from '../service/thumb/ThumbnailService';
import { CoverService } from '../service/thumb/CoverService';
import { ProgressStore } from '../service/play/ProgressStore';
import { HistoryStore } from '../service/play/HistoryStore';

// Process-wide service locator. EntryAbility.onCreate calls init() before any
// page loads. Default instances exist only so the statics satisfy strict
// property initialization; init() replaces every one of them.
export class AppContext {
  static ctx: common.UIAbilityContext | undefined = undefined;
  static sourceStore: SourceStore = new SourceStore('');
  static credentials: CredentialStore = new CredentialStore();
  static httpServer: LocalHttpServer = new LocalHttpServer();
  static libraryStore: LibraryStore = new LibraryStore();
  static thumb: ThumbnailService = new ThumbnailService();
  static cover: CoverService = new CoverService();
  static progressStore: ProgressStore = new ProgressStore('');
  static historyStore: HistoryStore = new HistoryStore('');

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
    AppContext.progressStore = new ProgressStore(`${files}/progress.json`);
    AppContext.progressStore.load();
    AppContext.historyStore = new HistoryStore(`${files}/history.json`);
    AppContext.historyStore.load();
    AppContext.thumb = new ThumbnailService();
    AppContext.thumb.configure(context.cacheDir);
    AppContext.cover = new CoverService();
    AppContext.cover.configure(files);
    AppContext.cover.load();
  }
}
