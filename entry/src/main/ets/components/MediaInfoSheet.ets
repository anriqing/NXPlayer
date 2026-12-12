import { AppTheme } from '../service/theme/AppTheme';

// Read-only media information panel shared by the player and the library.
@Component
export struct MediaInfoSheet {
  title: string = '';
  sourceLabel: string = '';
  path: string = '';
  fileSize: number = 0;
  durationMs: number = 0;
  videoWidth: number = 0;
  videoHeight: number = 0;
  container: string = '';
  videoCodec: string = '';
  audioCodec: string = '';
  bitrate: string = '';
  onCopyPath: () => void = () => {};
  onClose: () => void = () => {};
  @StorageProp('isDark') isDark: boolean = false;

  private text(value: string): string {
    return value === '' ? '未知' : value;
  }

  @Builder
  private row(label: string, value: string) {
    Row({ space: 10 }) {
      Text(label).fontSize(12).fontColor(AppTheme.colors(this.isDark).textSecondary).width(72)
      Text(this.text(value)).fontSize(13)
        .fontColor(AppTheme.colors(this.isDark).textPrimary).layoutWeight(1)
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%')
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text('视频信息').fontSize(18).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.colors(this.isDark).textPrimary).layoutWeight(1)
        Button('关闭').onClick(() => this.onClose())
      }.width('100%')
      this.row('名称', this.title)
      this.row('来源', this.sourceLabel)
      this.row('路径', this.path)
      this.row('容器', this.container)
      this.row('视频编码', this.videoCodec)
      this.row('音频编码', this.audioCodec)
      this.row('分辨率', this.videoWidth > 0 && this.videoHeight > 0
        ? `${this.videoWidth} × ${this.videoHeight}` : '')
      this.row('时长', this.durationMs > 0 ? this.formatTime(this.durationMs) : '')
      this.row('码率', this.bitrate)
      this.row('大小', this.fileSize > 0 ? `${(this.fileSize / 1048576).toFixed(1)} MB` : '')
      Button('复制路径').width('100%').onClick(() => this.onCopyPath())
    }
    .padding(20)
    .width('90%')
    .backgroundColor(AppTheme.colors(this.isDark).surface)
    .borderRadius(12)
    .constraintSize({ maxHeight: '86%' })
  }

  private formatTime(ms: number): string {
    const total = Math.floor(ms / 1000);
    const hours = Math.floor(total / 3600);
    const minutes = Math.floor((total % 3600) / 60);
    const seconds = total % 60;
    const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`;
    return hours > 0 ? `${hours}:${pad(minutes)}:${pad(seconds)}` : `${minutes}:${pad(seconds)}`;
  }
}
