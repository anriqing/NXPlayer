import { AppTheme, ThemeColors } from '../service/theme/AppTheme';
import { TrackOption, codecLabel } from '../service/play/TrackMapper';

@Component
export struct AudioTrackSheet {
  @Prop tracks: TrackOption[] = [];
  @Prop activeIndex: number = -1;
  onPick: (index: number) => void = (index: number) => {};
  onClose: () => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colors(true);
  }

  private trackLabel(track: TrackOption): string {
    const parts: string[] = [];
    if (track.name.length > 0) {
      parts.push(track.name);
    }
    const codec = codecLabel(track.mime);
    if (codec.length > 0) {
      parts.push(codec);
    }
    if (track.channels !== undefined && track.channels > 0) {
      parts.push(`${track.channels} 声道`);
    }
    return parts.length > 0 ? parts.join(' · ') : `音轨 ${track.index + 1}`;
  }

  private isActive(track: TrackOption): boolean {
    if (this.activeIndex >= 0) {
      return track.index === this.activeIndex;
    }
    return track.selected;
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Row({ space: 10 }) {
          Text('音轨')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.colors().textPrimary)
            .layoutWeight(1)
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

        if (this.tracks.length === 0) {
          Text('未发现音轨')
            .fontSize(13)
            .fontColor(this.colors().textSecondary)
            .width('100%')
            .padding(10)
        } else {
          Column() {
            ForEach(this.tracks, (track: TrackOption) => {
              Row() {
                Text(this.trackLabel(track))
                  .fontSize(14)
                  .fontColor(this.isActive(track) ? this.colors().accentText : this.colors().textPrimary)
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (this.isActive(track)) {
                  Text('✓').fontSize(14).fontColor(this.colors().accentText)
                }
              }
              .width('100%')
              .padding(10)
              .backgroundColor(this.isActive(track) ? this.colors().accentSoft : '#00000000')
              .borderRadius(6)
              .onClick(() => this.onPick(track.index))
            }, (track: TrackOption) => `audio-${track.index}`)
          }
          .width('100%')
        }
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
