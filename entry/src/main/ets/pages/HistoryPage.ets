import { HistoryEntry } from '../model/Types';
import { AppContext } from '../common/AppContext';
import { Routes, PlayerParams } from '../common/NavigationRoutes';
import { EmptyState } from '../components/EmptyState';
import { QueueItem } from '../service/play/PlaybackQueue';
import { FileType } from '../utils/FileType';
import { TimeFormat } from '../utils/TimeFormat';

// Same optional extension SourcesPage uses; the installed SDK's ClickEvent type
// does not declare stopPropagation, so guard the call. hitTestBehavior(Block)
// on the delete button is the portable mechanism that keeps the row click from
// firing when the button is tapped.
interface ClickEventWithPropagation extends ClickEvent {
  stopPropagation?: () => void;
}

// Cross-source playback history. Rows are read straight from the in-memory
// HistoryStore (persisted alongside progress by PlayerPage), newest first. Tapping
// a row re-enters the player with the same sourceId+path; the existing resume
// logic picks the position back up automatically.
@Component
export struct HistoryPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State entries: HistoryEntry[] = [];

  aboutToAppear(): void {
    this.reload();
  }

  private reload(): void {
    this.entries = AppContext.historyStore.list();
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

  // Delete the row and persist immediately so a restart cannot resurrect it.
  private removeEntry(entry: HistoryEntry): void {
    AppContext.historyStore.remove(entry.sourceId, entry.path);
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

  private progressText(entry: HistoryEntry): string {
    return `已看 ${TimeFormat.duration(entry.positionMs)} / ${TimeFormat.duration(entry.durationMs)}`;
  }

  private rowKey(entry: HistoryEntry): string {
    return `${entry.sourceId}${String.fromCharCode(0)}${entry.path}`;
  }

  build() {
    NavDestination() {
      Column() {
        Row({ space: 8 }) {
          Button('←').onClick(() => this.pathStack.pop())
          Text('播放历史').fontSize(20).fontWeight(FontWeight.Bold).layoutWeight(1)
          Button('刷新').onClick(() => this.reload())
        }
        .width('100%')
        .padding(12)

        if (this.entries.length === 0) {
          EmptyState({ title: '暂无播放历史', hint: '播放过的视频会出现在这里' })
        } else {
          List({ space: 8 }) {
            ForEach(this.entries, (entry: HistoryEntry) => {
              ListItem() {
                Row({ space: 12 }) {
                  Column({ space: 4 }) {
                    Text(entry.name)
                      .fontSize(16)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(entry.path)
                      .fontSize(11)
                      .fontColor('#888')
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(this.progressText(entry)).fontSize(12).fontColor('#666')
                    Text(this.formatUpdated(entry.updatedAt)).fontSize(11).fontColor('#aaa')
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  Button('删除')
                    .fontSize(12)
                    .height(28)
                    .backgroundColor('#f2f2f2')
                    .fontColor('#c33')
                    .hitTestBehavior(HitTestMode.Block)
                    .onClick((event: ClickEvent) => {
                      const ev = event as ClickEventWithPropagation;
                      if (ev.stopPropagation !== undefined) {
                        ev.stopPropagation();
                      }
                      this.removeEntry(entry);
                    })
                }
                .width('100%')
                .padding(12)
              }
              .onClick(() => this.open(entry))
            }, (entry: HistoryEntry) => this.rowKey(entry))
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 16, right: 16 })
        }
      }
      .width('100%')
      .height('100%')
    }
    // Coming back from the player leaves this page mounted; reload so the new
    // position/updatedAt is reflected without a manual refresh.
    .onShown(() => this.reload())
    .hideTitleBar(true)
  }
}
