import { Source, RecentEntry, MediaItem } from '../model/Types';
import { AppContext } from '../common/AppContext';
import { Routes, PlayerParams } from '../common/NavigationRoutes';
import { RecentIndexStore } from '../service/library/RecentIndexStore';
import { isEntryNew, visibleEntries, groupEntries } from '../service/library/RecentAddedIndex';
import { MediaSourceFactory } from '../service/media/MediaSourceFactory';
import { MediaSource } from '../service/media/MediaSource';
import { SmbCredential } from '../service/smb/SmbClient';
import { TimeGroup } from '../utils/TimeFormat';
import { FileType } from '../utils/FileType';
import { VideoCard } from '../components/VideoCard';
import { RecentGroupHeader } from '../components/RecentGroupHeader';
import { EmptyState } from '../components/EmptyState';
import { DetailsSheet } from '../components/DetailsSheet';
import { CoverPickerDialog } from '../components/CoverPickerDialog';
import { MediaInfoSheet } from '../components/MediaInfoSheet';
import { QueueItem } from '../service/play/PlaybackQueue';
import { Paths } from '../common/Constants';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';
import { Type, Control } from '../common/Typography';
import { pasteboard } from '@kit.BasicServicesKit';

interface RecentRow {
  key: string;
  header: boolean;
  title: string;
  entries: RecentEntry[];
}

// LazyForEach data source for the flattened group/row layout. Only visible rows
// create VideoCards, so a 3000+ entry library no longer builds thousands of
// cards (and thumbnail requests) during the page transition.
class RecentRowSource implements IDataSource {
  private rows: RecentRow[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.rows.length;
  }

  getData(index: number): RecentRow {
    return this.rows[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index = this.listeners.indexOf(listener);
    if (index >= 0) {
      this.listeners.splice(index, 1);
    }
  }

  setRows(rows: RecentRow[]): void {
    this.rows = rows;
    for (const listener of this.listeners) {
      listener.onDataReloaded();
    }
  }
}

// Cross-source "recently added" list. Entries are served from the per-source
// indexes on disk first (works offline), then a background scan refreshes them.
// Baseline scans mark nothing NEW; incremental scans mark files first seen at or
// after the source's baselineAt as NEW.
@Component
export struct RecentAddedPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State sources: Source[] = [];
  @State filterSourceId: string = '';
  @State entries: RecentEntry[] = [];
  @StorageProp('scanRunning') scanning: boolean = false;
  @StorageProp('scanCount') scannedCount: number = 0;
  @StorageProp('scanLabel') scanLabel: string = '';
  @StorageProp('scanPartial') partial: boolean = false;
  @StorageProp('scanFailed') scanFailed: boolean = false;
  @StorageProp('scanDoneToken') @Watch('onScanDone') scanDoneToken: number = 0;
  @StorageProp('isDark') isDark: boolean = false;
  @State refreshing: boolean = false;

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }
  // Long-press action sheet + cover picker share the same selected entry.
  @State selected: RecentEntry | undefined = undefined;
  @State detailsVisible: boolean = false;
  @State detailsCompat: string = '';
  @State showCoverPicker: boolean = false;
  @State pickerSource: MediaSource | undefined = undefined;
  @State infoVisible: boolean = false;
  @State infoEntry: RecentEntry | undefined = undefined;
  @State infoContainer: string = '';
  @State infoVideoCodec: string = '';
  @State infoAudioCodec: string = '';
  @State infoWidth: number = 0;
  @State infoHeight: number = 0;
  @State infoBitrate: string = '';
  @StorageProp('windowWidthVp') @Watch('onWidthChange') windowWidth: number = 360;
  private indexStore: RecentIndexStore = new RecentIndexStore('');
  private mediaSources: Map<string, MediaSource> = new Map();
  private rowSource: RecentRowSource = new RecentRowSource();
  private dataVersion: number = 0;

  aboutToAppear(): void {
    this.sources = AppContext.sourceStore.list().filter((s) => s.enabled);
    const files = AppContext.ctx?.filesDir ?? '';
    this.indexStore = new RecentIndexStore(`${files}/${Paths.RECENT_DIR}`);
    this.reloadCache();
    AppContext.scan.ensureScanned(false);
    this.preloadSources().catch((err: Error) => {
      console.warn(`预加载来源失败: ${err.message}`);
    });
  }

  onScanDone(): void {
    this.reloadCache();
  }

  onWidthChange(): void {
    this.rebuildRows();
  }

  private visibleSources(): Source[] {
    if (this.filterSourceId === '') {
      return this.sources;
    }
    return this.sources.filter((s) => s.id === this.filterSourceId);
  }

  private reloadCache(): void {
    const all: RecentEntry[] = [];
    for (const source of this.visibleSources()) {
      const loaded = this.indexStore.load(source.id);
      if (loaded.corrupted) {
        this.scheduleRebuild(source.id);
      }
      all.push(...loaded.entries);
    }
    const visible = visibleEntries(all, undefined, Date.now(), 0);
    visible.sort((a, b) => (b.modified ?? b.firstSeen) - (a.modified ?? a.firstSeen));
    this.entries = visible;
    this.dataVersion += 1;
    this.rebuildRows();
  }

  private columns(): number {
    if (this.windowWidth < 600) {
      return 1;
    }
    if (this.windowWidth < 840) {
      return 2;
    }
    if (this.windowWidth <= 1200) {
      return 3;
    }
    return 5;
  }

  private rebuildRows(): void {
    const groupTitles: string[] = ['今天', '昨天', '本周', '更早'];
    const groups = groupEntries(this.entries, Date.now());
    const groupKeys: TimeGroup[] = [TimeGroup.TODAY, TimeGroup.YESTERDAY,
      TimeGroup.THIS_WEEK, TimeGroup.EARLIER];
    const columns = this.columns();
    const rows: RecentRow[] = [];
    for (let g = 0; g < groupKeys.length; g++) {
      const group = groups.get(groupKeys[g]) ?? [];
      if (group.length === 0) {
        continue;
      }
      const title = groupTitles[g];
      rows.push({
        key: `h|${this.dataVersion}|${columns}|${title}|${group.length}|${group[0].key}`,
        header: true,
        title: title,
        entries: []
      });
      for (let i = 0; i < group.length; i += columns) {
        const slice = group.slice(i, i + columns);
        rows.push({
          key: `r|${this.dataVersion}|${columns}|${title}|${i}|${slice[0].key}`,
          header: false,
          title: '',
          entries: slice
        });
      }
    }
    this.rowSource.setRows(rows);
  }

  // A corrupt index was backed up by the store. Reset the source's baseline so
  // the next scan rebuilds it from a full listing instead of marking every
  // cached entry new or missing.
  private scheduleRebuild(sourceId: string): void {
    const stored = AppContext.sourceStore.get(sourceId);
    if (stored !== undefined) {
      stored.baselineDone = false;
      stored.baselineAt = undefined;
      AppContext.sourceStore.update(stored);
    }
  }

  private refreshAll(): void {
    if (this.refreshing) {
      return;
    }
    this.refreshing = true;
    AppContext.scan.ensureScanned(true).finally(() => {
      this.refreshing = false;
    });
  }

  private open(entry: RecentEntry): void {
    this.openEntry(entry).catch((err: Error) => {
      this.getUIContext().getPromptAction().showToast({ message: `无法打开：${err.message}` });
    });
  }

  private async openEntry(entry: RecentEntry): Promise<void> {
    if (entry.missing === true) {
      return;
    }
    if (!FileType.isPlayable(entry.name)) {
      const mediaSource = await this.resolveSource(entry.sourceId);
      if (mediaSource === undefined) {
        throw new Error('来源不可用');
      }
      const decision = await AppContext.compat.check(mediaSource, this.toItem(entry));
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
    for (const candidate of this.entries) {
      if (candidate.missing === true || !FileType.isPlayable(candidate.name)) {
        continue;
      }
      if (candidate.key === entry.key) {
        start = queue.length;
        found = true;
      }
      queue.push({
        sourceId: candidate.sourceId,
        path: candidate.path,
        name: candidate.name,
        size: candidate.size
      });
    }
    if (found && queue.length > 1) {
      AppContext.queue.set(queue, start);
    } else {
      AppContext.queue.clear();
    }
    const params: PlayerParams = { sourceId: entry.sourceId, path: entry.path };
    this.pathStack.pushPath({ name: Routes.PLAYER, param: params });
  }

  private async loadCompat(entry: RecentEntry): Promise<void> {
    this.detailsCompat = '检测中…';
    const source = await this.resolveSource(entry.sourceId);
    if (source === undefined) {
      this.detailsCompat = '';
      return;
    }
    const decision = await AppContext.compat.check(source, this.toItem(entry));
    this.detailsCompat = AppContext.compat.describe(decision);
  }

  private isNewEntry(entry: RecentEntry): boolean {
    const source = AppContext.sourceStore.get(entry.sourceId);
    // Without a completed baseline there is no reference point, so nothing can
    // be "new"; in particular a partial baseline must never show NEW.
    if (source === undefined || source.baselineAt === undefined) {
      return false;
    }
    return isEntryNew(entry, source.baselineAt, Date.now());
  }

  // VideoCard resolves its MediaSource once in aboutToAppear, so a card created
  // before preloadSources() finished would never request a thumbnail. Folding
  // source readiness into the ForEach key recreates just those cards once their
  // source is available.
  private cardKey(entry: RecentEntry): string {
    const ready = this.mediaSources.get(entry.sourceId) === undefined ? '0' : '1';
    return `${entry.key}|${ready}|${this.isDark ? 1 : 0}`;
  }

  private async resolveSource(sourceId: string): Promise<MediaSource | undefined> {
    const cached = this.mediaSources.get(sourceId);
    if (cached !== undefined) {
      return cached;
    }
    const source = AppContext.sourceStore.get(sourceId);
    if (source === undefined) {
      return undefined;
    }
    const credential = await AppContext.credentials.get(source.id);
    const cred: SmbCredential = credential === undefined
      ? { user: '', password: '', domain: '' }
      : credential;
    try {
      const created = await MediaSourceFactory.create(source, AppContext.httpServer, cred);
      this.mediaSources.set(source.id, created);
      return created;
    } catch (e) {
      return undefined;
    }
  }

  // Resolves every enabled source so thumbnails and cover extraction work
  // without a scan. Reassigning entries mirrors the new readiness into the
  // ForEach keys (see cardKey).
  private async preloadSources(): Promise<void> {
    for (const source of this.sources) {
      await this.resolveSource(source.id);
    }
    this.dataVersion += 1;
    this.rebuildRows();
  }

  private async startPickCover(): Promise<void> {
    const entry = this.selected;
    this.detailsVisible = false;
    if (entry === undefined) {
      return;
    }
    const source = await this.resolveSource(entry.sourceId);
    if (source === undefined) {
      this.getUIContext().getPromptAction().showToast({ message: '来源不可用' });
      this.selected = undefined;
      return;
    }
    this.pickerSource = source;
    this.showCoverPicker = true;
  }

  private async applyCover(entry: RecentEntry, positionMs: number): Promise<void> {
    const mediaSource = await this.resolveSource(entry.sourceId);
    if (mediaSource === undefined) {
      this.getUIContext().getPromptAction().showToast({ message: '来源不可用' });
    } else {
      try {
        await AppContext.cover.setCover(entry.key, mediaSource, entry.path, positionMs);
        this.getUIContext().getPromptAction().showToast({ message: '已设为封面' });
        // Bump the token (VideoCard re-evaluates its cover path) and reload the
        // cached entries so the card recomputes from a fresh list render.
        AppStorage.setOrCreate('coverRefreshToken', Date.now());
        this.reloadCache();
      } catch (e) {
        console.warn(`设置封面失败: ${(e as Error).message}`);
        this.getUIContext().getPromptAction().showToast({ message: '取帧失败，请重试' });
      }
    }
    this.pickerSource = undefined;
    this.selected = undefined;
  }

  private hideEntry(entry: RecentEntry): void {
    const list = this.indexStore.load(entry.sourceId).entries;
    for (const e of list) {
      if (e.key === entry.key) {
        e.hidden = true;
      }
    }
    this.indexStore.save(entry.sourceId, list);
    this.reloadCache();
    this.selected = undefined;
  }

  private cancelPicker(): void {
    this.showCoverPicker = false;
    this.pickerSource = undefined;
    this.selected = undefined;
  }

  private restoreCover(entry: RecentEntry): void {
    const hadCover = AppContext.cover.get(entry.key) !== undefined;
    AppContext.cover.restoreDefault(entry.key);
    AppStorage.setOrCreate('coverRefreshToken', Date.now());
    this.reloadCache();
    if (hadCover) {
      this.getUIContext().getPromptAction().showToast({ message: '已恢复默认封面' });
    }
    this.selected = undefined;
  }

  private isFavoriteEntry(entry: RecentEntry): boolean {
    return AppContext.favorites.has(entry.sourceId, entry.path);
  }

  private toggleFavorite(entry: RecentEntry): void {
    const favorite = AppContext.favorites.toggle({
      sourceId: entry.sourceId,
      path: entry.path,
      name: entry.name,
      size: entry.size,
      addedAt: Date.now()
    });
    AppContext.favorites.save();
    AppStorage.setOrCreate('favoritesRefreshToken', Date.now());
    this.getUIContext().getPromptAction().showToast({
      message: favorite ? '已加入收藏' : '已取消收藏'
    });
  }

  private async openInfo(entry: RecentEntry): Promise<void> {
    const meta = AppContext.meta.get(entry.sourceId, entry.path, entry.size);
    this.infoEntry = entry;
    this.infoContainer = '';
    this.infoVideoCodec = '';
    this.infoAudioCodec = '';
    this.infoWidth = meta !== undefined && meta.width !== undefined ? meta.width : 0;
    this.infoHeight = meta !== undefined && meta.height !== undefined ? meta.height : 0;
    const duration = entry.durationMs ?? (meta === undefined ? 0 : meta.durationMs);
    this.infoBitrate = duration > 0 && entry.size > 0
      ? `${(entry.size * 8 / (duration / 1000) / 1000000).toFixed(1)} Mbps` : '';
    this.infoVisible = true;
    const source = await this.resolveSource(entry.sourceId);
    if (source === undefined) {
      return;
    }
    try {
      const decision = await AppContext.compat.check(source, this.toItem(entry));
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

  private copyInfoPath(): void {
    const entry = this.infoEntry;
    if (entry === undefined) {
      return;
    }
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, entry.path);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      this.getUIContext().getPromptAction().showToast({ message: '路径已复制' });
    }).catch((err: Error) => {
      this.getUIContext().getPromptAction().showToast({ message: '复制失败' });
    });
  }

  private sourceLabelFor(entry: RecentEntry): string {
    const source = AppContext.sourceStore.get(entry.sourceId);
    return source === undefined ? '' : source.label;
  }

  private toItem(entry: RecentEntry): MediaItem {
    return {
      sourceId: entry.sourceId,
      path: entry.path,
      name: entry.name,
      size: entry.size,
      isDir: false,
      mtime: entry.modified,
      durationMs: entry.durationMs,
      playable: FileType.isPlayable(entry.name)
    };
  }

  @Builder
  rowContent(row: RecentRow) {
    if (row.header) {
      RecentGroupHeader({ title: row.title })
    } else {
      Row() {
        ForEach(row.entries, (entry: RecentEntry) => {
          Column() {
            VideoCard({
              item: this.toItem(entry),
              thumbUri: '',
              isNew: this.isNewEntry(entry),
              source: this.mediaSources.get(entry.sourceId),
              onOpen: () => this.open(entry)
            })
              .priorityGesture(LongPressGesture().onAction(() => {
                this.selected = entry;
                this.detailsVisible = true;
                this.detailsCompat = '';
                this.loadCompat(entry).catch((err: Error) => {
                  console.warn(`兼容性检测失败: ${err.message}`);
                });
              }))
          }
          .width(`${100 / this.columns()}%`)
          .padding(6)
          .opacity(entry.missing === true ? 0.35 : 1)
        }, (entry: RecentEntry) => this.cardKey(entry))
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding({ left: 10, right: 10 })
    }
  }

  private filterOptions(): SelectOption[] {
    const options: SelectOption[] = [{ value: '全部来源' }];
    for (const source of this.sources) {
      options.push({ value: source.label });
    }
    return options;
  }

  private emptyHint(): string {
    if (this.sources.length === 0) {
      return '先在来源页添加本地文件夹或 SMB 共享';
    }
    return '添加来源或下拉刷新后，新视频会出现在这里';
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
          Select(this.filterOptions())
            .selected(this.filterSourceId === '' ? 0 : this.sources.findIndex((s) => s.id === this.filterSourceId) + 1)
            .value(this.filterSourceId === '' ? '全部来源' : (this.sources.find((s) => s.id === this.filterSourceId)?.label ?? ''))
            .onSelect((index: number) => {
              this.filterSourceId = index === 0 ? '' : this.sources[index - 1].id;
              this.reloadCache();
            })
          if (this.partial) {
            Text('扫描未完成').fontSize(Type.Meta).fontColor(this.colors().textSecondary)
          }
          if (this.scanFailed) {
            Text('扫描失败，请重试').fontSize(Type.Meta).fontColor(this.colors().danger)
          }
          Blank()
          if (this.scanning) {
            Text(`扫描中 ${this.scanLabel} ${this.scannedCount}`).fontSize(Type.Meta)
              .fontColor(this.colors().textSecondary)
          }
          Button('刷新').fontSize(Type.Body).height(Control.Chip)
            .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
            .onClick(() => this.refreshAll())
        }
        .width('100%')
        .padding(12)

        Refresh({ refreshing: $$this.refreshing }) {
          if (this.entries.length === 0) {
            EmptyState({ title: this.scanning ? '正在扫描…' : '暂无新文件', hint: this.emptyHint() })
          } else {
            List({ space: 4 }) {
              LazyForEach(this.rowSource, (row: RecentRow) => {
                ListItem() {
                  this.rowContent(row)
                }
              }, (row: RecentRow) => row.key)
            }
            .layoutWeight(1)
            .width('100%')
            .cachedCount(4)
          }
        }
        .onRefreshing(() => {
          if (!this.refreshing) {
            this.refreshing = true;
            AppContext.scan.ensureScanned(true).finally(() => {
              this.refreshing = false;
            });
          }
        })
        .layoutWeight(1)
        }
        .width('100%')
        .height('100%')
        .backgroundColor(this.colors().background)

        if (this.detailsVisible && this.selected !== undefined) {
          Stack() {
            // Full-screen scrim: eats taps so they cannot reach the list and
            // closes the sheet when tapped.
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor('#66000000')
              .onClick(() => {
                this.detailsVisible = false;
                this.selected = undefined;
                this.detailsCompat = '';
              })
            DetailsSheet({
              entry: this.selected,
              compatText: this.detailsCompat,
              isFavorite: this.isFavoriteEntry(this.selected),
              onPlay: () => {
                const entry = this.selected;
                this.detailsVisible = false;
                if (entry !== undefined) {
                  this.open(entry);
                }
              },
              onInfo: () => {
                const entry = this.selected;
                this.detailsVisible = false;
                if (entry !== undefined) {
                  this.openInfo(entry).catch((err: Error) => {
                    console.warn(`打开信息失败: ${err.message}`);
                  });
                }
              },
              onToggleFavorite: () => {
                const entry = this.selected;
                this.detailsVisible = false;
                if (entry !== undefined) {
                  this.toggleFavorite(entry);
                }
              },
              onPickCover: () => {
                this.startPickCover().catch((err: Error) => {
                  console.warn(`打开取封面弹窗失败: ${err.message}`);
                });
              },
              onRestore: () => {
                const entry = this.selected;
                this.detailsVisible = false;
                if (entry !== undefined) {
                  this.restoreCover(entry);
                }
              },
              onHide: () => {
                const entry = this.selected;
                this.detailsVisible = false;
                if (entry !== undefined) {
                  this.hideEntry(entry);
                }
              }
            })
          }
          .width('100%')
          .height('100%')
          .alignContent(Alignment.Center)
        }

        if (this.showCoverPicker && this.selected !== undefined) {
          Stack() {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor('#66000000')
              .onClick(() => this.cancelPicker())
            CoverPickerDialog({
              source: this.pickerSource,
              path: this.selected.path,
              durationMs: this.selected.durationMs ?? 0,
              onApplied: (ms: number) => {
                const entry = this.selected;
                this.showCoverPicker = false;
                if (entry !== undefined) {
                  this.applyCover(entry, ms).catch((err: Error) => {
                    console.warn(`设置封面失败: ${err.message}`);
                  });
                }
              },
              onCancel: () => this.cancelPicker()
            })
          }
          .width('100%')
          .height('100%')
          .alignContent(Alignment.Center)
        }

        if (this.infoVisible && this.infoEntry !== undefined) {
          Stack() {
            Column()
              .width('100%').height('100%').backgroundColor('#66000000')
              .onClick(() => {
                this.infoVisible = false;
                this.infoEntry = undefined;
              })
            MediaInfoSheet({
              title: this.infoEntry.name,
              sourceLabel: this.sourceLabelFor(this.infoEntry),
              path: this.infoEntry.path,
              fileSize: this.infoEntry.size,
              durationMs: this.infoEntry.durationMs ?? 0,
              videoWidth: this.infoWidth,
              videoHeight: this.infoHeight,
              container: this.infoContainer,
              videoCodec: this.infoVideoCodec,
              audioCodec: this.infoAudioCodec,
              bitrate: this.infoBitrate,
              onCopyPath: () => this.copyInfoPath(),
              onClose: () => {
                this.infoVisible = false;
                this.infoEntry = undefined;
              }
            })
          }
          .width('100%')
          .height('100%')
          .alignContent(Alignment.Center)
        }
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
  }

}
