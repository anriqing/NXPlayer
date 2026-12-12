import { AppTheme } from '../service/theme/AppTheme';
import { Type, Control } from '../common/Typography';

@Component
export struct EmptyState {
  @Prop title: string = '';
  @Prop hint: string = '';
  @Prop actionText: string = '';
  onAction: () => void = () => {};
  @StorageProp('isDark') isDark: boolean = false;

  build() {
    Column({ space: 10 }) {
      Image($r('app.media.ic_play')).width(36).height(36)
        .fillColor(AppTheme.colors(this.isDark).textSecondary)
        .opacity(0.35)
      Text(this.title).fontSize(Type.Section).fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.colors(this.isDark).textPrimary)
      Text(this.hint).fontSize(Type.Body).fontColor(AppTheme.colors(this.isDark).textSecondary)
      if (this.actionText !== '') {
        Button(this.actionText)
          .height(Control.Row)
          .fontSize(Type.Body)
          .margin({ top: 4 })
          .backgroundColor(AppTheme.colors(this.isDark).accent)
          .fontColor(AppTheme.colors(this.isDark).onAccent)
          .onClick(() => this.onAction())
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}
