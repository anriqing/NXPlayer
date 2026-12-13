import { RecentEntry } from '../model/Types';
import { AppContext } from '../common/AppContext';
import { mediaKey } from '../common/MediaKeys';
import { TimeFormat } from '../utils/TimeFormat';
import { AppTheme } from '../service/theme/AppTheme';
import { Type } from '../common/Typography';

// Compact recently-added tile for the home page. Uses only cached covers and
// thumbnails so the home page never blocks on a network source.
@Component
export struct RecentMiniCard {
  entry: RecentEntry = {
    key: '', sourceId: '', path: '', name: '', size: 0, firstSeen: 0, lastSeen: 0
  };
  isNew: boolean = false;
  onOpen: () => void = () => {};
  @State imageUri: string = '';
  @StorageProp('isDark') isDark: boolean = false;

  aboutToAppear(): void {
    const cover = AppContext.cover.coverUri(mediaKey(this.entry.sourceId, this.entry.path));
    if (cover !== '') {
      this.imageUri = cover;
    } else {
      AppContext.thumb.cachedPath(this.entry.sourceId, this.entry.path).then((uri: string) => {
        this.imageUri = uri;
      }).catch((err: Error) => {
        console.warn(`解析最近添加缩略图失败: ${err.message}`);
      });
    }
  }

  build() {
    Column({ space: 4 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        if (this.imageUri !== '') {
          Image(this.imageUri).width('100%').height('100%').objectFit(ImageFit.Contain)
        } else {
          Column() {
            Image($r('app.media.ic_play')).width(24).height(24)
              .fillColor(AppTheme.colors(this.isDark).textSecondary).opacity(0.5)
          }.width('100%').height('100%').justifyContent(FlexAlign.Center)
        }
        if (this.isNew) {
          Text('NEW').fontSize(Type.Badge).fontColor(AppTheme.colors(this.isDark).onAccent)
            .backgroundColor(AppTheme.colors(this.isDark).accent)
            .padding({ left: 4, right: 4 }).borderRadius(3).margin(4)
        }
        if (this.entry.durationMs !== undefined && this.entry.durationMs > 0) {
          Text(TimeFormat.duration(this.entry.durationMs)).fontSize(Type.Badge).fontColor(Color.White)
            .backgroundColor('#66000000').padding({ left: 4, right: 4 }).borderRadius(2)
            .position({ x: 4, y: '72%' })
        }
      }
      .width(148).height(83)
      .backgroundColor('#111111')
      .borderRadius(6)
      .clip(true)

      Text(this.entry.name).fontSize(12)
        .fontColor(AppTheme.colors(this.isDark).textPrimary)
        .maxLines(1).width(148).textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width(148)
    .onClick(() => this.onOpen())
  }
}
