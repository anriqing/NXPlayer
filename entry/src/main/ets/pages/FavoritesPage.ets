import { FavoriteEntry } from '../service/library/FavoritesStore';
import { AppContext } from '../common/AppContext';
import { Routes, PlayerParams } from '../common/NavigationRoutes';
import { EmptyState } from '../components/EmptyState';
import { LibraryRow } from '../components/LibraryRow';
import { QueueItem } from '../service/play/PlaybackQueue';
import { FileType } from '../utils/FileType';
import { ratioOf, isFinished, remainingLabel } from '../utils/WatchProgress';
import { HistoryEntry } from '../model/Types';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';
import { Type, Control } from '../common/Typography';

@Component
export struct FavoritesPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State entries: FavoriteEntry[] = [];
  @StorageProp('favoritesRefreshToken') @Watch('onFavoritesChanged') favoritesToken: number = 0;
  @StorageProp('historyRefreshToken') @Watch('onFavoritesChanged') historyToken: number = 0;
  @StorageProp('coverRefreshToken') @Watch('onFavoritesChanged') coverToken: number = 0;
  @StorageProp('isDark') isDark: boolean = false;
  private progressByKey: Map<string, HistoryEntry> = new Map();

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }

  aboutToAppear(): void {
    this.reload();
  }

  onFavoritesChanged(): void {
    this.reload();
  }

  private reload(): void {
    this.entries = AppContext.favorites.list().filter((entry: FavoriteEntry) =>
      AppContext.sourceStore.get(entry.sourceId) !== undefined);
    this.progressByKey.clear();
    for (const entry of AppContext.historyStore.list()) {
      this.progressByKey.set(`${entry.sourceId}${String.fromCharCode(0)}${entry.path}`, entry);
    }
  }

  private sourceLabel(sourceId: string): string {
    const source = AppContext.sourceStore.get(sourceId);
    return source === undefined ? '' : source.label;
  }

  private progressOf(entry: FavoriteEntry): HistoryEntry | undefined {
    return this.progressByKey.get(`${entry.sourceId}${String.fromCharCode(0)}${entry.path}`);
  }

  private progressRatio(entry: FavoriteEntry): number {
    const history = this.progressOf(entry);
    return history === undefined ? 0 : ratioOf(history.positionMs, history.durationMs);
  }

  private progressLabel(entry: FavoriteEntry): string {
    const history = this.progressOf(entry);
    if (history === undefined) {
      return '';
    }
    return isFinished(history.positionMs, history.durationMs)
      ? '已看完' : remainingLabel(history.positionMs, history.durationMs);
  }

  private buildQueue(): QueueItem[] {
    const queue: QueueItem[] = [];
    for (const entry of this.entries) {
      if (!FileType.isPlayable(entry.name)) {
        continue;
      }
      queue.push({
        sourceId: entry.sourceId,
        path: entry.path,
        name: entry.name,
        size: entry.size
      });
    }
    return queue;
  }

  private open(entry: FavoriteEntry): void {
    const queue = this.buildQueue();
    let start = 0;
    for (let i = 0; i < queue.length; i++) {
      if (queue[i].sourceId === entry.sourceId && queue[i].path === entry.path) {
        start = i;
        break;
      }
    }
    if (queue.length > 0) {
      AppContext.queue.set(queue, start);
    } else {
      AppContext.queue.clear();
    }
    const params: PlayerParams = { sourceId: entry.sourceId, path: entry.path };
    this.pathStack.pushPath({ name: Routes.PLAYER, param: params });
  }

  private playAll(): void {
    const queue = this.buildQueue();
    if (queue.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '收藏中没有可播放文件' });
      return;
    }
    AppContext.queue.set(queue, 0);
    const params: PlayerParams = { sourceId: queue[0].sourceId, path: queue[0].path };
    this.pathStack.pushPath({ name: Routes.PLAYER, param: params });
  }

  private removeEntry(entry: FavoriteEntry): void {
    AppContext.favorites.remove(entry.sourceId, entry.path);
    AppContext.favorites.save();
    AppStorage.setOrCreate('favoritesRefreshToken', Date.now());
    this.reload();
  }

  build() {
    NavDestination() {
      Column() {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Circle }) {
            Image($r('app.media.ic_back')).width(20).height(20)
              .fillColor(this.colors().textPrimary)
          }
          .width(Control.Primary).height(Control.Primary)
          .backgroundColor(this.colors().surfaceAlt)
          .onClick(() => this.pathStack.pop())
          Text('收藏').fontSize(Type.Display).fontWeight(FontWeight.Bold)
            .fontColor(this.colors().textPrimary).layoutWeight(1)
          Button('全部播放').fontSize(Type.Body).height(Control.Primary)
            .backgroundColor(this.colors().accent).fontColor(this.colors().onAccent)
            .onClick(() => this.playAll())
        }
        .width('100%')
        .padding(12)

        if (this.entries.length === 0) {
          EmptyState({
            title: '还没有收藏',
            hint: '在浏览页长按视频即可加入收藏',
            actionText: '去片库挑一部',
            onAction: () => this.pathStack.pop()
          })
        } else {
          List({ space: 8 }) {
            ForEach(this.entries, (entry: FavoriteEntry) => {
              ListItem() {
                LibraryRow({
                  sourceId: entry.sourceId,
                  path: entry.path,
                  name: entry.name,
                  sourceLabel: this.sourceLabel(entry.sourceId),
                  progressRatio: this.progressRatio(entry),
                  progressLabel: this.progressLabel(entry),
                  onOpen: () => this.open(entry),
                  onRemove: () => this.removeEntry(entry)
                })
              }
            }, (entry: FavoriteEntry) =>
              `${entry.sourceId}|${entry.path}|${this.isDark ? 1 : 0}`)
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 16, right: 16 })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.colors().background)
    }
    .hideTitleBar(true)
  }
}
