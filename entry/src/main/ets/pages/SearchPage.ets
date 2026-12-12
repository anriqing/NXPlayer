import { AppContext } from '../common/AppContext';
import { PlayerParams, Routes } from '../common/NavigationRoutes';
import { SearchHit } from '../utils/SearchMatch';
import { QueueItem } from '../service/play/PlaybackQueue';
import { EmptyState } from '../components/EmptyState';

// Cross-source search over the recent indexes. A source must have completed a
// scan before its files can be found; the page says so instead of silently
// returning partial results.
@Component
export struct SearchPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State query: string = '';
  @State hits: SearchHit[] = [];
  @State onlyPlayable: boolean = false;
  @State hint: string = '';
  private timer: number = -1;

  aboutToAppear(): void {
    this.run();
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }

  private schedule(): void {
    if (this.timer >= 0) {
      clearTimeout(this.timer);
    }
    this.timer = setTimeout(() => {
      this.timer = -1;
      this.run();
    }, 200);
  }

  private run(): void {
    const sources = AppContext.sourceStore.list();
    this.hits = AppContext.search.search(this.query, sources,
      { onlyPlayable: this.onlyPlayable, limit: 200 });
    const missing = AppContext.search.unscanned(sources);
    this.hint = this.query.trim() !== '' && missing.length > 0
      ? `有 ${missing.length} 个来源尚未扫描，请先到最近添加完成扫描`
      : '';
  }

  private sourceLabel(sourceId: string): string {
    const source = AppContext.sourceStore.get(sourceId);
    return source === undefined ? sourceId : source.label;
  }

  private open(hit: SearchHit): void {
    if (!hit.playable) {
      this.getUIContext().getPromptAction().showToast({ message: '该格式需要软解，当前版本不支持' });
      return;
    }
    const queue: QueueItem[] = [];
    let start = 0;
    for (const candidate of this.hits) {
      if (!candidate.playable) {
        continue;
      }
      if (candidate.sourceId === hit.sourceId && candidate.path === hit.path) {
        start = queue.length;
      }
      queue.push({
        sourceId: candidate.sourceId,
        path: candidate.path,
        name: candidate.name,
        size: candidate.size
      });
    }
    if (queue.length > 1) {
      AppContext.queue.set(queue, start);
    } else {
      AppContext.queue.clear();
    }
    const params: PlayerParams = { sourceId: hit.sourceId, path: hit.path };
    this.pathStack.pushPath({ name: Routes.PLAYER, param: params });
  }

  build() {
    NavDestination() {
      Column() {
        Row({ space: 8 }) {
          Button('←').onClick(() => this.pathStack.pop())
          TextInput({ text: this.query, placeholder: '搜索文件名或路径' })
            .layoutWeight(1)
            .onChange((value: string) => {
              this.query = value;
              this.schedule();
            })
          Button(this.onlyPlayable ? '仅可播 ✓' : '仅可播')
            .fontSize(12)
            .onClick(() => {
              this.onlyPlayable = !this.onlyPlayable;
              this.run();
            })
        }.width('100%').padding(12)

        if (this.hint !== '') {
          Text(this.hint).fontSize(11).fontColor('#c80')
            .padding({ left: 16, right: 16, bottom: 8 })
        }

        if (this.query.trim() === '') {
          EmptyState({ title: '跨来源搜索', hint: '输入文件名或路径关键词' })
        } else if (this.hits.length === 0) {
          EmptyState({ title: '没有结果', hint: '换个关键词，或先完成来源扫描' })
        } else {
          List({ space: 8 }) {
            ForEach(this.hits, (hit: SearchHit) => {
              ListItem() {
                Column({ space: 3 }) {
                  Row({ space: 6 }) {
                    Text(hit.name).fontSize(15).maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                    if (!hit.playable) {
                      Text('不支持').fontSize(10).fontColor(Color.White)
                        .backgroundColor('#c33')
                        .padding({ left: 4, right: 4 }).borderRadius(3)
                    }
                  }.width('100%')
                  Text(`${this.sourceLabel(hit.sourceId)} · ${hit.path}`)
                    .fontSize(11).fontColor('#888').maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .width('100%')
                .padding(10)
              }.onClick(() => this.open(hit))
            }, (hit: SearchHit) => `${hit.sourceId}|${hit.path}`)
          }
          .layoutWeight(1)
          .padding({ left: 12, right: 12 })
        }
      }.width('100%').height('100%')
    }.hideTitleBar(true)
  }
}
