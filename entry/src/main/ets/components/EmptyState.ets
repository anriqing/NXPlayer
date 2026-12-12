import { AppTheme } from '../service/theme/AppTheme';

@Component
export struct EmptyState {
  @Prop title: string = '';
  @Prop hint: string = '';
  @StorageProp('isDark') isDark: boolean = false;

  build() {
    Column({ space: 8 }) {
      Text(this.title).fontSize(18).fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.colors(this.isDark).textPrimary)
      Text(this.hint).fontSize(14).fontColor(AppTheme.colors(this.isDark).textSecondary)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}
