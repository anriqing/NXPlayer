import { Source, MediaItem, HistoryEntry, RecentEntry } from '../model/Types';
import { AppContext } from '../common/AppContext';
import { Routes, BrowseParams, PlayerParams } from '../common/NavigationRoutes';
import { MediaSourceFactory } from '../service/media/MediaSourceFactory';
import { MediaSource } from '../service/media/MediaSource';
import { SmbClientFactory } from '../service/smb/SmbClientFactory';
import { SmbCredential } from '../service/smb/SmbClient';
import { isEntryNew } from '../service/library/RecentAddedIndex';
import { VideoCard } from '../components/VideoCard';
import { EmptyState } from '../components/EmptyState';
import { FileActionsSheet } from '../components/FileActionsSheet';
import { RenameDialog } from '../components/RenameDialog';
import { MediaInfoSheet } from '../components/MediaInfoSheet';
import { SortMode, filterMediaItems, sortMediaItems } from '../utils/MediaSort';
import { QueueItem } from '../service/play/PlaybackQueue';
import { FileType } from '../utils/FileType';
import { mediaKey } from '../common/MediaKeys';
import { matchesMediaItem } from '../utils/SearchMatch';
import { ratioOf, isFinished, remainingLabel } from '../utils/WatchProgress';
import { pasteboard } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';
import { Type, Control } from '../common/Typography';
import { BrowseListRow } from '../components/BrowseListRow';
import { folderCovers } from '../service/library/FolderCovers';

@Component
export struct BrowsePage {
  params: BrowseParams = { sourceId: '', path: '' };
  @Consume('pathStack') pathStack: NavPathStack;
  @State items: MediaItem[] = [];
  // Paths of entries flagged NEW by the source's recent index. Recomputed on
  // every load(); a file only qualifies once a scan has indexed it.
  @State newPaths: string[] = [];
  // Every ancestor directory of a NEW file, so a folder leading down to new
  // content is flagged too (e.g. a/b/c.mkv marks a and a/b; never root '').
  @State newDirs: string[] = [];
  @State loading: boolean = false;
  @State refreshing: boolean = false;
  @State error: string = '';
  @State grid: boolean = true;
  @State display: MediaItem[] = [];
  @State sortMode: SortMode = 'name';
  @State onlyPlayable: boolean = false;
  @State selecting: boolean = false;
  @State selected: string[] = [];
  @State searchOpen: boolean = false;
  @State localQuery: string = '';
  @State actionsItem: MediaItem | undefined = undefined;
  @State renameItem: MediaItem | undefined = undefined;
  @State renameVisible: boolean = false;
  @State infoItem: MediaItem | undefined = undefined;
  @State infoContainer: string = '';
  @State infoVideoCodec: string = '';
  @State infoAudioCodec: string = '';
  @State infoWidth: number = 0;
  @State infoHeight: number = 0;
  @StorageProp('windowWidthVp') windowWidth: number = 360;
  @StorageLink('libraryRefreshToken') @Watch('onLibraryChanged') libraryToken: number = 0;
  @StorageProp('historyRefreshToken') @Watch('onHistoryChanged') historyToken: number = 0;
  @StorageProp('isDark') isDark: boolean = false;

  private source: MediaSource | undefined = undefined;
  private retriedLoad: boolean = false;

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }
  private progressByKey: Map<string, HistoryEntry> = new Map();

  async aboutToAppear(): Promise<void> {
    this.sortMode = AppContext.settings.getBrowseSortMode();
    this.grid = AppContext.settings.getBrowseGridView();
    this.onlyPlayable = AppContext.settings.getBrowseOnlyPlayable();
    this.rebuildFolderCovers();
    await this.reload();
  }

  // Folder tiles borrow one frame from a video inside them; the scan index
  // supplies the mapping so no extra SMB listing is needed. Probed resolutions
  // steer the pick toward landscape videos, whose frame fills a 16:9 tile.
  private rebuildFolderCovers(): void {
    folderCovers.build(AppContext.search.collect(AppContext.sourceStore.list()),
      (entry: RecentEntry): boolean => {
        const meta = AppContext.meta.get(entry.sourceId, entry.path, entry.size);
        if (meta === undefined || meta.width === undefined || meta.height === undefined) {
          return false;
        }
        return meta.width >= meta.height;
      });
  }

  onLibraryChanged(): void {
    this.rebuildFolderCovers();
    this.reload().catch((err: Error) => {
      console.warn(`库变更后刷新失败: ${err.message}`);
    });
  }

  onHistoryChanged(): void {
    this.rebuildProgress();
    this.display = this.display.slice();
  }

  // 1 column below 600vp, 2 through 840vp, 3 through 1200vp, 7 above. The
  // tablet/desktop breakpoint is dense on purpose: five large tiles left a
  // directory of folders looking mostly empty.
  private columns(): string {
    if (this.windowWidth < 600) {
      return '1fr';
    }
    if (this.windowWidth < 840) {
      return '1fr 1fr';
    }
    if (this.windowWidth <= 1200) {
      return '1fr 1fr 1fr';
    }
    return '1fr 1fr 1fr 1fr 1fr 1fr 1fr';
  }

  // List mode uses rows: two columns already halve the empty width on tablets,
  // three keep a ~460vp row at 1440vp instead of one very long line.
  private listColumns(): string {
    if (this.windowWidth < 840) {
      return '1fr';
    }
    if (this.windowWidth < 1200) {
      return '1fr 1fr';
    }
    return '1fr 1fr 1fr';
  }

  private dirCount(): number {
    let count: number = 0;
    for (const item of this.display) {
      if (item.isDir) {
        count += 1;
      }
    }
    return count;
  }

  // NEW lookup for one row: files consult newPaths, directories newDirs.
  private isNewPath(item: MediaItem): boolean {
    if (item.isDir) {
      return this.newDirs.includes(item.path);
    }
    return this.newPaths.includes(item.path);
  }

  // Records/clears a source-level connection failure so the sources list can
  // flag it, while this page keeps its own error + retry UI.
  private markSourceError(): void {
    const current: string[] = AppStorage.get<string[]>('sourceErrors') ?? [];
    if (!current.includes(this.params.sourceId)) {
      const errors = current.slice();
      errors.push(this.params.sourceId);
      AppStorage.setOrCreate('sourceErrors', errors);
    }
  }

  private clearSourceError(): void {
    const current: string[] = AppStorage.get<string[]>('sourceErrors') ?? [];
    if (current.includes(this.params.sourceId)) {
      AppStorage.setOrCreate('sourceErrors',
        current.filter((id: string) => id !== this.params.sourceId));
    }
  }

  private async ensureSource(source: Source): Promise<MediaSource> {
    if (this.source !== undefined) {
      return this.source;
    }
    const credential = await AppContext.credentials.get(source.id);
    const empty: SmbCredential = { user: '', password: '', domain: '' };
    const cred: SmbCredential = credential === undefined ? empty : credential;
    this.source = await MediaSourceFactory.create(source, AppContext.httpServer, cred);
    return this.source;
  }

  private async reload(): Promise<void> {
    await this.load(true);
  }

  private async load(showSpinner: boolean): Promise<void> {
    const source = AppContext.sourceStore.get(this.params.sourceId);
    if (source === undefined) {
      this.error = '来源不存在';
      return;
    }
    if (showSpinner) {
      this.loading = true;
    }
    this.error = '';
    try {
      const mediaSource = await this.ensureSource(source);
      this.items = await AppContext.libraryStore.list(mediaSource, source.id, this.params.path);
      this.fillDurations();
      this.rebuildProgress();
      this.rebuildDisplay();
      this.loadNewPaths(source);
      this.clearSourceError();
      this.retriedLoad = false;
    } catch (e) {
      if (source.type === 'smb' && !this.retriedLoad) {
        this.retriedLoad = true;
        try {
          MediaSourceFactory.drop(source.id);
          await SmbClientFactory.drop(source.id);
          this.source = undefined;
          await new Promise<void>((resolve) => setTimeout(resolve, 800));
          await this.load(false);
          this.retriedLoad = false;
          return;
        } catch (retryErr) {
          console.warn(`列表自动重连失败: ${(retryErr as Error).message}`);
        }
      }
      this.error = `加载失败：${(e as Error).message}`;
      this.markSourceError();
    } finally {
      this.loading = false;
    }
  }

  // NEW flags come from the source's on-disk recent index (written by the
  // Recent Added scans). A corrupt index is ignored: the next scan rebuilds it,
  // and no badge is better than a wrong one.
  private loadNewPaths(source: Source): void {
    // No completed baseline (including a partial one) means the source has
    // never been scanned; every indexed entry would otherwise read as new, so
    // show no badges at all.
    if (source.baselineAt === undefined) {
      this.newPaths = [];
      this.newDirs = [];
      return;
    }
    const loaded = AppContext.recentIndex.load(source.id);
    if (loaded.corrupted) {
      this.newPaths = [];
      this.newDirs = [];
      return;
    }
    const baselineAt = source.baselineAt;
    const now = Date.now();
    const paths: string[] = [];
    for (const entry of loaded.entries) {
      if (isEntryNew(entry, baselineAt, now)) {
        paths.push(entry.path);
      }
    }
    this.newPaths = paths;
    this.newDirs = this.collectNewDirs(paths);
  }

  // Ancestor directories of every NEW file, de-duplicated and excluding the
  // root '' so the current folder itself never counts. Paths are relative and
  // '/'-separated (a/b/c.mkv -> a, a/b).
  private collectNewDirs(paths: string[]): string[] {
    const dirs: string[] = [];
    const seen: Set<string> = new Set();
    for (const p of paths) {
      const parts = p.split('/');
      let prefix = '';
      // Skip the last segment: it is the file, not a directory.
      for (let i = 0; i < parts.length - 1; i++) {
        prefix = prefix === '' ? parts[i] : `${prefix}/${parts[i]}`;
        if (prefix !== '' && !seen.has(prefix)) {
          seen.add(prefix);
          dirs.push(prefix);
        }
      }
    }
    return dirs;
  }

  // Hard refresh: a dead SMB session can be handed back by the caches, so drop
  // the media source, disconnect the SMB session, invalidate this source's
  // directory cache and rebuild from scratch. Used by both retry and pull-down.
  private async refresh(showSpinner: boolean): Promise<void> {
    try {
      MediaSourceFactory.drop(this.params.sourceId);
      try {
        await SmbClientFactory.drop(this.params.sourceId);
      } catch (e) {
        console.warn(`断开 SMB 会话失败: ${(e as Error).message}`);
      }
      AppContext.libraryStore.invalidate(this.params.sourceId);
      this.source = undefined;
      await this.load(showSpinner);
    } finally {
      this.refreshing = false;
    }
  }

  private rebuildDisplay(): void {
    let list = filterMediaItems(this.items, this.onlyPlayable);
    if (this.localQuery.trim() !== '') {
      list = list.filter((item: MediaItem) => matchesMediaItem(item, this.localQuery));
    }
    this.display = sortMediaItems(list, this.sortMode);
  }

  private fillDurations(): void {
    for (const item of this.items) {
      if (item.isDir) {
        continue;
      }
      const meta = AppContext.meta.get(item.sourceId, item.path, item.size);
      if (meta !== undefined && meta.durationMs > 0) {
        item.durationMs = meta.durationMs;
      }
    }
  }

  private rebuildProgress(): void {
    this.progressByKey.clear();
    for (const entry of AppContext.historyStore.list()) {
      this.progressByKey.set(mediaKey(entry.sourceId, entry.path), entry);
    }
  }

  private progressOf(item: MediaItem): HistoryEntry | undefined {
    return this.progressByKey.get(mediaKey(item.sourceId, item.path));
  }

  private progressRatioOf(item: MediaItem): number {
    const entry = this.progressOf(item);
    return entry === undefined ? 0 : ratioOf(entry.positionMs, entry.durationMs);
  }

  private progressLabelOf(item: MediaItem): string {
    const entry = this.progressOf(item);
    if (entry === undefined) {
      return '';
    }
    return isFinished(entry.positionMs, entry.durationMs)
      ? '已看完' : remainingLabel(entry.positionMs, entry.durationMs);
  }

  private isSelected(item: MediaItem): boolean {
    return this.selected.includes(mediaKey(item.sourceId, item.path));
  }

  private toggleSelected(item: MediaItem): void {
    const key = mediaKey(item.sourceId, item.path);
    if (this.selected.includes(key)) {
      this.selected = this.selected.filter((k: string) => k !== key);
    } else {
      this.selected = this.selected.concat([key]);
    }
  }

  private exitSelecting(): void {
    this.selecting = false;
    this.selected = [];
  }

  private selectedItems(): MediaItem[] {
    return this.items.filter((item: MediaItem) =>
      !item.isDir && this.selected.includes(mediaKey(item.sourceId, item.path)));
  }

  private selectAll(): void {
    this.selected = this.display
      .filter((item: MediaItem) => !item.isDir)
      .map((item: MediaItem) => mediaKey(item.sourceId, item.path));
  }

  private sortLabel(): string {
    if (this.sortMode === 'mtime') {
      return '时间';
    }
    return this.sortMode === 'size' ? '大小' : '名称';
  }

  private open(item: MediaItem): void {
    if (this.selecting) {
      if (!item.isDir) {
        this.toggleSelected(item);
      }
      return;
    }
    if (item.isDir) {
      const params: BrowseParams = { sourceId: item.sourceId, path: item.path };
      this.pathStack.pushPath({ name: Routes.BROWSE, param: params });
      return;
    }
    this.openVideo(item).catch((err: Error) => {
      this.getUIContext().getPromptAction().showToast({ message: `无法打开：${err.message}` });
    });
  }

  private openActions(item: MediaItem): void {
    if (this.selecting) {
      if (!item.isDir) {
        this.toggleSelected(item);
      }
      return;
    }
    if (item.isDir) {
      return;
    }
    this.actionsItem = item;
  }

  private sourceForItem(item: MediaItem): Promise<MediaSource> {
    const source = AppContext.sourceStore.get(item.sourceId);
    if (source === undefined) {
      return Promise.reject(new Error('来源不存在'));
    }
    return this.ensureSource(source);
  }

  private async deleteItems(items: MediaItem[]): Promise<void> {
    if (items.length === 0) {
      return;
    }
    const message = items.length === 1
      ? `删除“${items[0].name}”？此操作不可撤销。`
      : `删除 ${items.length} 个文件？此操作不可撤销。`;
    const result = await this.getUIContext().getPromptAction().showDialog({
      title: '删除文件',
      message: message,
      buttons: [{ text: '取消', color: '#666666' }, { text: '删除', color: this.colors().danger }]
    });
    if (result.index !== 1) {
      return;
    }
    let ok = 0;
    let failed = 0;
    for (const item of items) {
      try {
        const source = await this.sourceForItem(item);
        await source.remove(item.path);
        await AppContext.mutations.onRemoved(item.sourceId, item);
        ok += 1;
      } catch (e) {
        console.warn(`删除失败 ${item.path}: ${(e as Error).message}`);
        failed += 1;
      }
    }
    this.exitSelecting();
    this.actionsItem = undefined;
    this.getUIContext().getPromptAction().showToast({
      message: failed === 0 ? `已删除 ${ok} 项` : `成功 ${ok} 项，失败 ${failed} 项`
    });
    await this.load(false);
  }

  private deleteSelected(): void {
    this.deleteItems(this.selectedItems()).catch((err: Error) => {
      this.getUIContext().getPromptAction().showToast({ message: `删除失败：${err.message}` });
    });
  }

  private async renameItemTo(item: MediaItem, newName: string): Promise<void> {
    const source = await this.sourceForItem(item);
    await source.rename(item.path, newName);
    const slash = item.path.lastIndexOf('/');
    const parent = slash >= 0 ? item.path.substring(0, slash) : '';
    const newPath = parent === '' ? newName : `${parent}/${newName}`;
    await AppContext.mutations.onRenamed(item.sourceId, item, newPath, newName);
    this.renameVisible = false;
    this.renameItem = undefined;
    await this.load(false);
  }

  private async openInfo(item: MediaItem): Promise<void> {
    this.actionsItem = undefined;
    const meta = AppContext.meta.get(item.sourceId, item.path, item.size);
    this.infoWidth = meta !== undefined && meta.width !== undefined ? meta.width : 0;
    this.infoHeight = meta !== undefined && meta.height !== undefined ? meta.height : 0;
    this.infoContainer = '';
    this.infoVideoCodec = '';
    this.infoAudioCodec = '';
    this.infoItem = item;
    try {
      const source = await this.sourceForItem(item);
      const decision = await AppContext.compat.check(source, item);
      const probe = decision.probe;
      if (probe !== undefined) {
        this.infoContainer = probe.container;
        this.infoVideoCodec = probe.videoCodecs.join(' / ');
        this.infoAudioCodec = probe.audioCodecs.join(' / ');
      }
    } catch (e) {
      console.warn(`读取视频信息失败: ${(e as Error).message}`);
    }
  }

  private toggleFavorite(item: MediaItem): void {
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
    this.actionsItem = undefined;
  }

  private enqueue(item: MediaItem): void {
    AppContext.queue.insert({
      sourceId: item.sourceId,
      path: item.path,
      name: item.name,
      size: item.size
    }, AppContext.queue.currentIndex() + 1);
    this.getUIContext().getPromptAction().showToast({ message: '已加入播放队列' });
    this.actionsItem = undefined;
  }

  private async setCover(item: MediaItem): Promise<void> {
    try {
      const source = await this.sourceForItem(item);
      const seconds = AppContext.settings.getCoverFrameSeconds() * 1000;
      const duration = item.durationMs ?? 0;
      const position = duration > 0 ? Math.min(seconds, Math.max(0, duration - 1000)) : seconds;
      await AppContext.cover.setCover(mediaKey(item.sourceId, item.path), source, item.path,
        position);
      AppStorage.setOrCreate('coverRefreshToken', Date.now());
      this.getUIContext().getPromptAction().showToast({ message: '已设为封面' });
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({ message: '取帧失败，请重试' });
    }
    this.actionsItem = undefined;
  }

  private copyPath(item: MediaItem): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, item.path);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      this.getUIContext().getPromptAction().showToast({ message: '路径已复制' });
    }).catch((err: Error) => {
      this.getUIContext().getPromptAction().showToast({ message: '复制失败' });
    });
  }

  private async shareItem(item: MediaItem): Promise<void> {
    const source = AppContext.sourceStore.get(item.sourceId);
    if (source === undefined || source.type !== 'local' || source.localRootUri === undefined) {
      return;
    }
    const root = source.localRootUri;
    const path = root.endsWith('/') ? `${root}${item.path}` : `${root}/${item.path}`;
    try {
      const data = new systemShare.SharedData({
        utd: 'general.file',
        uri: path,
        title: item.name
      });
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const options: systemShare.ShareControllerOptions = {};
      await new systemShare.ShareController(data).show(ctx, options);
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({ message: '无法打开分享面板' });
    }
    this.actionsItem = undefined;
  }

  private favoriteSelected(): void {
    const items = this.selectedItems();
    for (const item of items) {
      if (!AppContext.favorites.has(item.sourceId, item.path)) {
        AppContext.favorites.add({
          sourceId: item.sourceId,
          path: item.path,
          name: item.name,
          size: item.size,
          addedAt: Date.now()
        });
      }
    }
    AppContext.favorites.save();
    AppStorage.setOrCreate('favoritesRefreshToken', Date.now());
    this.getUIContext().getPromptAction().showToast({ message: `已收藏 ${items.length} 项` });
    this.exitSelecting();
  }

  private isFavorite(item: MediaItem): boolean {
    return AppContext.favorites.has(item.sourceId, item.path);
  }

  private canShare(item: MediaItem): boolean {
    const source = AppContext.sourceStore.get(item.sourceId);
    return source !== undefined && source.type === 'local' && source.localRootUri !== undefined;
  }

  private sourceLabelFor(item: MediaItem): string {
    const source = AppContext.sourceStore.get(item.sourceId);
    return source === undefined ? '' : source.label;
  }

  private confirmRename(name: string): Promise<void> {
    const item = this.renameItem;
    if (item === undefined) {
      return Promise.reject(new Error('没有选中文件'));
    }
    return this.renameItemTo(item, name);
  }

  private copyInfoPath(): void {
    const item = this.infoItem;
    if (item !== undefined) {
      this.copyPath(item);
    }
  }

  private bitrateText(): string {
    const item = this.infoItem;
    if (item === undefined) {
      return '';
    }
    const duration = item.durationMs ?? 0;
    if (duration <= 0) {
      return '';
    }
    const bps = item.size * 8 / (duration / 1000);
    return `${(bps / 1000000).toFixed(1)} Mbps`;
  }

  private async openVideo(item: MediaItem): Promise<void> {
    const source = AppContext.sourceStore.get(item.sourceId);
    if (source === undefined) {
      throw new Error('来源不存在');
    }
    const mediaSource = await this.ensureSource(source);
    if (!item.playable) {
      const decision = await AppContext.compat.check(mediaSource, item);
      if (decision.verdict === 'blocked' || decision.verdict === 'unknown') {
        await this.getUIContext().getPromptAction().showDialog({
          title: '无法播放',
          message: decision.reason,
          buttons: [{ text: '知道了', color: '#666666' }]
        });
        return;
      }
      if (decision.verdict === 'warning') {
        this.getUIContext().getPromptAction().showToast({ message: decision.reason });
      }
    }
    const queue: QueueItem[] = [];
    let start = 0;
    let found = false;
    for (const entry of this.display) {
      if (entry.isDir || !FileType.isPlayable(entry.name)) {
        continue;
      }
      if (entry.path === item.path && entry.sourceId === item.sourceId) {
        start = queue.length;
        found = true;
      }
      queue.push({
        sourceId: entry.sourceId,
        path: entry.path,
        name: entry.name,
        size: entry.size
      });
    }
    if (found && queue.length > 1) {
      AppContext.queue.set(queue, start);
    } else {
      AppContext.queue.clear();
    }
    const params: PlayerParams = { sourceId: item.sourceId, path: item.path };
    this.pathStack.pushPath({ name: Routes.PLAYER, param: params });
  }

  build() {
    NavDestination() {
      Stack() {
        Column() {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Circle }) {
            Image($r('app.media.ic_back')).width(20).height(20)
              .fillColor(this.colors().textPrimary)
          }
          .width(Control.Primary).height(Control.Primary)
          .backgroundColor(this.colors().surfaceAlt)
          .onClick(() => this.pathStack.pop())
          if (this.selecting) {
            Text(`已选 ${this.selected.length} 项`)
              .fontSize(Type.Title).layoutWeight(1).maxLines(1)
            Button('全选').fontSize(Type.Body).height(Control.Chip)
              .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
              .onClick(() => this.selectAll())
            Button('取消').fontSize(Type.Body).height(Control.Chip)
              .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
              .onClick(() => this.exitSelecting())
          } else {
            Text(this.params.path === '' ? '根目录' : this.params.path)
              .fontSize(Type.Title).fontColor(this.colors().textPrimary).layoutWeight(1).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Button(`排序：${this.sortLabel()}`)
              .fontSize(Type.Body).height(Control.Chip)
              .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
              .bindMenu([
                {
                  value: '名称',
                  action: () => {
                    this.sortMode = 'name';
                    AppContext.settings.setBrowseSortMode('name');
                    AppContext.settings.save();
                    this.rebuildDisplay();
                  }
                },
                {
                  value: '修改时间',
                  action: () => {
                    this.sortMode = 'mtime';
                    AppContext.settings.setBrowseSortMode('mtime');
                    AppContext.settings.save();
                    this.rebuildDisplay();
                  }
                },
                {
                  value: '大小',
                  action: () => {
                    this.sortMode = 'size';
                    AppContext.settings.setBrowseSortMode('size');
                    AppContext.settings.save();
                    this.rebuildDisplay();
                  }
                }
              ])
            Button(this.onlyPlayable ? '仅可播 ✓' : '仅可播')
              .fontSize(Type.Body).height(Control.Chip)
              .backgroundColor(this.colors().surfaceAlt)
              .fontColor(this.onlyPlayable ? this.colors().accentText : this.colors().textPrimary)
              .onClick(() => {
                this.onlyPlayable = !this.onlyPlayable;
                AppContext.settings.setBrowseOnlyPlayable(this.onlyPlayable);
                AppContext.settings.save();
                this.rebuildDisplay();
              })
            Button(this.grid ? '列表' : '网格')
              .fontSize(Type.Body).height(Control.Chip)
              .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
              .onClick(() => {
                this.grid = !this.grid;
                AppContext.settings.setBrowseGridView(this.grid);
                AppContext.settings.save();
              })
            Button('搜索').fontSize(Type.Body).height(Control.Chip)
              .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
              .onClick(() => this.searchOpen = !this.searchOpen)
            Button('多选').fontSize(Type.Body).height(Control.Chip)
              .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
              .onClick(() => this.selecting = true)
          }
        }.width('100%').padding(12)

        Row({ space: 10 }) {
          Text(`${this.dirCount()} 个文件夹`).fontSize(Type.Meta)
            .fontColor(this.colors().textSecondary)
          Text(`${this.display.length - this.dirCount()} 个视频`).fontSize(Type.Meta)
            .fontColor(this.colors().textSecondary)
          Blank()
        }.width('100%').padding({ left: 16, right: 16, bottom: 6 })

        if (this.searchOpen) {
          Row({ space: 8 }) {
            TextInput({ text: this.localQuery, placeholder: '在当前文件夹搜索' })
              .layoutWeight(1)
              .onChange((value: string) => {
                this.localQuery = value;
                this.rebuildDisplay();
              })
            Button('关闭').onClick(() => {
              this.searchOpen = false;
              this.localQuery = '';
              this.rebuildDisplay();
            })
          }
          .width('100%')
          .padding({ left: 12, right: 12, bottom: 8 })
        }

        Refresh({ refreshing: $$this.refreshing }) {
          if (this.loading) {
            LoadingProgress().width(48).height(48).margin({ top: 40 })
          } else if (this.error !== '') {
            Column({ space: 12 }) {
              Text(this.error).fontColor(this.colors().danger)
              Row({ space: 12 }) {
                Button('重试').onClick(() => {
                  this.refresh(true).catch((err: Error) => {
                    console.warn(`刷新失败: ${err.message}`);
                  });
                })
                Button('更新凭据').onClick(() => {
                  this.pathStack.pushPath({
                    name: Routes.SETTINGS,
                    param: this.params.sourceId
                  });
                })
              }
            }.padding(24)
          } else if (this.display.length === 0) {
            EmptyState({ title: '空文件夹', hint: '这里还没有视频文件' })
          } else if (this.grid) {
            Grid() {
              ForEach(this.display, (item: MediaItem) => {
                GridItem() {
                  VideoCard({
                    item: item,
                    thumbUri: '',
                    isNew: this.isNewPath(item),
                    source: this.source,
                    selectable: this.selecting,
                    selected: this.isSelected(item),
                    progressRatio: this.progressRatioOf(item),
                    progressLabel: this.progressLabelOf(item),
                    onOpen: () => this.open(item),
                    onLongPress: () => this.openActions(item)
                  })
                }
              }, (item: MediaItem) =>
                `${item.path}|${this.isNewPath(item) ? 1 : 0}|${this.isDark ? 1 : 0}`)
            }
            .columnsTemplate(this.columns())
            .columnsGap(8).rowsGap(8).padding(8).layoutWeight(1)
          } else {
            Grid() {
              ForEach(this.display, (item: MediaItem) => {
                GridItem() {
                  BrowseListRow({
                    item: item,
                    isNew: this.isNewPath(item),
                    selectable: this.selecting,
                    selected: this.isSelected(item),
                    progressRatio: this.progressRatioOf(item),
                    progressLabel: this.progressLabelOf(item),
                    source: this.source,
                    onOpen: () => this.open(item),
                    onLongPress: () => this.openActions(item)
                  })
                }
              }, (item: MediaItem) =>
                `${item.path}|${this.isNewPath(item) ? 1 : 0}|${this.isDark ? 1 : 0}`)
            }
            .columnsTemplate(this.listColumns())
            .columnsGap(8).rowsGap(8).padding(8).layoutWeight(1)
          }
        }
        .layoutWeight(1)
        .onRefreshing(() => {
          this.refresh(false).catch((err: Error) => {
            console.warn(`刷新失败: ${err.message}`);
          });
        })

        if (this.selecting) {
          Row({ space: 10 }) {
            Button('全选').layoutWeight(1).onClick(() => this.selectAll())
            Button('收藏').layoutWeight(1).onClick(() => this.favoriteSelected())
            Button('删除').layoutWeight(1).backgroundColor(this.colors().danger)
              .onClick(() => this.deleteSelected())
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .backgroundColor(this.colors().surface)
        }
      }.width('100%').height('100%').backgroundColor(this.colors().background)

      if (this.actionsItem !== undefined) {
        Stack() {
          Column()
            .width('100%').height('100%').backgroundColor('#66000000')
            .onClick(() => this.actionsItem = undefined)
          FileActionsSheet({
            item: this.actionsItem,
            isFavorite: this.isFavorite(this.actionsItem),
            canWrite: true,
            canShare: this.canShare(this.actionsItem),
            onPlay: () => {
              const item = this.actionsItem;
              this.actionsItem = undefined;
              if (item !== undefined) {
                this.open(item);
              }
            },
            onInfo: () => {
              const item = this.actionsItem;
              if (item !== undefined) {
                this.openInfo(item).catch((err: Error) => {
                  console.warn(`打开信息失败: ${err.message}`);
                });
              }
            },
            onRename: () => {
              this.renameItem = this.actionsItem;
              this.renameVisible = true;
              this.actionsItem = undefined;
            },
            onDelete: () => {
              const item = this.actionsItem;
              if (item !== undefined) {
                this.deleteItems([item]).catch((err: Error) => {
                  console.warn(`删除失败: ${err.message}`);
                });
              }
            },
            onSetCover: () => {
              const item = this.actionsItem;
              if (item !== undefined) {
                this.setCover(item);
              }
            },
            onToggleFavorite: () => {
              const item = this.actionsItem;
              if (item !== undefined) {
                this.toggleFavorite(item);
              }
            },
            onEnqueue: () => {
              const item = this.actionsItem;
              if (item !== undefined) {
                this.enqueue(item);
              }
            },
            onCopyPath: () => {
              const item = this.actionsItem;
              if (item !== undefined) {
                this.copyPath(item);
              }
            },
            onShare: () => {
              const item = this.actionsItem;
              if (item !== undefined) {
                this.shareItem(item).catch((err: Error) => {
                  console.warn(`分享失败: ${err.message}`);
                });
              }
            },
            onClose: () => this.actionsItem = undefined
          })
        }.width('100%').height('100%').alignContent(Alignment.Center)
      }

      if (this.renameVisible && this.renameItem !== undefined) {
        Stack() {
          Column()
            .width('100%').height('100%').backgroundColor('#66000000')
            .onClick(() => {
              this.renameVisible = false;
              this.renameItem = undefined;
            })
          RenameDialog({
            show: $renameVisible,
            currentName: this.renameItem.name,
            onConfirm: (name: string) => this.confirmRename(name),
            onCancel: () => {
              this.renameVisible = false;
              this.renameItem = undefined;
            }
          })
        }.width('100%').height('100%').alignContent(Alignment.Center)
      }

      if (this.infoItem !== undefined) {
        Stack() {
          Column()
            .width('100%').height('100%').backgroundColor('#66000000')
            .onClick(() => this.infoItem = undefined)
          MediaInfoSheet({
            title: this.infoItem.name,
            sourceLabel: this.sourceLabelFor(this.infoItem),
            path: this.infoItem.path,
            fileSize: this.infoItem.size,
            durationMs: this.infoItem.durationMs ?? 0,
            videoWidth: this.infoWidth,
            videoHeight: this.infoHeight,
            container: this.infoContainer,
            videoCodec: this.infoVideoCodec,
            audioCodec: this.infoAudioCodec,
            bitrate: this.bitrateText(),
            onCopyPath: () => this.copyInfoPath(),
            onClose: () => this.infoItem = undefined
          })
        }.width('100%').height('100%').alignContent(Alignment.Center)
      }
      }.width('100%').height('100%')
    }.hideTitleBar(true)
  }
}
