import { MediaItem } from '../model/Types';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';
import { Type } from '../common/Typography';
import { FolderTints } from '../utils/FolderTints';
import { TimeFormat } from '../utils/TimeFormat';
import { MediaSource } from '../service/media/MediaSource';
import { FolderCoverLoader } from '../service/library/FolderCoverLoader';

// Compact row used by the tablet list mode: a tinted folder block or a video
// glyph, the name, and one metadata line. Long names get the full column width
// instead of being truncated like the grid tiles.
@Component
export struct BrowseListRow {
  item: MediaItem = { sourceId: '', path: '', name: '', size: 0, isDir: false, playable: false };
  isNew: boolean = false;
  @Prop selectable: boolean = false;
  @Prop selected: boolean = false;
  progressRatio: number = 0;
  progressLabel: string = '';
  onOpen: () => void = () => {};
  onLongPress: () => void = () => {};
  source: MediaSource | undefined = undefined;
  @StorageProp('isDark') isDark: boolean = false;
  @State coverUri: string = '';
  private active: boolean = true;

  aboutToAppear(): void {
    this.active = true;
    if (!this.item.isDir) {
      return;
    }
    FolderCoverLoader.load(this.source, this.item.sourceId, this.item.path, (uri: string) => {
      if (this.active) {
        this.coverUri = uri;
      }
    });
  }

  aboutToDisappear(): void {
    this.active = false;
  }

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }

  private meta(): string {
    const mtime: number = this.item.mtime ?? 0;
    if (this.item.isDir) {
      return mtime > 0 ? TimeFormat.date(mtime) : '文件夹';
    }
    const size = `${Math.max(0, Math.round(this.item.size / 1048576))} MB`;
    return mtime > 0 ? `${size}  ${TimeFormat.date(mtime)}` : size;
  }

  build() {
    Row({ space: 10 }) {
      if (this.selectable && !this.item.isDir) {
        Text(this.selected ? '✓' : '')
          .fontSize(this.selected ? 14 : 11)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.selected ? this.colors().onAccent : this.colors().textSecondary)
          .width(24).height(24).textAlign(TextAlign.Center)
          .backgroundColor(this.selected ? this.colors().accent : 'transparent')
          .border({
            width: 1.5,
            color: this.selected ? this.colors().accent : this.colors().textSecondary
          })
          .borderRadius(12)
      }

      if (this.item.isDir) {
        // Same stacked-sheet metaphor as the grid, scaled down to the row.
        Stack({ alignContent: Alignment.TopStart }) {
          Row()
            .width(40).height(40).borderRadius(10)
            .backgroundColor(this.colors().surfaceAlt)
          if (this.coverUri !== '') {
            Image(this.coverUri).width(37).height(37)
              .objectFit(ImageFit.Cover).borderRadius(8).clip(true)
          } else {
            Row() {
              Image($r('app.media.ic_folder')).width(18).height(18)
                .fillColor(FolderTints.of(this.item.name, this.isDark).icon)
            }
            .width(37).height(37).borderRadius(8)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(FolderTints.of(this.item.name, this.isDark).bg)
          }
        }
        .width(40).height(40)
      } else {
        Row() {
          Image($r('app.media.ic_play')).width(18).height(18)
            .fillColor(this.colors().textSecondary).opacity(0.7)
        }
        .width(40).height(40).borderRadius(10)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.colors().surfaceAlt)
      }

      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(this.item.name).fontSize(Type.Title)
            .fontColor(this.selected ? this.colors().accent : this.colors().textPrimary)
            .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          if (this.isNew) {
            Text('NEW').fontSize(Type.Badge).fontColor(AppTheme.colors(this.isDark).onAccent)
              .backgroundColor(AppTheme.colors(this.isDark).accent)
              .padding({ left: 4, right: 4, top: 1, bottom: 1 }).borderRadius(4)
          }
        }.width('100%')
        Text(this.progressLabel === '' ? this.meta() : `${this.meta()}  ${this.progressLabel}`)
          .fontSize(Type.Meta).fontColor(this.colors().textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        if (this.progressRatio > 0) {
          Progress({ value: this.progressRatio * 100, total: 100, type: ProgressType.Linear })
            .width('100%').height(3).constraintSize({ maxWidth: 140 })
            .color(this.colors().accent).backgroundColor(this.colors().divider)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.item.isDir) {
        Image($r('app.media.ic_chevron')).width(14).height(14)
          .fillColor(this.colors().textSecondary).opacity(0.7)
      } else if (!this.item.playable) {
        Text('不支持').fontSize(Type.Badge).fontColor(this.colors().danger)
      }
    }
    .width('100%')
    .height(64)
    .padding({ left: 10, right: 12 })
    .borderRadius(10)
    .border({
      width: this.selectable && this.selected ? 1.5 : 0,
      color: this.colors().accent
    })
    .backgroundColor(this.selectable && this.selected ? this.colors().surfaceAlt : this.colors().surface)
    .onClick(() => this.onOpen())
    .priorityGesture(LongPressGesture({ repeat: false }).onAction(() => this.onLongPress()))
  }
}
