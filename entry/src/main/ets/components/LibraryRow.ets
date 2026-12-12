import { AppContext } from '../common/AppContext';
import { mediaKey } from '../common/MediaKeys';
import { AppTheme } from '../service/theme/AppTheme';

// Row used by history and favorites: thumbnail or cover on the left, metadata
// and progress on the right.
@Component
export struct LibraryRow {
  sourceId: string = '';
  path: string = '';
  name: string = '';
  sourceLabel: string = '';
  progressRatio: number = 0;
  progressLabel: string = '';
  onOpen: () => void = () => {};
  onRemove: () => void = () => {};
  @State imageUri: string = '';
  @StorageProp('isDark') isDark: boolean = false;

  aboutToAppear(): void {
    this.resolveImage().catch((err: Error) => {
      console.warn(`解析封面失败: ${err.message}`);
    });
  }

  private async resolveImage(): Promise<void> {
    const cover = AppContext.cover.coverUri(mediaKey(this.sourceId, this.path));
    if (cover !== '') {
      this.imageUri = cover;
      return;
    }
    this.imageUri = await AppContext.thumb.cachedPath(this.sourceId, this.path);
  }

  build() {
    Row({ space: 12 }) {
      Stack() {
        if (this.imageUri !== '') {
          Image(this.imageUri).width('100%').height('100%').objectFit(ImageFit.Contain)
        } else {
          Column() {
            Text('🎬').fontSize(24)
          }.width('100%').height('100%').justifyContent(FlexAlign.Center)
        }
      }
      .width(112).height(63)
      .backgroundColor('#111111')
      .borderRadius(6)
      .clip(true)

      Column({ space: 4 }) {
        Text(this.name).fontSize(15)
          .fontColor(AppTheme.colors(this.isDark).textPrimary)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        Text(`${this.sourceLabel} · ${this.path}`).fontSize(11)
          .fontColor(AppTheme.colors(this.isDark).textSecondary).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        if (this.progressRatio > 0) {
          Progress({ value: this.progressRatio * 100, total: 100, type: ProgressType.Linear })
            .width('100%').height(3).color(AppTheme.colors(this.isDark).accent)
        }
        if (this.progressLabel !== '') {
          Text(this.progressLabel).fontSize(11)
            .fontColor(AppTheme.colors(this.isDark).textSecondary).width('100%')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Button('移除')
        .fontSize(11)
        .height(28)
        .backgroundColor(AppTheme.colors(this.isDark).surfaceAlt)
        .fontColor(AppTheme.colors(this.isDark).danger)
        .hitTestBehavior(HitTestMode.Block)
        .onClick(() => this.onRemove())
    }
    .width('100%')
    .padding(10)
    .onClick(() => this.onOpen())
  }
}
