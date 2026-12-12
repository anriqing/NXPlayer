import { parseTimecode } from '../utils/Timecode';
import { AppTheme } from '../service/theme/AppTheme';

@Component
export struct TimecodeDialog {
  @Link show: boolean;
  durationMs: number = 0;
  onConfirm: (ms: number) => void = (ms: number) => {};
  onCancel: () => void = () => {};
  @State text: string = '';
  @State errorText: string = '';
  @StorageProp('isDark') isDark: boolean = false;

  private submit(): void {
    const ms = parseTimecode(this.text);
    if (ms === undefined) {
      this.errorText = '请输入 HH:MM:SS、MM:SS 或秒数';
      return;
    }
    if (ms < 0 || ms > this.durationMs) {
      this.errorText = '时间超出视频范围';
      return;
    }
    this.onConfirm(ms);
    this.show = false;
  }

  build() {
    Column({ space: 12 }) {
      Text('跳转到时间').fontSize(18).fontWeight(FontWeight.Bold)
        .fontColor(AppTheme.colors(this.isDark).textPrimary)
      TextInput({ text: this.text, placeholder: '例如 01:23:45' })
        .onChange((value: string) => {
          this.text = value;
          this.errorText = '';
        })
      if (this.errorText !== '') {
        Text(this.errorText).fontSize(12)
          .fontColor(AppTheme.colors(this.isDark).danger).width('100%')
      }
      Row({ space: 12 }) {
        Button('取消').layoutWeight(1).onClick(() => this.onCancel())
        Button('跳转').layoutWeight(1).onClick(() => this.submit())
      }.width('100%')
    }
    .padding(20)
    .width('86%')
    .backgroundColor(AppTheme.colors(this.isDark).surface)
    .borderRadius(12)
  }
}
