import { HistoryEntry } from '../model/Types';
import { AppContext } from '../common/AppContext';
import { Routes, PlayerParams } from '../common/NavigationRoutes';
import { EmptyState } from '../components/EmptyState';
import { LibraryRow } from '../components/LibraryRow';
import { QueueItem } from '../service/play/PlaybackQueue';
import { FileType } from '../utils/FileType';
import { ratioOf, isFinished, remainingLabel } from '../utils/WatchProgress';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';
import { Type, Control } from '../common/Typography';

// Cross-source playback history. Rows are read from HistoryStore and show the
// cached thumbnail/cover plus resume progress without opening any media source.
@Component
export struct HistoryPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State entries: HistoryEntry[] = [];
  @StorageProp('historyRefreshToken') @Watch('onHistoryChanged') historyToken: number = 0;
  @StorageProp('coverRefreshToken') @Watch('onHistoryChanged') coverToken: number = 0;
  @StorageProp('isDark') isDark: boolean = false;

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }

  aboutToAppear(): void {
    this.reload();
  }

  onHistoryChanged(): void {
    this.reload();
  }

  private reload(): void {
    this.entries = AppContext.historyStore.list();
  }

  private sourceLabel(sourceId: string): string {
    const source = AppContext.sourceStore.get(sourceId);
    return source === undefined ? '' : source.label;
  }

  private open(entry: HistoryEntry): void {
    const queue: QueueItem[] = [];
    let start = 0;
    let found = false;
    for (const candidate of this.entries) {
      if (!FileType.isPlayable(candidate.name)) {
        continue;
      }
      if (candidate.sourceId === entry.sourceId && candidate.path === entry.path) {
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

  private removeEntry(entry: HistoryEntry): void {
    AppContext.historyStore.remove(entry.sourceId, entry.path);
    AppContext.historyStore.save();
    this.reload();
  }

  private async clearAll(): Promise<void> {
    const result = await this.getUIContext().getPromptAction().showDialog({
      title: '清空播放历史',
      message: '将清空列表，但不会删除文件或续播位置。',
      buttons: [{ text: '取消', color: '#666666' }, { text: '清空', color: this.colors().danger }]
    });
    if (result.index !== 1) {
      return;
    }
    AppContext.historyStore.clear();
    AppContext.historyStore.save();
    this.reload();
  }

  private pad2(n: number): string {
    return n < 10 ? `0${n}` : `${n}`;
  }

  private formatUpdated(ts: number): string {
    if (ts <= 0) {
      return '';
    }
    const d = new Date(ts);
    return `${d.getFullYear()}-${this.pad2(d.getMonth() + 1)}-${this.pad2(d.getDate())} ` +
      `${this.pad2(d.getHours())}:${this.pad2(d.getMinutes())}`;
  }

  private progressLabel(entry: HistoryEntry): string {
    const state = isFinished(entry.positionMs, entry.durationMs)
      ? '已看完' : remainingLabel(entry.positionMs, entry.durationMs);
    const when = this.formatUpdated(entry.updatedAt);
    return when === '' ? state : `${state}  ${when}`;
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
          Text('播放历史').fontSize(Type.Display).fontWeight(FontWeight.Bold)
            .fontColor(this.colors().textPrimary).layoutWeight(1)
          Button('清空').fontSize(Type.Body).height(Control.Chip)
            .backgroundColor(this.isDark ? '#24E5675C' : '#24B83A2E')
            .fontColor(this.colors().danger)
            .onClick(() => {
              this.clearAll().catch((err: Error) => {
                console.warn(`清空历史失败: ${err.message}`);
              });
            })
          Button('刷新').fontSize(Type.Body).height(Control.Chip)
            .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
            .onClick(() => this.reload())
        }
        .width('100%')
        .padding(12)

        if (this.entries.length === 0) {
          EmptyState({ title: '暂无播放历史', hint: '播放过的视频会出现在这里' })
        } else {
          List({ space: 8 }) {
            ForEach(this.entries, (entry: HistoryEntry) => {
              ListItem() {
                LibraryRow({
                  sourceId: entry.sourceId,
                  path: entry.path,
                  name: entry.name,
                  sourceLabel: this.sourceLabel(entry.sourceId),
                  progressRatio: ratioOf(entry.positionMs, entry.durationMs),
                  progressLabel: this.progressLabel(entry),
                  onOpen: () => this.open(entry),
                  onRemove: () => this.removeEntry(entry)
                })
              }
            }, (entry: HistoryEntry) =>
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
    .onShown(() => this.reload())
    .hideTitleBar(true)
  }
}
