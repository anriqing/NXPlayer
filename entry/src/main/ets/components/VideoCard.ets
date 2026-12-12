import { MediaItem } from '../model/Types';
import { TimeFormat } from '../utils/TimeFormat';
import { MediaSource } from '../service/media/MediaSource';
import { AppContext } from '../common/AppContext';

// Grid tile for a single directory entry. aboutToAppear kicks off a background
// thumbnail request; the cache serves repeat visits immediately, otherwise the
// card keeps its placeholder until the serial pipeline delivers a frame.
@Component
export struct VideoCard {
  item: MediaItem = { sourceId: '', path: '', name: '', size: 0, isDir: false, playable: false };
  // Kept for call-site compatibility; the resolved path lives in localThumb.
  thumbUri: string = '';
  isNew: boolean = false;
  source: MediaSource | undefined = undefined;
  onOpen: () => void = () => {};
  @State localThumb: string = '';
  // Bumped whenever a cover is created or removed; re-evaluating build() picks
  // up the new cover file for every on-screen card without a page reload.
  @StorageLink('coverRefreshToken') coverToken: number = 0;
  // Cleared on disappear so a thumbnail finishing after the card is recycled
  // cannot write @State on a dead component.
  private active: boolean = true;

  // A user-picked frame cover always wins over the generated thumbnail.
  // CoverService versions its filenames, so the URI needs no cache-busting
  // query; reading this.coverToken is what registers the @StorageLink
  // dependency and re-renders the card when a cover changes.
  private coverPath(): string {
    const token: number = this.coverToken;
    if (token < 0) {
      return '';
    }
    return AppContext.cover.coverUri(`${this.item.sourceId}${String.fromCharCode(0)}${this.item.path}`);
  }

  // Subtitle under the title: folder, or "size · date" when mtime is known.
  private subtitle(): string {
    if (this.item.isDir) {
      return '文件夹';
    }
    const size = `${(this.item.size / 1048576).toFixed(0)} MB`;
    if (this.item.mtime !== undefined && this.item.mtime > 0) {
      return `${size} · ${TimeFormat.date(this.item.mtime)}`;
    }
    return size;
  }

  aboutToAppear(): void {
    if (this.item.isDir || !this.item.playable || this.source === undefined) {
      return;
    }
    this.active = true;
    AppContext.thumb.request(this.source, this.item, (path: string) => {
      if (this.active) {
        this.localThumb = path;
      }
    }).catch((err: Error) => {
      console.warn(`请求缩略图失败: ${err.message}`);
    });
  }

  aboutToDisappear(): void {
    this.active = false;
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.Center }) {
        if (this.coverPath() !== '') {
          // Contain (not Cover): the cover is generated at the video's real
          // aspect ratio, so a vertical video is shown whole (pillarboxed)
          // instead of being stretched or cropped.
          Image(this.coverPath()).width('100%').height('100%').objectFit(ImageFit.Contain)
        } else if (this.localThumb !== '') {
          Image(this.localThumb).width('100%').height('100%').objectFit(ImageFit.Contain)
        } else {
          Column() {
            Text(this.item.isDir ? '📁' : '🎬').fontSize(36)
          }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor('#eeeeee')
        }
        if (!this.item.isDir && !this.item.playable) {
          Text('不支持').fontSize(10).fontColor(Color.White).backgroundColor('#c33')
            .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(4)
            .position({ x: 6, y: 6 })
        }
        if (this.isNew) {
          Text('NEW').fontSize(10).fontColor(Color.White).backgroundColor('#2a7')
            .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(4)
            .position({ x: '78%', y: 6 })
        }
        if (this.item.durationMs !== undefined && this.item.durationMs > 0) {
          Text(TimeFormat.duration(this.item.durationMs)).fontSize(10).fontColor(Color.White)
            .backgroundColor('#66000000').padding({ left: 4, right: 4 }).borderRadius(2)
            .position({ x: 6, y: '75%' })
        }
      }
      // Dark backing so the pillarbox bars around a vertical cover read as
      // intentional letterboxing rather than an empty/missing image.
      .width('100%').aspectRatio(16 / 9).borderRadius(8).clip(true).backgroundColor('#111111')

      Text(this.item.name).fontSize(13).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%').margin({ top: 6 })
      Text(this.subtitle())
        .fontSize(11).fontColor('#888').width('100%').maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .onClick(() => this.onOpen())
  }
}
