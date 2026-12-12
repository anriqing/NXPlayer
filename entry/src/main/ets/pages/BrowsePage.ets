import { Source, MediaItem } from '../model/Types';
import { AppContext } from '../common/AppContext';
import { Routes, BrowseParams, PlayerParams } from '../common/NavigationRoutes';
import { MediaSourceFactory } from '../service/media/MediaSourceFactory';
import { MediaSource } from '../service/media/MediaSource';
import { SmbClientFactory } from '../service/smb/SmbClientFactory';
import { SmbCredential } from '../service/smb/SmbClient';
import { isEntryNew } from '../service/library/RecentAddedIndex';
import { VideoCard } from '../components/VideoCard';
import { EmptyState } from '../components/EmptyState';
import { SortMode, filterMediaItems, sortMediaItems } from '../utils/MediaSort';
import { QueueItem } from '../service/play/PlaybackQueue';
import { FileType } from '../utils/FileType';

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
  @StorageProp('windowWidthVp') windowWidth: number = 360;

  private source: MediaSource | undefined = undefined;

  async aboutToAppear(): Promise<void> {
    await this.reload();
  }

  // 1 column below 600vp, 2 through 840vp, 3 through 1200vp, 5 above (tablets
  // and desktop-sized windows get a denser grid; phones stay 1–2 columns).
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
    return '1fr 1fr 1fr 1fr 1fr';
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
      this.rebuildDisplay();
      this.loadNewPaths(source);
      this.clearSourceError();
    } catch (e) {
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
    this.display = sortMediaItems(filterMediaItems(this.items, this.onlyPlayable), this.sortMode);
  }

  private sortLabel(): string {
    if (this.sortMode === 'mtime') {
      return '时间';
    }
    return this.sortMode === 'size' ? '大小' : '名称';
  }

  private open(item: MediaItem): void {
    if (item.isDir) {
      const params: BrowseParams = { sourceId: item.sourceId, path: item.path };
      this.pathStack.pushPath({ name: Routes.BROWSE, param: params });
      return;
    }
    this.openVideo(item).catch((err: Error) => {
      this.getUIContext().getPromptAction().showToast({ message: `无法打开：${err.message}` });
    });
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
      Column() {
        Row({ space: 8 }) {
          Button('←').onClick(() => this.pathStack.pop())
          Text(this.params.path === '' ? '根目录' : this.params.path)
            .fontSize(16).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Button(`排序：${this.sortLabel()}`)
            .fontSize(12)
            .bindMenu([
              { value: '名称', action: () => { this.sortMode = 'name'; this.rebuildDisplay(); } },
              { value: '修改时间', action: () => { this.sortMode = 'mtime'; this.rebuildDisplay(); } },
              { value: '大小', action: () => { this.sortMode = 'size'; this.rebuildDisplay(); } }
            ])
          Button(this.onlyPlayable ? '仅可播 ✓' : '仅可播')
            .fontSize(12)
            .onClick(() => {
              this.onlyPlayable = !this.onlyPlayable;
              this.rebuildDisplay();
            })
          Button(this.grid ? '列表' : '网格').onClick(() => this.grid = !this.grid)
        }.width('100%').padding(12)

        Refresh({ refreshing: $$this.refreshing }) {
          if (this.loading) {
            LoadingProgress().width(48).height(48).margin({ top: 40 })
          } else if (this.error !== '') {
            Column({ space: 12 }) {
              Text(this.error).fontColor('#c33')
              Button('重试').onClick(() => {
                this.refresh(true).catch((err: Error) => {
                  console.warn(`刷新失败: ${err.message}`);
                });
              })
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
                    onOpen: () => this.open(item)
                  })
                }
              }, (item: MediaItem) => `${item.path}|${this.isNewPath(item) ? 1 : 0}`)
            }
            .columnsTemplate(this.columns())
            .columnsGap(8).rowsGap(8).padding(8).layoutWeight(1)
          } else {
            List({ space: 8 }) {
              ForEach(this.display, (item: MediaItem) => {
                ListItem() {
                  Row({ space: 10 }) {
                    Text(item.isDir ? '📁' : '🎬').fontSize(22)
                    Column({ space: 2 }) {
                      Row({ space: 6 }) {
                        Text(item.name).fontSize(15).maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                        if (this.isNewPath(item)) {
                          Text('NEW').fontSize(9).fontColor(Color.White).backgroundColor('#2a7')
                            .padding({ left: 4, right: 4, top: 1, bottom: 1 }).borderRadius(3)
                        }
                      }.width('100%')
                      Text(item.isDir ? '文件夹' : `${(item.size / 1048576).toFixed(0)} MB`)
                        .fontSize(11).fontColor('#888')
                    }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                    if (!item.isDir && !item.playable) {
                      Text('不支持').fontSize(10).fontColor(Color.White).backgroundColor('#c33')
                        .padding({ left: 4, right: 4 }).borderRadius(3)
                    }
                  }.padding(10)
                }.onClick(() => this.open(item))
              }, (item: MediaItem) => `${item.path}|${this.isNewPath(item) ? 1 : 0}`)
            }.layoutWeight(1).padding({ left: 12, right: 12 })
          }
        }
        .layoutWeight(1)
        .onRefreshing(() => {
          this.refresh(false).catch((err: Error) => {
            console.warn(`刷新失败: ${err.message}`);
          });
        })
      }.width('100%').height('100%')
    }.hideTitleBar(true)
  }
}
