import { AppSettings } from '../service/library/AppSettings';
import { AppTheme } from '../service/theme/AppTheme';

// Custom playback speed picker (0.25x–4x in 0.25 steps) plus quick presets.
@Component
export struct SpeedDialog {
  @Link show: boolean;
  current: number = 1;
  onPick: (speed: number) => void = (speed: number) => {};
  onCancel: () => void = () => {};
  @State value: number = 1;
  @StorageProp('isDark') isDark: boolean = false;

  aboutToAppear(): void {
    this.value = this.current;
  }

  private label(value: number): string {
    return Math.abs(value - 1) < 0.001 ? '1.0×' : `${value.toFixed(2).replace(/0+$/, '')
      .replace(/\.$/, '')}×`;
  }

  build() {
    Column({ space: 12 }) {
      Text('播放速度').fontSize(18).fontWeight(FontWeight.Bold)
        .fontColor(AppTheme.colors(this.isDark).textPrimary)
      Text(this.label(this.value)).fontSize(24).fontColor(AppTheme.colors(this.isDark).accentText)
      Slider({
        value: this.value,
        min: AppSettings.MIN_SPEED,
        max: AppSettings.MAX_SPEED,
        step: AppSettings.SPEED_STEP
      })
        .width('100%')
        .onChange((value: number) => {
          this.value = Math.round(value / AppSettings.SPEED_STEP) * AppSettings.SPEED_STEP;
        })
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
        ForEach([0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4], (speed: number) => {
          Button(this.label(speed))
            .fontSize(12)
            .margin(4)
            .backgroundColor(Math.abs(this.value - speed) < 0.001 ? AppTheme.colors(this.isDark).accent
              : AppTheme.colors(this.isDark).surfaceAlt)
            .fontColor(Math.abs(this.value - speed) < 0.001 ? AppTheme.colors(this.isDark).onAccent
              : AppTheme.colors(this.isDark).textPrimary)
            .onClick(() => this.value = speed)
        }, (speed: number) => `${speed}`)
      }
      Row({ space: 12 }) {
        Button('取消').layoutWeight(1).onClick(() => this.onCancel())
        Button('确定').layoutWeight(1).onClick(() => {
          this.onPick(this.value);
          this.show = false;
        })
      }.width('100%')
    }
    .padding(20)
    .width('86%')
    .backgroundColor(AppTheme.colors(this.isDark).surface)
    .borderRadius(12)
  }
}
