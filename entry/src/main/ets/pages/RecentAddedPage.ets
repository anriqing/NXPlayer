import { Source, RecentEntry, MediaItem } from '../model/Types';
import { AppContext } from '../common/AppContext';
import { Routes, PlayerParams } from '../common/NavigationRoutes';
import { RecentIndexStore } from '../service/library/RecentIndexStore';
import { mergeEntries, MergeInput, isEntryNew, visibleEntries, groupEntries } from '../service/library/RecentAddedIndex';
import { scanAll, ScanSource, ScanToken } from '../service/library/RecentAddedScanner';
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
import { QueueItem } from '../service/play/PlaybackQueue';
import { Limits, Paths } from '../common/Constants';

// ArkTS forbids structural typing, so MediaSource cannot be passed to scanAll's
// ScanSource parameter directly; this nominal adapter bridges the two.
class MediaScanSource implements ScanSource {
  private source: MediaSource;

  constructor(source: MediaSource) {
    this.source = source;
  }

  list(path: string): Promise<MediaItem[]> {
    return this.source.list(path);
  }
}

// A source whose baseline scan keeps timing out would otherwise run a full
// (up to 180s) scan every time the page opens; retry it at most this often.
const PARTIAL_RETRY_MS: number = 120000;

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
  @State scanning: boolean = false;
  @State scannedCount: number = 0;
  @State partial: boolean = false;
  @State scanFailed: boolean = false;
  // Long-press action sheet + cover picker share the same selected entry.
  @State selected: RecentEntry | undefined = undefined;
  @State detailsVisible: boolean = false;
  @State detailsCompat: string = '';
  @State showCoverPicker: boolean = false;
  @State pickerSource: MediaSource | undefined = undefined;
  @StorageProp('windowWidthVp') windowWidth: number = 360;
  private token: ScanToken = new ScanToken();
  // Every scan() gets a generation; only the newest one may clear `scanning`
  // or reload the cache, so a cancelled run cannot clobber a newer one.
  private scanGen: number = 0;
  private indexStore: RecentIndexStore = new RecentIndexStore('');
  private mediaSources: Map<string, MediaSource> = new Map();
  // Sources whose on-disk index was corrupt; the next scan must be a full
  // baseline rebuild (never an incremental merge over an empty index).
  private rebuildNeeded: Set<string> = new Set();

  aboutToAppear(): void {
    this.sources = AppContext.sourceStore.list().filter((s) => s.enabled);
    const files = AppContext.ctx?.filesDir ?? '';
    this.indexStore = new RecentIndexStore(`${files}/${Paths.RECENT_DIR}`);
    this.reloadCache();
    this.scan(false);
    this.preloadSources().catch((err: Error) => {
      console.warn(`预加载来源失败: ${err.message}`);
    });
  }

  aboutToDisappear(): void {
    this.token.cancel();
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
  }

  // A corrupt index was backed up by the store. Reset the source's baseline so
  // the next scan rebuilds it from a full listing instead of marking every
  // cached entry new or missing.
  private scheduleRebuild(sourceId: string): void {
    this.rebuildNeeded.add(sourceId);
    const stored = AppContext.sourceStore.get(sourceId);
    if (stored !== undefined) {
      stored.baselineDone = false;
      stored.baselineAt = undefined;
      AppContext.sourceStore.update(stored);
    }
  }

  private async scan(full: boolean): Promise<void> {
    this.token.cancel();
    this.token = new ScanToken();
    const token = this.token;
    const gen = ++this.scanGen;
    this.scanning = true;
    this.partial = false;
    this.scanFailed = false;
    this.scannedCount = 0;
    try {
      for (const source of this.visibleSources()) {
        if (gen !== this.scanGen || token.cancelled) {
          return;
        }
        // A source with a corrupt index must never be skipped: it needs a full
        // baseline rebuild regardless of the retry/incremental windows.
        const forced = this.rebuildNeeded.has(source.id);
        const current = AppContext.sourceStore.get(source.id) ?? source;
        const recentlyTriedPartial = !full && !forced && !current.baselineDone &&
          current.lastScanAt > 0 && Date.now() - current.lastScanAt < PARTIAL_RETRY_MS;
        const skip = !forced && (recentlyTriedPartial || (!full && current.baselineDone &&
          Date.now() - current.lastScanAt < Limits.INCREMENTAL_MIN_INTERVAL_MS));
        if (skip) {
          continue;
        }
        const base = this.scannedCount;
        const rebuilt = await this.scanOne(source, token, (count: number) => {
          this.scannedCount = base + count;
        });
        // Keep the forced flag on failure so the next scan retries the baseline.
        if (forced && rebuilt) {
          this.rebuildNeeded.delete(source.id);
        }
      }
    } catch (e) {
      console.error(`RecentAddedPage: scan failed: ${e}`);
    } finally {
      if (gen === this.scanGen) {
        this.scanning = false;
        this.reloadCache();
      }
    }
  }

  private async scanOne(source: Source, token: ScanToken, onProgress: (count: number) => void): Promise<boolean> {
    const credential = await AppContext.credentials.get(source.id);
    let cred: SmbCredential;
    if (credential === undefined) {
      cred = { user: '', password: '', domain: '' };
    } else {
      cred = credential;
    }
    let mediaSource: MediaSource;
    try {
      mediaSource = await MediaSourceFactory.create(source, AppContext.httpServer, cred);
    } catch (e) {
      return false;
    }
    if (token.cancelled) {
      return false;
    }
    this.mediaSources.set(source.id, mediaSource);
    // Read the current stored source: a corrupt index may have just reset its
    // baseline flags, and this page's `source` snapshot would still say done.
    const current = AppContext.sourceStore.get(source.id);
    const baselineMode = current === undefined ? !source.baselineDone : !current.baselineDone;
    // Capture the start time before scanning so merged entries get
    // firstSeen = scanStart, then set baselineAt strictly after it below.
    const scanStart = Date.now();
    const result = await scanAll(new MediaScanSource(mediaSource), token, onProgress);
    if (token.cancelled) {
      return false;
    }
    if (result.failed === true) {
      // The root listing failed, so nothing was learned about the tree. Keep
      // the cached index and the source's scan/baseline fields untouched; a
      // later retry must start from the same state.
      this.scanFailed = true;
      return false;
    }
    // Truncation or timeout means the tree was not fully visited; the merge
    // must not mark unseen entries missing, and the source must not be marked
    // baseline-complete (it will be retried on the next entry).
    const partial = result.truncated || result.timedOut === true;
    if (partial) {
      this.partial = true;
    }
    const now = Date.now();
    const input: MergeInput = {
      sourceId: source.id,
      items: result.entries,
      scanStart: scanStart,
      baselineMode: baselineMode,
      partial: partial
    };
    const merged = mergeEntries(this.indexStore.load(source.id).entries, input, now);
    this.indexStore.save(source.id, merged);
    const target = current === undefined ? source : current;
    // lastScanAt advances even for partial scans so a chronically timing-out
    // source is not rescanned on every page appearance.
    target.lastScanAt = now;
    if (!partial && baselineMode) {
      target.baselineDone = true;
      // Must be > scanStart or every baseline entry would count as NEW.
      target.baselineAt = Math.max(now, scanStart + 1);
    }
    AppContext.sourceStore.update(target);
    return true;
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
    return `${entry.key}|${ready}`;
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
    this.entries = this.entries.slice();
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

  // Card width by breakpoint: 1 per row on phones, 2 on small tablets, 3 on
  // large tablets/landscape, 5 above 1200vp. A wrapping Flex is used instead of
  // a Grid because the sections already live inside a scrolling List; a nested
  // Grid would claim its own scrolling and collapse to an ambiguous height.
  private recentItemWidth(): string {
    if (this.windowWidth < 600) {
      return '100%';
    }
    if (this.windowWidth < 840) {
      return '50%';
    }
    if (this.windowWidth <= 1200) {
      return '33.3%';
    }
    return '20%';
  }

  // Group headers stay outside the wrapping row so they span the full width.
  @Builder
  groupContent(title: string, group: RecentEntry[]) {
    if (group.length > 0) {
      RecentGroupHeader({ title: title })
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
        ForEach(group, (entry: RecentEntry) => {
          Column() {
            VideoCard({
              item: this.toItem(entry),
              thumbUri: '',
              isNew: this.isNewEntry(entry),
              source: this.mediaSources.get(entry.sourceId),
              onOpen: () => this.open(entry)
            })
              .gesture(LongPressGesture().onAction(() => {
                this.selected = entry;
                this.detailsVisible = true;
                this.detailsCompat = '';
                this.loadCompat(entry).catch((err: Error) => {
                  console.warn(`兼容性检测失败: ${err.message}`);
                });
              }))
          }
          .width(this.recentItemWidth())
          .padding(6)
          .opacity(entry.missing === true ? 0.35 : 1)
        }, (entry: RecentEntry) => this.cardKey(entry))
      }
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
          Button('←').onClick(() => this.pathStack.pop())
          Select(this.filterOptions())
            .selected(this.filterSourceId === '' ? 0 : this.sources.findIndex((s) => s.id === this.filterSourceId) + 1)
            .value(this.filterSourceId === '' ? '全部来源' : (this.sources.find((s) => s.id === this.filterSourceId)?.label ?? ''))
            .onSelect((index: number) => {
              this.filterSourceId = index === 0 ? '' : this.sources[index - 1].id;
              this.reloadCache();
            })
          if (this.partial) {
            Text('扫描未完成').fontSize(12).fontColor('#c80')
          }
          if (this.scanFailed) {
            Text('扫描失败，请重试').fontSize(12).fontColor('#c33')
          }
          Blank()
          if (this.scanning) {
            Text(`扫描中 ${this.scannedCount}`).fontSize(12).fontColor('#888')
          }
          Button('刷新').onClick(() => this.scan(true))
        }
        .width('100%')
        .padding(12)

        Refresh({ refreshing: $$this.scanning }) {
          if (this.entries.length === 0) {
            EmptyState({ title: this.scanning ? '正在扫描…' : '暂无新文件', hint: this.emptyHint() })
          } else {
            List({ space: 4 }) {
              ListItem() {
                Column() {
                  this.groupContent('今天', this.groupedEntries().get(TimeGroup.TODAY) ?? [])
                  this.groupContent('昨天', this.groupedEntries().get(TimeGroup.YESTERDAY) ?? [])
                  this.groupContent('本周', this.groupedEntries().get(TimeGroup.THIS_WEEK) ?? [])
                  this.groupContent('更早', this.groupedEntries().get(TimeGroup.EARLIER) ?? [])
                }
                .width('100%')
              }
            }
            .layoutWeight(1)
            .width('100%')
          }
        }
        .onRefreshing(() => {
          this.scan(true);
        })
        .layoutWeight(1)
        }
        .width('100%')
        .height('100%')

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
              onPlay: () => {
                const entry = this.selected;
                this.detailsVisible = false;
                if (entry !== undefined) {
                  this.open(entry);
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
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
  }

  private groupedEntries(): Map<TimeGroup, RecentEntry[]> {
    return groupEntries(this.entries, Date.now());
  }
}
