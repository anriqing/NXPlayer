import { AppTheme } from '../service/theme/AppTheme';

interface GestureGuideRow {
  gesture: string;
  effect: string;
}

const GUIDE_ROWS: GestureGuideRow[] = [
  { gesture: '单击画面', effect: '显示 / 隐藏控件' },
  { gesture: '双击左侧 / 中间 / 右侧', effect: '快退 / 暂停继续 / 快进（步长跟随设置）' },
  { gesture: '左右滑动', effect: '拖动进度' },
  { gesture: '左半屏上下滑', effect: '调节亮度' },
  { gesture: '右半屏上下滑', effect: '调节音量' },
  { gesture: '长按画面', effect: '2.0× 快放，松开恢复' },
  { gesture: '锁屏按钮（右上）', effect: '防止误触' }
];

// First-run / on-demand gesture reference overlay. The scrim blocks every touch
// reaching the player surface beneath; only the confirm button (or back)
// dismisses it.
@Component
export struct GestureGuide {
  onDismiss: () => void = () => {};

  build() {
    Column() {
      Scroll() {
        Column({ space: 10 }) {
          Text('播放手势')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFFFF')
            .width('100%')
          ForEach(GUIDE_ROWS, (row: GestureGuideRow) => {
            Row({ space: 10 }) {
              Text(row.gesture)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFFFF')
                .width('42%')
              Text(row.effect)
                .fontSize(13)
                .fontColor('#CCFFFFFF')
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }, (row: GestureGuideRow) => row.gesture)
          Text('可随时在 更多 → 手势引导 或 设置中重看')
            .fontSize(11)
            .fontColor('#B3FFFFFF')
            .width('100%')
            .margin({ top: 2 })
          Button('知道了', { type: ButtonType.Normal })
            .width('100%')
            .height(40)
            .fontSize(14)
            .fontColor(AppTheme.colors(true).onAccent)
            .backgroundColor(AppTheme.colors(true).accent)
            .borderRadius(8)
            .margin({ top: 4 })
            .onClick(() => this.onDismiss())
        }
        .width('100%')
        .padding(18)
        .alignItems(HorizontalAlign.Start)
        .backgroundColor('#E6111111')
        .borderRadius(14)
      }
      .width('92%')
      .constraintSize({ maxWidth: 380, maxHeight: '90%' })
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor('#99000000')
  }
}
