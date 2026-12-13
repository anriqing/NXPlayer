import { MediaItem } from '../model/Types';
import { TimeFormat } from '../utils/TimeFormat';
import { MediaSource } from '../service/media/MediaSource';
import { MediaProbe } from '../service/media/FrameExtractor';
import { AppContext } from '../common/AppContext';
import { AppTheme } from '../service/theme/AppTheme';
import { ThumbToken } from '../service/thumb/ThumbPolicy';
import { Type } from '../common/Typography';
import { FolderCoverLoader } from '../service/library/FolderCoverLoader';
import { FolderTints } from '../utils/FolderTints';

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
  @Prop selectable: boolean = false;
  @Prop selected: boolean = false;
  progressRatio: number = 0;
  progressLabel: string = '';
  cachedThumbUri: string = '';
  onOpen: () => void = () => {};
  onLongPress: () => void = () => {};
  @State localThumb: string = '';
  @State localDurationMs: number = 0;
  // Bumped whenever a cover is created or removed; re-evaluating build() picks
  // up the new cover file for every on-screen card without a page reload.
  @StorageLink('coverRefreshToken') coverToken: number = 0;
  @StorageProp('isDark') isDark: boolean = false;
  // Cleared on disappear so a thumbnail finishing after the card is recycled
  // cannot write @State on a dead component.
  private active: boolean = true;
  private thumbToken: ThumbToken = new ThumbToken();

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
      const folderMtime: number = this.item.mtime ?? 0;
      return folderMtime > 0 ? TimeFormat.date(folderMtime) : '文件夹';
    }
    const size = `${(this.item.size / 1048576).toFixed(0)} MB`;
    if (this.item.mtime !== undefined && this.item.mtime > 0) {
      return `${size}  ${TimeFormat.date(this.item.mtime)}`;
    }
    return size;
  }

  private durationMs(): number {
    if (this.item.durationMs !== undefined && this.item.durationMs > 0) {
      return this.item.durationMs;
    }
    return this.localDurationMs;
  }

  aboutToAppear(): void {
    this.active = true;
    if (this.item.isDir) {
      this.resolveFolderCover();
      return;
    }
    if (!this.item.playable || this.source === undefined) {
      return;
    }
    AppContext.thumb.request(this.source, this.item, (path: string, meta?: MediaProbe) => {
      if (this.active) {
        this.localThumb = path;
        if (meta !== undefined && meta.durationMs > 0) {
          this.localDurationMs = meta.durationMs;
        }
      }
    }, this.thumbToken).catch((err: Error) => {
      console.warn(`请求缩略图失败: ${err.message}`);
    });
  }

  private resolveFolderCover(): void {
    FolderCoverLoader.load(this.source, this.item.sourceId, this.item.path, (uri: string) => {
      if (this.active) {
        this.localThumb = uri;
      }
    }, this.thumbToken);
  }

  aboutToDisappear(): void {
    this.active = false;
    this.thumbToken.cancel();
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.item.isDir) {
          // Second sheet behind the cover: a folder is a container, not a file.
          Row()
            .width('100%').height('100%')
            .borderRadius(10)
            .backgroundColor(AppTheme.colors(this.isDark).surfaceAlt)
        }
        Stack({ alignContent: Alignment.Center }) {
        if (this.coverPath() !== '') {
          // Contain (not Cover): the cover is generated at the video's real
          // aspect ratio, so a vertical video is shown whole (pillarboxed)
          // instead of being stretched or cropped.
          Image(this.coverPath()).width('100%').height('100%').objectFit(ImageFit.Contain)
        } else if (this.cachedThumbUri !== '') {
          Image(this.cachedThumbUri).width('100%').height('100%').objectFit(ImageFit.Contain)
        } else if (this.localThumb !== '') {
          // Folder covers crop to fill the 16:9 tile; video cards keep Contain
          // so a vertical video is shown whole instead of truncated.
          Image(this.localThumb).width('100%').height('100%')
            .objectFit(this.item.isDir ? ImageFit.Cover : ImageFit.Contain)
        } else {
          Column() {
            Image(this.item.isDir ? $r('app.media.ic_folder') : $r('app.media.ic_play'))
              .width(28).height(28)
              .fillColor(this.item.isDir
                ? FolderTints.of(this.item.name, this.isDark).icon
                : AppTheme.colors(this.isDark).textSecondary)
              .opacity(this.item.isDir ? 1 : 0.45)
          }.width('100%').height('100%').justifyContent(FlexAlign.Center)
          .backgroundColor(this.item.isDir
            ? FolderTints.of(this.item.name, this.isDark).bg
            : AppTheme.colors(this.isDark).surfaceAlt)
        }
        if (!this.item.isDir && !this.item.playable) {
          Text('不支持').fontSize(Type.Badge).fontColor(Color.White).backgroundColor('#c33')
            .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(4)
            .position({ x: this.selectable ? 34 : 6, y: 6 })
        }
        if (this.selectable && !this.item.isDir) {
          Text(this.selected ? '✓' : '')
            .fontSize(this.selected ? 16 : 12)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.colors(this.isDark).onAccent)
            .width(26).height(26).textAlign(TextAlign.Center)
            .backgroundColor(this.selected ? AppTheme.colors(this.isDark).accent : '#66000000')
            .border({ width: 1.5, color: Color.White })
            .borderRadius(13).position({ x: 6, y: 6 })
        }
        if (this.isNew) {
          Text('NEW').fontSize(Type.Badge).fontColor(AppTheme.colors(this.isDark).onAccent)
            .backgroundColor(AppTheme.colors(this.isDark).accent)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(4)
            .position({ x: '78%', y: 6 })
        }
        if (this.durationMs() > 0) {
          Text(TimeFormat.duration(this.durationMs())).fontSize(Type.Badge).fontColor(Color.White)
            .backgroundColor('#66000000').padding({ left: 4, right: 4 }).borderRadius(2)
            .position({ x: 6, y: '75%' })
        }
        if (this.item.isDir) {
          // Slight scrim keeps the folder glyph legible over any frame without
          // desaturating the cover the way a heavier overlay would.
          Column()
            .width('100%').height('100%')
            .backgroundColor('#1A000000')
            .hitTestBehavior(HitTestMode.None)
          Column() {
            Blank()
            Row() {
              Image($r('app.media.ic_folder')).width(12).height(12).fillColor(Color.White)
            }
            .width(20).height(20).borderRadius(6)
            .justifyContent(FlexAlign.Center)
            .backgroundColor('#B314171D')
          }
          .width('100%').height('100%').padding(6)
          .alignItems(HorizontalAlign.Start)
          .hitTestBehavior(HitTestMode.None)
        }
        }
        .width(this.item.isDir ? 'calc(100% - 4vp)' : '100%')
        .height(this.item.isDir ? 'calc(100% - 4vp)' : '100%')
        // Dark backing so the pillarbox bars around a vertical cover read as
        // intentional letterboxing rather than an empty/missing image.
        .borderRadius(8).clip(true).backgroundColor('#111111')
        if (this.selectable && !this.item.isDir && !this.selected) {
          // Dim the unselected covers so the accent-bordered selection stands
          // out at a glance on busy thumbnails.
          Column()
            .width('100%').height('100%')
            .backgroundColor('#33000000')
            .borderRadius(10)
            .hitTestBehavior(HitTestMode.None)
        }
        if (this.selectable && !this.item.isDir && this.selected) {
          Column()
            .width('100%').height('100%')
            .border({ width: 3, color: AppTheme.colors(this.isDark).accent })
            .borderRadius(10)
            .hitTestBehavior(HitTestMode.None)
        }
      }
      .width('100%').aspectRatio(16 / 9)

      Text(this.item.name).fontSize(13)
        .fontColor(this.selectable && this.selected
          ? AppTheme.colors(this.isDark).accent
          : AppTheme.colors(this.isDark).textPrimary)
        .fontWeight(this.selectable && this.selected ? FontWeight.Medium : FontWeight.Normal)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%').margin({ top: 6 })
      Text(this.subtitle())
        .fontSize(Type.Meta).fontColor(AppTheme.colors(this.isDark).textSecondary).width('100%').maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.progressRatio > 0) {
        Progress({ value: this.progressRatio * 100, total: 100, type: ProgressType.Linear })
          .width('100%').height(3).constraintSize({ maxWidth: 180 })
          .color(AppTheme.colors(this.isDark).accent)
          .backgroundColor(AppTheme.colors(this.isDark).divider)
        Text(this.progressLabel).fontSize(10)
          .fontColor(AppTheme.colors(this.isDark).textSecondary).width('100%').maxLines(1)
      }
    }
    .width('100%')
    .onClick(() => this.onOpen())
    .priorityGesture(LongPressGesture({ repeat: false }).onAction(() => this.onLongPress()))
  }
}
