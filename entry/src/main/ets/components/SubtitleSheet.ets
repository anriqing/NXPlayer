import { AppTheme, ThemeColors } from '../service/theme/AppTheme';
import { TrackOption, codecLabel } from '../service/play/TrackMapper';

@Component
export struct SubtitleSheet {
  @Prop embeddedTracks: TrackOption[] = [];
  @Prop externalCandidates: string[] = [];
  @Prop activeKind: string = 'off';
  @Prop activePath: string = '';
  @Prop activeTrackIndex: number = -1;
  @Prop activeLocalLabel: string = '';
  @Prop offsetMs: number = 0;
  @Prop embeddedSystemRendered: boolean = false;
  @Prop embeddedSupported: boolean = true;
  onPickOff: () => void = () => {};
  onPickEmbedded: (index: number) => void = (index: number) => {};
  onPickExternal: (path: string) => void = (path: string) => {};
  onPickLocalFile: () => void = () => {};
  onOffsetDelta: (delta: number) => void = (delta: number) => {};
  onOffsetReset: () => void = () => {};
  onOpenStyleSettings: () => void = () => {};
  onClose: () => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colors(true);
  }

  private isEmbeddedLocked(): boolean {
    return this.embeddedSystemRendered && this.activeKind === 'embedded';
  }

  private offsetLabel(): string {
    const seconds = this.offsetMs / 1000;
    const sign = seconds < 0 ? '−' : '+';
    return `${sign}${Math.abs(seconds).toFixed(1)}s`;
  }

  private baseName(path: string): string {
    const slash = path.lastIndexOf('/');
    const backSlash = path.lastIndexOf('\\');
    const cut = slash > backSlash ? slash : backSlash;
    return cut >= 0 ? path.substring(cut + 1) : path;
  }

  private embeddedLabel(track: TrackOption): string {
    const parts: string[] = [];
    if (track.name.length > 0) {
      parts.push(track.name);
    }
    if (track.language.length > 0 && track.language !== track.name) {
      parts.push(track.language);
    }
    const codec = codecLabel(track.mime);
    if (codec.length > 0) {
      parts.push(codec);
    }
    return parts.length > 0 ? parts.join(' / ') : `字幕 ${track.index + 1}`;
  }

  private summaryLabel(): string {
    if (this.activeKind === 'embedded') {
      for (let i = 0; i < this.embeddedTracks.length; i++) {
        if (this.embeddedTracks[i].index === this.activeTrackIndex) {
          return this.embeddedTracks[i].name;
        }
      }
      return '内封字幕';
    }
    if (this.activeKind === 'external') {
      return this.activePath.length > 0 ? this.baseName(this.activePath) : '外挂字幕';
    }
    if (this.activeKind === 'localFile') {
      return this.activeLocalLabel.length > 0 ? this.activeLocalLabel : '本地字幕';
    }
    if (this.activeKind === 'auto') {
      return '自动';
    }
    return '关闭';
  }

  private showEmptyHint(): boolean {
    return this.embeddedSupported &&
      this.embeddedTracks.length === 0 &&
      this.externalCandidates.length === 0;
  }

  @Builder
  sectionHeader(title: string) {
    Text(title)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.colors().textSecondary)
      .width('100%')
  }

  @Builder
  rowLabel(text: string, active: boolean) {
    Text(text)
      .fontSize(14)
      .fontColor(active ? this.colors().accentText : this.colors().textPrimary)
      .layoutWeight(1)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Row({ space: 10 }) {
          Text('字幕')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.colors().textPrimary)
          Text(this.summaryLabel())
            .fontSize(12)
            .fontColor(this.colors().textSecondary)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Button('关闭', { type: ButtonType.Normal })
            .fontSize(13)
            .height(32)
            .backgroundColor(this.colors().surfaceAlt)
            .fontColor(this.colors().textPrimary)
            .borderRadius(8)
            .onClick(() => this.onClose())
        }
        .width('100%')

        Divider().color(this.colors().divider)

        this.sectionHeader('字幕轨道')

        Column() {
          Row() {
            this.rowLabel('关闭', this.activeKind === 'off')
            if (this.activeKind === 'off') {
              Text('✓').fontSize(14).fontColor(this.colors().accentText)
            }
          }
          .width('100%')
          .padding(10)
          .backgroundColor(this.activeKind === 'off' ? this.colors().accentSoft : '#00000000')
          .borderRadius(6)
          .onClick(() => this.onPickOff())

          if (this.embeddedSupported) {
            ForEach(this.embeddedTracks, (track: TrackOption) => {
              Row() {
                this.rowLabel(
                  this.embeddedLabel(track),
                  this.activeKind === 'embedded' && this.activeTrackIndex === track.index
                )
                if (this.activeKind === 'embedded' && this.activeTrackIndex === track.index) {
                  Text('✓').fontSize(14).fontColor(this.colors().accentText)
                }
              }
              .width('100%')
              .padding(10)
              .backgroundColor(
                this.activeKind === 'embedded' && this.activeTrackIndex === track.index
                  ? this.colors().accentSoft
                  : '#00000000'
              )
              .borderRadius(6)
              .onClick(() => this.onPickEmbedded(track.index))
            }, (track: TrackOption) => `embedded-${track.index}`)
          } else {
            Text('当前设备不支持内封字幕')
              .fontSize(12)
              .fontColor(this.colors().textSecondary)
              .width('100%')
              .padding(10)
          }

          ForEach(this.externalCandidates, (path: string) => {
            Row() {
              this.rowLabel(
                this.baseName(path),
                this.activeKind === 'external' && this.activePath === path
              )
              if (this.activeKind === 'external' && this.activePath === path) {
                Text('✓').fontSize(14).fontColor(this.colors().accentText)
              }
            }
            .width('100%')
            .padding(10)
            .backgroundColor(
              this.activeKind === 'external' && this.activePath === path
                ? this.colors().accentSoft
                : '#00000000'
            )
            .borderRadius(6)
            .onClick(() => this.onPickExternal(path))
          }, (path: string) => `external-${path}`)

          if (this.activeLocalLabel.length > 0) {
            Row() {
              this.rowLabel(this.activeLocalLabel, this.activeKind === 'localFile')
              if (this.activeKind === 'localFile') {
                Text('✓').fontSize(14).fontColor(this.colors().accentText)
              }
            }
            .width('100%')
            .padding(10)
            .backgroundColor(this.activeKind === 'localFile' ? this.colors().accentSoft : '#00000000')
            .borderRadius(6)
            .onClick(() => this.onPickLocalFile())
          }

          if (this.showEmptyHint()) {
            Text('未发现同名字幕，可放入同名 .srt/.ass 文件')
              .fontSize(12)
              .fontColor(this.colors().textSecondary)
              .width('100%')
              .padding(10)
          }
        }
        .width('100%')

        Button('选择其他字幕文件…', { type: ButtonType.Normal })
          .width('100%')
          .fontSize(14)
          .height(40)
          .backgroundColor(this.colors().surfaceAlt)
          .fontColor(this.colors().textPrimary)
          .borderRadius(8)
          .onClick(() => this.onPickLocalFile())

        Divider().color(this.colors().divider)

        this.sectionHeader('字幕设置')

        if (this.isEmbeddedLocked()) {
          Text('内封字幕由系统渲染，样式与偏移仅作用于外挂字幕')
            .fontSize(12)
            .fontColor(this.colors().textSecondary)
            .width('100%')
        }

        Row({ space: 8 }) {
          Button('−0.5s', { type: ButtonType.Normal })
            .layoutWeight(1)
            .fontSize(13)
            .height(36)
            .backgroundColor(this.colors().surfaceAlt)
            .fontColor(this.colors().textPrimary)
            .borderRadius(8)
            .enabled(!this.isEmbeddedLocked())
            .opacity(this.isEmbeddedLocked() ? 0.4 : 1)
            .onClick(() => this.onOffsetDelta(-500))
          Text(this.offsetLabel())
            .fontSize(13)
            .fontColor(this.isEmbeddedLocked() ? this.colors().textSecondary : this.colors().accentText)
            .textAlign(TextAlign.Center)
            .height(36)
            .layoutWeight(1)
            .backgroundColor(this.colors().surfaceAlt)
            .borderRadius(8)
            .opacity(this.isEmbeddedLocked() ? 0.4 : 1)
          Button('+0.5s', { type: ButtonType.Normal })
            .layoutWeight(1)
            .fontSize(13)
            .height(36)
            .backgroundColor(this.colors().surfaceAlt)
            .fontColor(this.colors().textPrimary)
            .borderRadius(8)
            .enabled(!this.isEmbeddedLocked())
            .opacity(this.isEmbeddedLocked() ? 0.4 : 1)
            .onClick(() => this.onOffsetDelta(500))
          Button('归零', { type: ButtonType.Normal })
            .layoutWeight(1)
            .fontSize(13)
            .height(36)
            .backgroundColor(this.colors().surfaceAlt)
            .fontColor(this.colors().textPrimary)
            .borderRadius(8)
            .enabled(!this.isEmbeddedLocked())
            .opacity(this.isEmbeddedLocked() ? 0.4 : 1)
            .onClick(() => this.onOffsetReset())
        }
        .width('100%')

        Button('字幕样式…', { type: ButtonType.Normal })
          .width('100%')
          .fontSize(14)
          .height(40)
          .backgroundColor(this.colors().accentSoft)
          .fontColor(this.colors().accentText)
          .borderRadius(8)
          .onClick(() => this.onOpenStyleSettings())
      }
      .width('100%')
      .padding(20)
      .alignItems(HorizontalAlign.Start)
    }
    .width('90%')
    .constraintSize({ maxHeight: '80%' })
    .backgroundColor('#CC111111')
    .borderRadius(12)
    .scrollBar(BarState.Auto)
  }
}
