import { AppContext } from '../common/AppContext';
import { PlayerParams, Routes } from '../common/NavigationRoutes';
import { SearchFilters, SearchHit } from '../utils/SearchMatch';
import { QueueItem } from '../service/play/PlaybackQueue';
import { EmptyState } from '../components/EmptyState';
import { SearchFilterSheet } from '../components/SearchFilterSheet';
import { SearchHistoryEntry } from '../service/library/SearchHistoryStore';
import { SearchToken } from '../service/library/SearchTextIndex';
import { PinyinService } from '../utils/PinyinService';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';
import { Type, Control } from '../common/Typography';

// Cross-source search over the recent indexes. A source must have completed a
// scan before its files can be found; the page says so instead of silently
// returning partial results.
@Component
export struct SearchPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State query: string = '';
  @State hits: SearchHit[] = [];
  @State hint: string = '';
  @State missingCount: number = 0;
  @State filters: SearchFilters = {
    types: [],
    durations: [],
    date: 'any',
    sourceIds: [],
    onlyPlayable: false
  };
  @State showFilters: boolean = false;
  @State history: SearchHistoryEntry[] = [];
  @State indexing: boolean = false;
  @State indexProgress: number = 0;
  @StorageProp('scanRunning') scanning: boolean = false;
  @StorageProp('scanCount') scanCount: number = 0;
  @StorageProp('scanLabel') scanLabel: string = '';
  @StorageProp('scanDoneToken') @Watch('onScanDone') scanDoneToken: number = 0;
  @StorageProp('isDark') isDark: boolean = false;
  private timer: number = -1;
  private indexToken: SearchToken = new SearchToken();

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }

  aboutToAppear(): void {
    this.history = AppContext.searchHistory.list();
    this.ensureIndex();
    this.run();
    AppContext.scan.ensureScanned(false);
  }

  onScanDone(): void {
    this.ensureIndex();
    this.run();
  }

  aboutToDisappear(): void {
    this.indexToken.cancel();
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

  private ensureIndex(): void {
    this.indexToken.cancel();
    const token = new SearchToken();
    this.indexToken = token;
    const sources = AppContext.sourceStore.list();
    const entries = AppContext.search.collect(sources);
    if (entries.length === 0) {
      this.indexing = false;
      this.indexProgress = 100;
      return;
    }
    this.indexing = true;
    this.indexProgress = 0;
    AppContext.searchText.ensure(entries, (done: number, total: number) => {
      if (token.cancelled) {
        return;
      }
      this.indexProgress = total <= 0 ? 100 : Math.round(done * 100 / total);
      this.indexing = done < total;
    }, token).then(() => {
      if (!token.cancelled) {
        this.indexing = false;
        this.run();
      }
    }).catch((err: Error) => {
      this.indexing = false;
      console.warn(`建立拼音索引失败: ${err.message}`);
    });
  }

  private run(): void {
    const sources = AppContext.sourceStore.list();
    this.hits = AppContext.search.search(this.query, sources, {
      onlyPlayable: this.filters.onlyPlayable,
      limit: 200,
      filters: this.filters
    }, AppContext.searchText.map());
    const missing = AppContext.search.unscanned(sources);
    this.missingCount = missing.length;
    if (this.indexing) {
      this.hint = `正在建立拼音索引 ${this.indexProgress}%`;
    } else if (this.scanning) {
      this.hint = `正在扫描：${this.scanLabel}（${this.scanCount}）`;
    } else if (this.query.trim() !== '' && missing.length > 0) {
      this.hint = `有 ${missing.length} 个来源尚未扫描`;
    } else if (this.query.trim() !== '' && !PinyinService.isSupported()) {
      this.hint = '当前设备不支持拼音索引，已降级为子串/子序列匹配';
    } else {
      this.hint = '';
    }
  }

  private filterCount(): number {
    let count = this.filters.types.length + this.filters.durations.length +
      this.filters.sourceIds.length;
    if (this.filters.date !== 'any') {
      count += 1;
    }
    if (this.filters.onlyPlayable) {
      count += 1;
    }
    return count;
  }

  private hasCriteria(): boolean {
    return this.query.trim() !== '' || this.filterCount() > 0;
  }

  private sourceLabel(sourceId: string): string {
    const source = AppContext.sourceStore.get(sourceId);
    return source === undefined ? sourceId : source.label;
  }

  private commitHistory(): void {
    if (this.query.trim() === '') {
      return;
    }
    AppContext.searchHistory.add(this.query);
    AppContext.searchHistory.save();
    this.history = AppContext.searchHistory.list();
  }

  private removeHistory(query: string): void {
    AppContext.searchHistory.remove(query);
    AppContext.searchHistory.save();
    this.history = AppContext.searchHistory.list();
  }

  private clearHistory(): void {
    AppContext.searchHistory.clear();
    AppContext.searchHistory.save();
    this.history = [];
  }

  private applyFilters(filters: SearchFilters): void {
    this.filters = filters;
    this.showFilters = false;
    this.run();
  }

  private clearFilters(): void {
    this.filters = {
      types: [],
      durations: [],
      date: 'any',
      sourceIds: [],
      onlyPlayable: false
    };
    this.run();
  }

  private open(hit: SearchHit): void {
    if (!hit.playable) {
      this.getUIContext().getPromptAction().showToast({ message: '该格式需要软解，当前版本不支持' });
      return;
    }
    this.commitHistory();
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
            TextInput({ text: this.query, placeholder: '搜索文件名、拼音或路径' })
              .layoutWeight(1)
              .onChange((value: string) => {
                this.query = value;
                this.schedule();
              })
              .onSubmit(() => this.commitHistory())
            Button(`筛选${this.filterCount() > 0 ? ` ${this.filterCount()}` : ''}`)
              .fontSize(Type.Body).height(Control.Chip)
              .backgroundColor(this.filterCount() > 0 ? this.colors().accent : this.colors().surfaceAlt)
              .fontColor(this.filterCount() > 0 ? this.colors().onAccent : this.colors().textPrimary)
              .onClick(() => this.showFilters = true)
          }.width('100%').padding(12)

          if (this.hint !== '') {
            Row({ space: 8 }) {
              Text(this.hint).fontSize(Type.Meta).fontColor(this.colors().textSecondary).layoutWeight(1)
              if (!this.scanning && !this.indexing && this.missingCount > 0) {
                Button('立即扫描')
                  .fontSize(Type.Body)
                  .height(Control.Chip)
                  .backgroundColor(this.colors().surfaceAlt)
                  .fontColor(this.colors().textPrimary)
                  .onClick(() => {
                    AppContext.scan.ensureScanned(true);
                  })
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 8 })
          }

          if (this.indexing) {
            Progress({ value: this.indexProgress, total: 100, type: ProgressType.Linear })
              .width('100%').height(3).color(this.colors().accent)
              .padding({ left: 16, right: 16 })
          }

          if (this.filterCount() > 0) {
            Row({ space: 8 }) {
              Text(`已启用 ${this.filterCount()} 个筛选条件`).fontSize(Type.Meta)
                .fontColor(this.colors().textSecondary).layoutWeight(1)
              Button('清除').fontSize(Type.Body).height(Control.Chip)
                .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
                .onClick(() => this.clearFilters())
            }.width('100%').padding({ left: 16, right: 16, bottom: 6 })
          }

          if (!this.hasCriteria()) {
            if (this.history.length > 0) {
              Row({ space: 8 }) {
                Text('最近搜索').fontSize(Type.Body).fontColor(this.colors().textSecondary)
                  .layoutWeight(1)
                Button('清空').fontSize(Type.Body).height(Control.Chip)
                  .backgroundColor(this.isDark ? '#24E5675C' : '#24B83A2E')
                  .fontColor(this.colors().danger)
                  .onClick(() => this.clearHistory())
              }.width('100%').padding({ left: 16, right: 16, top: 8 })
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.history, (entry: SearchHistoryEntry) => {
                  Row({ space: 2 }) {
                    Button(entry.query).fontSize(Type.Body).height(Control.Chip)
                      .backgroundColor(this.colors().surfaceAlt)
                      .fontColor(this.colors().textPrimary)
                      .onClick(() => {
                        this.query = entry.query;
                        this.commitHistory();
                        this.run();
                      })
                    Button('×').fontSize(Type.Body).height(Control.Chip).width(Control.Chip)
                      .backgroundColor(this.colors().surfaceAlt)
                      .fontColor(this.colors().textSecondary)
                      .onClick(() => this.removeHistory(entry.query))
                  }.margin(4)
                }, (entry: SearchHistoryEntry) => entry.query)
              }.width('100%').padding({ left: 12, right: 12 })
            }
            EmptyState({ title: '跨来源搜索', hint: '输入文件名、拼音首字母或路径关键词' })
          } else if (this.hits.length === 0) {
            EmptyState({ title: '没有结果', hint: '换个关键词或放宽筛选条件' })
          } else {
            List({ space: 8 }) {
              ForEach(this.hits, (hit: SearchHit) => {
                ListItem() {
                  Column({ space: 3 }) {
                    Row({ space: 6 }) {
                      Text(hit.name).fontSize(15).fontColor(this.colors().textPrimary).maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)
                      if (!hit.playable) {
                        Text('不支持').fontSize(10).fontColor(Color.White)
                          .backgroundColor('#c33')
                          .padding({ left: 4, right: 4 }).borderRadius(3)
                      }
                    }.width('100%')
                    Text(`${this.sourceLabel(hit.sourceId)} · ${hit.path}`)
                      .fontSize(11).fontColor(this.colors().textSecondary).maxLines(1)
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
        }.width('100%').height('100%').backgroundColor(this.colors().background)

        if (this.showFilters) {
          Stack() {
            Column()
              .width('100%').height('100%').backgroundColor('#66000000')
              .onClick(() => this.showFilters = false)
            SearchFilterSheet({
              filters: this.filters,
              sources: AppContext.sourceStore.list(),
              onApply: (filters: SearchFilters) => this.applyFilters(filters),
              onClose: () => this.showFilters = false
            })
          }.width('100%').height('100%').alignContent(Alignment.Center)
        }
      }.width('100%').height('100%')
    }.hideTitleBar(true)
  }
}
