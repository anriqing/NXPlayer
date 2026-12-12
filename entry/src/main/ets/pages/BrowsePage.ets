import { Source, MediaItem } from '../model/Types';
import { AppContext } from '../common/AppContext';
import { Routes, BrowseParams, PlayerParams } from '../common/NavigationRoutes';
import { MediaSourceFactory } from '../service/media/MediaSourceFactory';
import { MediaSource } from '../service/media/MediaSource';
import { SmbCredential } from '../service/smb/SmbClient';
import { VideoCard } from '../components/VideoCard';
import { EmptyState } from '../components/EmptyState';

@Component
export struct BrowsePage {
  params: BrowseParams = { sourceId: '', path: '' };
  @Consume('pathStack') pathStack: NavPathStack;
  @State items: MediaItem[] = [];
  @State loading: boolean = false;
  @State error: string = '';
  @State grid: boolean = true;
  @StorageProp('windowWidthVp') windowWidth: number = 360;

  private source: MediaSource | undefined = undefined;

  async aboutToAppear(): Promise<void> {
    await this.reload();
  }

  // 2 columns on phones, 3 on small tablets, 4 on large tablets/landscape.
  private columns(): string {
    if (this.windowWidth < 600) {
      return '1fr 1fr';
    }
    if (this.windowWidth < 840) {
      return '1fr 1fr 1fr';
    }
    return '1fr 1fr 1fr 1fr';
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
    const source = AppContext.sourceStore.get(this.params.sourceId);
    if (source === undefined) {
      this.error = '来源不存在';
      return;
    }
    this.loading = true;
    this.error = '';
    try {
      const mediaSource = await this.ensureSource(source);
      this.items = await AppContext.libraryStore.list(mediaSource, source.id, this.params.path);
      this.clearSourceError();
    } catch (e) {
      this.error = `加载失败：${(e as Error).message}`;
      this.markSourceError();
    } finally {
      this.loading = false;
    }
  }

  private open(item: MediaItem): void {
    if (item.isDir) {
      const params: BrowseParams = { sourceId: item.sourceId, path: item.path };
      this.pathStack.pushPath({ name: Routes.BROWSE, param: params });
      return;
    }
    if (!item.playable) {
      this.getUIContext().getPromptAction().showToast({ message: '当前版本不支持该格式' });
      return;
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
          Button(this.grid ? '列表' : '网格').onClick(() => this.grid = !this.grid)
        }.width('100%').padding(12)

        if (this.loading) {
          LoadingProgress().width(48).height(48).margin({ top: 40 })
        } else if (this.error !== '') {
          Column({ space: 12 }) {
            Text(this.error).fontColor('#c33')
            Button('重试').onClick(() => { this.reload(); })
          }.padding(24)
        } else if (this.items.length === 0) {
          EmptyState({ title: '空文件夹', hint: '这里还没有视频文件' })
        } else if (this.grid) {
          Grid() {
            ForEach(this.items, (item: MediaItem) => {
              GridItem() {
                VideoCard({
                  item: item,
                  thumbUri: '',
                  source: this.source,
                  onOpen: () => this.open(item)
                })
              }
            }, (item: MediaItem) => item.path)
          }
          .columnsTemplate(this.columns())
          .columnsGap(12).rowsGap(12).padding(12).layoutWeight(1)
        } else {
          List({ space: 8 }) {
            ForEach(this.items, (item: MediaItem) => {
              ListItem() {
                Row({ space: 10 }) {
                  Text(item.isDir ? '📁' : '🎬').fontSize(22)
                  Column({ space: 2 }) {
                    Text(item.name).fontSize(15).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(item.isDir ? '文件夹' : `${(item.size / 1048576).toFixed(0)} MB`)
                      .fontSize(11).fontColor('#888')
                  }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                  if (!item.isDir && !item.playable) {
                    Text('不支持').fontSize(10).fontColor(Color.White).backgroundColor('#c33')
                      .padding({ left: 4, right: 4 }).borderRadius(3)
                  }
                }.padding(10)
              }.onClick(() => this.open(item))
            }, (item: MediaItem) => item.path)
          }.layoutWeight(1).padding({ left: 12, right: 12 })
        }
      }.width('100%').height('100%')
    }.hideTitleBar(true)
  }
}
