import { HistoryEntry } from '../model/Types';
import { AppContext } from '../common/AppContext';
import { mediaKey } from '../common/MediaKeys';
import { ratioOf, remainingLabel } from '../utils/WatchProgress';
import { AppTheme } from '../service/theme/AppTheme';
import { Type } from '../common/Typography';

// Horizontal "continue watching" tile: cover or cached thumbnail, progress bar
// and remaining time. It never opens a media source; an uncached item keeps a
// placeholder instead of blocking the home page on SMB.
@Component
export struct ContinueCard {
  entry: HistoryEntry = {
    sourceId: '', path: '', name: '', size: 0, positionMs: 0, durationMs: 0, updatedAt: 0
  };
  onOpen: () => void = () => {};
  @State imageUri: string = '';
  @StorageProp('isDark') isDark: boolean = false;

  aboutToAppear(): void {
    this.resolveImage().catch((err: Error) => {
      console.warn(`解析继续观看封面失败: ${err.message}`);
    });
  }

  private async resolveImage(): Promise<void> {
    const cover = AppContext.cover.coverUri(mediaKey(this.entry.sourceId, this.entry.path));
    if (cover !== '') {
      this.imageUri = cover;
      return;
    }
    this.imageUri = await AppContext.thumb.cachedPath(this.entry.sourceId, this.entry.path);
  }

  build() {
    Column({ space: 6 }) {
      Stack() {
        if (this.imageUri !== '') {
          Image(this.imageUri).width('100%').height('100%').objectFit(ImageFit.Contain)
        } else {
          Column() {
            Text('🎬').fontSize(30)
          }.width('100%').height('100%').justifyContent(FlexAlign.Center)
        }
        Column() {
          Blank()
          Progress({
            value: ratioOf(this.entry.positionMs, this.entry.durationMs) * 100,
            total: 100,
            type: ProgressType.Linear
          })
            .width('100%').height(3).color(AppTheme.colors(this.isDark).accent)
        }.width('100%').height('100%')
        Column() {
          Row() {
            Blank()
            Text(remainingLabel(this.entry.positionMs, this.entry.durationMs))
              .fontSize(Type.Badge).fontColor('#F3ECDF')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor('#B314171D').borderRadius(4)
          }.width('100%')
          Blank()
        }.width('100%').height('100%').padding(6)
      }
      .width(220).height(124)
      .backgroundColor('#111111')
      .borderRadius(8)
      .clip(true)

      Text(this.entry.name).fontSize(Type.Body)
        .fontColor(AppTheme.colors(this.isDark).textPrimary)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width(220)
    }
    .width(220)
    .onClick(() => this.onOpen())
  }
}
