import { AppContext } from '../common/AppContext';
import { mediaKey } from '../common/MediaKeys';
import { AppTheme } from '../service/theme/AppTheme';
import { Type, Control } from '../common/Typography';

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
            Image($r('app.media.ic_play')).width(24).height(24)
              .fillColor(AppTheme.colors(this.isDark).textSecondary).opacity(0.5)
          }.width('100%').height('100%').justifyContent(FlexAlign.Center)
        }
      }
      .width(96).height(54)
      .backgroundColor('#111111')
      .borderRadius(8)
      .clip(true)

      Column({ space: 4 }) {
        Text(this.name).fontSize(Type.Title)
          .fontColor(AppTheme.colors(this.isDark).textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        Text(`${this.sourceLabel} ${this.path}`).fontSize(Type.Meta)
          .fontColor(AppTheme.colors(this.isDark).textSecondary).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        if (this.progressRatio > 0) {
          Progress({ value: this.progressRatio * 100, total: 100, type: ProgressType.Linear })
            .width('100%').height(3).constraintSize({ maxWidth: 180 })
            .color(AppTheme.colors(this.isDark).accent)
            .backgroundColor(AppTheme.colors(this.isDark).divider)
        }
        if (this.progressLabel !== '') {
          Text(this.progressLabel).fontSize(Type.Meta)
            .fontColor(AppTheme.colors(this.isDark).textSecondary).width('100%')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Button('⋯')
        .fontSize(18)
        .fontColor(AppTheme.colors(this.isDark).textSecondary)
        .width(Control.Row).height(Control.Row)
        .backgroundColor('#00000000')
        .hitTestBehavior(HitTestMode.Block)
        .bindMenu([{ value: '删除', action: () => this.onRemove() }])
    }
    .width('100%')
    .padding(10)
    .onClick(() => this.onOpen())
  }
}
