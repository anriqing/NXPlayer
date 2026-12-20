import { Source, SmbServer, HistoryEntry, RecentEntry } from '../model/Types';
import { AppContext } from '../common/AppContext';
import { Routes, BrowseParams, PlayerParams } from '../common/NavigationRoutes';
import { SourceEditDialog } from '../components/SourceEditDialog';
import { EmptyState } from '../components/EmptyState';
import { ContinueCard } from '../components/ContinueCard';
import { RecentMiniCard } from '../components/RecentMiniCard';
import { SmbProbe } from '../service/smb/SmbProbe';
import { sha1Hex } from '../utils/Hash';
import { QueueItem } from '../service/play/PlaybackQueue';
import { FileType } from '../utils/FileType';
import { isContinueWatching } from '../utils/WatchProgress';
import { isEntryNew } from '../service/library/RecentAddedIndex';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';
import { Type, Control } from '../common/Typography';

// Some SDK versions expose stopPropagation() on ClickEvent; the installed
// SDK's type definition does not, so declare it as an optional extension and
// guard the call. hitTestBehavior(HitTestMode.Block) on the delete button is
// the portable mechanism that keeps the row's click from firing.
interface ClickEventWithPropagation extends ClickEvent {
  stopPropagation?: () => void;
}

@Component
export struct SourcesPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State sources: Source[] = [];
  @State continueEntries: HistoryEntry[] = [];
  @State recentEntries: RecentEntry[] = [];
  @State showEdit: boolean = false;
  @State refreshing: boolean = false;
  // Source ids that failed to connect in BrowsePage; shown as a red badge.
  @StorageLink('sourceErrors') sourceErrors: string[] = [];
  // Bumped by SettingsPage after rename/disable/delete so this page (which stays
  // alive underneath the settings route) re-reads the store instead of showing
  // stale rows.
  @StorageLink('sourcesRefreshToken') @Watch('onSourcesRefresh') sourcesToken: number = 0;
  @StorageLink('libraryRefreshToken') @Watch('onHomeChanged') libraryToken: number = 0;
  @StorageProp('historyRefreshToken') @Watch('onHomeChanged') historyToken: number = 0;
  @StorageProp('coverRefreshToken') @Watch('onHomeChanged') coverToken: number = 0;
  @StorageProp('scanRunning') scanRunning: boolean = false;
  @StorageProp('scanCount') scanCount: number = 0;
  @StorageProp('scanLabel') scanLabel: string = '';
  @StorageProp('scanPartial') scanPartial: boolean = false;
  @StorageProp('scanFailed') scanFailed: boolean = false;
  @StorageProp('scanDoneToken') @Watch('onHomeChanged') scanDoneToken: number = 0;
  @StorageProp('isDark') isDark: boolean = false;

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }

  aboutToAppear(): void {
    this.sources = AppContext.sourceStore.list();
    this.loadHome();
    AppContext.scan.ensureBaselineScanned();
  }

  private refreshHome(): void {
    this.refreshing = true;
    AppContext.scan.ensureScanned(true).finally(() => {
      this.refreshing = false;
      this.loadHome();
    });
  }

  onShown(): void {
    this.sources = AppContext.sourceStore.list();
    this.loadHome();
  }

  onSourcesRefresh(): void {
    this.sources = AppContext.sourceStore.list();
    this.loadHome();
  }

  onHomeChanged(): void {
    this.loadHome();
  }

  private loadHome(): void {
    const enabled: Set<string> = new Set();
    for (const source of this.sources) {
      if (source.enabled) {
        enabled.add(source.id);
      }
    }
    const watching: HistoryEntry[] = [];
    for (const entry of AppContext.historyStore.list()) {
      if (!enabled.has(entry.sourceId)) {
        continue;
      }
      if (!isContinueWatching(entry.positionMs, entry.durationMs)) {
        continue;
      }
      watching.push(entry);
      if (watching.length >= 10) {
        break;
      }
    }
    this.continueEntries = watching;

    const recent: RecentEntry[] = [];
    for (const source of this.sources) {
      if (!source.enabled) {
        continue;
      }
      const loaded = AppContext.recentIndex.load(source.id);
      if (loaded.corrupted) {
        continue;
      }
      for (const entry of loaded.entries) {
        if (entry.missing !== true && entry.hidden !== true) {
          recent.push(entry);
        }
      }
    }
    recent.sort((a: RecentEntry, b: RecentEntry) =>
      (b.modified ?? b.firstSeen) - (a.modified ?? a.firstSeen));
    this.recentEntries = recent.slice(0, 8);

    if (this.continueEntries.length > 0) {
      this.continueEntries = this.continueEntries.slice();
    }
  }

  private isRecentNew(entry: RecentEntry): boolean {
    const source = AppContext.sourceStore.get(entry.sourceId);
    if (source === undefined || source.baselineAt === undefined) {
      return false;
    }
    return isEntryNew(entry, source.baselineAt, Date.now());
  }

  private openContinue(entry: HistoryEntry): void {
    const queue: QueueItem[] = [];
    let start = 0;
    for (const candidate of this.continueEntries) {
      if (!FileType.isPlayable(candidate.name)) {
        continue;
      }
      if (candidate.sourceId === entry.sourceId && candidate.path === entry.path) {
        start = queue.length;
      }
      queue.push({
        sourceId: candidate.sourceId,
        path: candidate.path,
        name: candidate.name,
        size: candidate.size
      });
    }
    if (queue.length > 0) {
      AppContext.queue.set(queue, start);
    } else {
      AppContext.queue.clear();
    }
    const params: PlayerParams = { sourceId: entry.sourceId, path: entry.path };
    this.pathStack.pushPath({ name: Routes.PLAYER, param: params });
  }

  private openRecent(entry: RecentEntry): void {
    if (!FileType.isPlayable(entry.name)) {
      this.getUIContext().getPromptAction().showToast({ message: '该格式需要软解，当前版本不支持' });
      return;
    }
    const queue: QueueItem[] = [];
    let start = 0;
    for (const candidate of this.recentEntries) {
      if (candidate.missing === true || !FileType.isPlayable(candidate.name)) {
        continue;
      }
      if (candidate.key === entry.key) {
        start = queue.length;
      }
      queue.push({
        sourceId: candidate.sourceId,
        path: candidate.path,
        name: candidate.name,
        size: candidate.size
      });
    }
    if (queue.length > 0) {
      AppContext.queue.set(queue, start);
    } else {
      AppContext.queue.clear();
    }
    const params: PlayerParams = { sourceId: entry.sourceId, path: entry.path };
    this.pathStack.pushPath({ name: Routes.PLAYER, param: params });
  }

  private async saveLocal(label: string, uri: string, mode: number): Promise<void> {
    const source = await AppContext.sourceStore.addLocal(label, uri, mode);
    this.sources = AppContext.sourceStore.list();
    AppContext.scan.scanSourceNow(source.id);
  }

  // The source is only persisted after a real connect + root listing succeeds,
  // so a typo in the share name or password fails in the form instead of
  // leaving a dead source in the list. The candidate id must match what
  // SourceStore.addSmb will derive (same stable-id inputs).
  private async saveSmb(label: string, server: SmbServer, user: string,
    password: string, shares: string[], domain: string): Promise<void> {
    const baseLabel = label.trim() === '' ? server.host : label.trim();
    // Validate every share before persisting anything, so one bad share cannot
    // leave a half-added multi-share selection behind.
    for (const share of shares) {
      const probeServer: SmbServer = {
        host: server.host,
        port: server.port,
        share: share,
        rootPath: server.rootPath,
        domain: domain
      };
      try {
        await SmbProbe.test(probeServer, user, password, domain);
      } catch (e) {
        throw new Error(`连接共享 ${share} 失败，请检查账号权限`);
      }
    }
    for (const share of shares) {
      const target: SmbServer = {
        host: server.host,
        port: server.port,
        share: share,
        rootPath: server.rootPath,
        domain: domain
      };
      const shareLabel = shares.length > 1 ? `${baseLabel}-${share}` : baseLabel;
      const source = await AppContext.sourceStore.addSmb(shareLabel, target);
      if (user !== '' || password !== '' || domain !== '') {
        await AppContext.credentials.put(source.id,
          { user: user, password: password, domain: domain });
      }
      if (this.sourceErrors.includes(source.id)) {
        this.sourceErrors = this.sourceErrors.filter((sid: string) => sid !== source.id);
      }
      AppContext.scan.scanSourceNow(source.id);
    }
    this.sources = AppContext.sourceStore.list();
  }

  private async confirmDelete(id: string, label: string): Promise<void> {
    const result = await this.getUIContext().getPromptAction().showDialog({
      title: '删除来源',
      message: `删除“${label}”？将同时清除凭据、缓存、播放历史、收藏与封面，且不可撤销。`,
      buttons: [{ text: '取消', color: '#666666' }, { text: '删除', color: this.colors().danger }]
    });
    if (result.index !== 1) {
      return;
    }
    await this.deleteSource(id);
  }

  private deleteSource(id: string): Promise<void> {
    return AppContext.mutations.removeSource(id).then(() => {
      this.sources = AppContext.sourceStore.list();
    });
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Refresh({ refreshing: $$this.refreshing }) {
        Scroll() {
          Column() {
        Row({ space: 8 }) {
          Text('媒体库').fontSize(Type.Display).fontWeight(FontWeight.Bold)
            .fontColor(this.colors().textPrimary).layoutWeight(1)
          Button('添加来源').fontSize(Type.Body).height(Control.Primary)
            .backgroundColor(this.colors().accent).fontColor(this.colors().onAccent)
            .onClick(() => this.showEdit = true)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 4 })

        Row({ space: 8 }) {
          Button('搜索').fontSize(Type.Body).height(Control.Chip)
            .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
            .onClick(() => this.pathStack.pushPath({ name: Routes.SEARCH }))
          Button('收藏').fontSize(Type.Body).height(Control.Chip)
            .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
            .onClick(() => this.pathStack.pushPath({ name: Routes.FAVORITES }))
          Button('历史').fontSize(Type.Body).height(Control.Chip)
            .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
            .onClick(() => this.pathStack.pushPath({ name: Routes.HISTORY }))
          Button('最近添加').fontSize(Type.Body).height(Control.Chip)
            .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
            .onClick(() => this.pathStack.pushPath({ name: Routes.RECENT }))
          Button('设置').fontSize(Type.Body).height(Control.Chip)
            .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
            .onClick(() => this.pathStack.pushPath({ name: Routes.SETTINGS_GENERAL }))
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 6 })

        if (this.scanRunning || this.scanFailed || this.scanPartial) {
          Text(this.scanRunning
            ? `扫描中：${this.scanLabel}（${this.scanCount}）`
            : this.scanFailed ? '部分来源扫描失败' : '扫描未完成')
            .fontSize(Type.Meta)
            .fontColor(this.scanFailed ? this.colors().danger : this.colors().textSecondary)
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 6 })
        }

        if (this.continueEntries.length > 0) {
          Row({ space: 8 }) {
            Text('继续观看').fontSize(16).fontWeight(FontWeight.Bold)
              .fontColor(this.colors().textPrimary).layoutWeight(1)
            Button('全部').fontSize(Type.Meta).height(Control.Chip)
              .backgroundColor('#00000000').fontColor(this.colors().accentText)
              .onClick(() => this.pathStack.pushPath({ name: Routes.HISTORY }))
          }.width('100%').padding({ left: 16, right: 16 })

          List({ space: 10 }) {
            ForEach(this.continueEntries, (entry: HistoryEntry) => {
              ListItem() {
                ContinueCard({
                  entry: entry,
                  onOpen: () => this.openContinue(entry)
                })
              }
            }, (entry: HistoryEntry) =>
              `${entry.sourceId}|${entry.path}|${this.isDark ? 1 : 0}`)
          }
          .listDirection(Axis.Horizontal)
          .height(178)
          .width('100%')
          .padding({ left: 16, right: 16 })
        }

        if (this.recentEntries.length > 0) {
          Row({ space: 8 }) {
            Text('最近添加').fontSize(16).fontWeight(FontWeight.Bold)
              .fontColor(this.colors().textPrimary).layoutWeight(1)
            Button('查看全部').fontSize(Type.Meta).height(Control.Chip)
              .backgroundColor('#00000000').fontColor(this.colors().accentText)
              .onClick(() => this.pathStack.pushPath({ name: Routes.RECENT }))
          }.width('100%').padding({ left: 16, right: 16, top: 4 })

          List({ space: 10 }) {
            ForEach(this.recentEntries, (entry: RecentEntry) => {
              ListItem() {
                RecentMiniCard({
                  entry: entry,
                  isNew: this.isRecentNew(entry),
                  onOpen: () => this.openRecent(entry)
                })
              }
            }, (entry: RecentEntry) => `${entry.key}|${this.isDark ? 1 : 0}`)
          }
          .listDirection(Axis.Horizontal)
          .height(120)
          .width('100%')
          .padding({ left: 16, right: 16 })
        }

        Row({ space: 8 }) {
          Text('来源').fontSize(16).fontWeight(FontWeight.Bold)
            .fontColor(this.colors().textPrimary).layoutWeight(1)
        }.width('100%').padding({ left: 16, right: 16, top: 8, bottom: 4 })

        if (this.sources.length === 0) {
          EmptyState({ title: '还没有来源', hint: '添加本地文件夹或 SMB 共享开始使用' })
        } else {
          Column({ space: 8 }) {
            ForEach(this.sources, (source: Source) => {
              Row({ space: 12 }) {
                Image(source.type === 'local' ? $r('app.media.ic_folder') : $r('app.media.ic_server'))
                  .width(22).height(22)
                  .fillColor(this.colors().textSecondary).opacity(0.7)
                Column({ space: 2 }) {
                  Text(source.label).fontSize(Type.Title)
                    .fontColor(this.colors().textPrimary)
                  Text(source.type === 'local' ? '本地目录'
                    : `SMB ${source.smb?.host ?? ''}`)
                    .fontSize(Type.Meta).fontColor(this.colors().textSecondary)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                if (!source.enabled) {
                  Text('已禁用').fontSize(12).fontColor(this.colors().danger)
                }
                if (this.sourceErrors.includes(source.id)) {
                  Text('连接失败').fontSize(12).fontColor(this.colors().danger)
                }
                Button('⋯')
                  .fontSize(18)
                  .width(Control.Row).height(Control.Row)
                  .backgroundColor('#00000000')
                  .fontColor(this.colors().textSecondary)
                  .hitTestBehavior(HitTestMode.Block)
                  .bindMenu([{
                    value: '删除来源',
                    action: () => {
                      this.confirmDelete(source.id, source.label).catch((err: Error) => {
                        console.warn(`删除来源失败: ${err.message}`);
                      });
                    }
                  }])
                  .onClick((event: ClickEvent) => {
                    const ev = event as ClickEventWithPropagation;
                    if (ev.stopPropagation !== undefined) {
                      ev.stopPropagation();
                    }
                  })
              }
              .width('100%')
              .padding(12)
              .onClick(() => {
                if (!source.enabled) {
                  this.pathStack.pushPath({ name: Routes.SETTINGS, param: source.id });
                  return;
                }
                const params: BrowseParams = { sourceId: source.id, path: '' };
                this.pathStack.pushPath({ name: Routes.BROWSE, param: params });
              })
              .gesture(LongPressGesture().onAction(() => {
                this.pathStack.pushPath({ name: Routes.SETTINGS, param: source.id });
              }))
            }, (source: Source) => `${source.id}|${this.isDark ? 1 : 0}`)
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 16 })
        }
          }
          .width('100%')
          .backgroundColor(this.colors().background)
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.colors().background)
      .onRefreshing(() => this.refreshHome())

      if (this.showEdit) {
        Column() {
          SourceEditDialog({
            show: $showEdit,
            onListShares: (server: SmbServer, user: string, password: string,
              domain: string): Promise<string[]> =>
              SmbProbe.listShares(server, user, password, domain),
            onSave: async (label: string, uri: string, server: SmbServer | undefined,
              user: string, password: string, shares: string[],
              domain: string, localMode: number): Promise<void> => {
              if (server === undefined) {
                try {
                  await this.saveLocal(label, uri, localMode);
                } catch (e) {
                  console.error(`SourcesPage: failed to save local source: ${e}`);
                  this.getUIContext().getPromptAction().showToast({ message: '保存失败，请重试' });
                }
                return;
              }
              // SMB failures propagate so SourceEditDialog can keep the form
              // open and show the reason instead of silently closing.
              await this.saveSmb(label, server, user, password, shares, domain);
            }
          })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
  }
}
