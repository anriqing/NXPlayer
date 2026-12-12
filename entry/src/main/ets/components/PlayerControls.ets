import { TimeFormat } from '../utils/TimeFormat';

// Playback rates offered by the speed menu.
const SPEED_OPTIONS: number[] = [0.5, 0.75, 1, 1.25, 1.5, 2];

function speedLabel(value: number): string {
  return value === 1 ? '1.0×' : `${value}×`;
}

// Translucent overlay for the player: title/back bar, a seek slider flanked by
// elapsed/total labels, and the central transport buttons. All behavior is
// delegated to the callbacks so the page owns engine state. When locked, every
// control except the unlock button is removed so a stray tap cannot interfere.
@Component
export struct PlayerControls {
  @Prop title: string = '';
  @Prop positionMs: number = 0;
  @Prop durationMs: number = 1;
  @Prop playing: boolean = false;
  @Prop locked: boolean = false;
  @Prop currentSpeed: number = 1;
  @Prop previewUris: string[] = [];
  @Prop previewIntervalMs: number = 0;
  @Prop previewCount: number = 0;
  @State showSpeedMenu: boolean = false;
  @State scrubbing: boolean = false;
  onBack: () => void = () => {};
  onTogglePlay: () => void = () => {};
  onSeek: (ms: number) => void = () => {};
  onSeekStateChange: (dragging: boolean) => void = () => {};
  onJump: (deltaMs: number) => void = () => {};
  onSpeed: (speed: number) => void = () => {};
  onScale: () => void = () => {};
  onLock: () => void = () => {};
  onMore: () => void = () => {};
  onBackgroundTap: () => void = () => {};

  private previewRatio(): number {
    if (this.durationMs <= 0) {
      return 0.5;
    }
    return Math.max(0, Math.min(1, this.positionMs / this.durationMs));
  }

  private previewIndex(): number {
    if (this.previewIntervalMs <= 0) {
      return -1;
    }
    const raw = Math.floor(this.positionMs / this.previewIntervalMs);
    return Math.min(this.previewCount - 1, Math.max(0, raw));
  }

  private previewUri(): string {
    const index = this.previewIndex();
    return index >= 0 && index < this.previewUris.length ? this.previewUris[index] : '';
  }

  private previewTimeMs(): number {
    const index = this.previewIndex();
    return index >= 0 ? index * this.previewIntervalMs : this.positionMs;
  }

  build() {
    Column() {
      if (this.locked) {
        Button('解锁').onClick(() => this.onLock())
      } else {
        Row({ space: 12 }) {
          Button('←').onClick(() => this.onBack())
          Text(this.title).fontSize(16).fontColor(Color.White).layoutWeight(1)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Button('锁').onClick(() => this.onLock())
          Button('倍速').onClick(() => this.showSpeedMenu = !this.showSpeedMenu)
          Button('比例').onClick(() => this.onScale())
          Button('⋮').onClick(() => this.onMore())
        }.width('100%').padding(12)
        if (this.showSpeedMenu) {
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
            ForEach(SPEED_OPTIONS, (value: number) => {
              Button(speedLabel(value))
                .fontSize(13)
                .backgroundColor(this.currentSpeed === value ? '#2a7' : '#33FFFFFF')
                .margin(4)
                .onClick(() => {
                  this.showSpeedMenu = false;
                  this.onSpeed(value);
                })
            }, (value: number) => String(value))
          }
          .width('100%')
          .padding({ left: 12, right: 12 })
        }
        Blank()
        if (this.scrubbing && this.previewCount > 0 && this.previewIntervalMs > 0) {
          Row() {
            Blank().layoutWeight(Math.max(5, Math.min(95, this.previewRatio() * 100)))
            Column({ space: 2 }) {
              if (this.previewUri() !== '') {
                Image(this.previewUri()).width(160).height(90).objectFit(ImageFit.Contain)
              }
              Text(TimeFormat.duration(this.previewTimeMs())).fontSize(11).fontColor(Color.White)
            }
            .padding(4)
            .backgroundColor('#CC000000')
            .borderRadius(6)
            Blank().layoutWeight(Math.max(5, 100 - Math.min(95, this.previewRatio() * 100)))
          }.width('100%').padding({ left: 16, right: 16 })
        }
        Row({ space: 8 }) {
          Text(TimeFormat.duration(this.positionMs)).fontSize(12).fontColor(Color.White)
          Slider({ value: this.positionMs, min: 0, max: Math.max(1, this.durationMs) })
            .layoutWeight(1)
            .onChange((value: number, mode: SliderChangeMode) => {
              if (mode === SliderChangeMode.Begin) {
                this.scrubbing = true;
                this.onSeekStateChange(true);
              }
              this.onSeek(value);
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                this.scrubbing = false;
                this.onSeekStateChange(false);
              }
            })
          Text(TimeFormat.duration(this.durationMs)).fontSize(12).fontColor(Color.White)
        }.width('100%').padding({ left: 16, right: 16 })
        Row({ space: 24 }) {
          Button('«10').onClick(() => this.onJump(-10000))
          Button(this.playing ? '⏸' : '▶').onClick(() => this.onTogglePlay())
          Button('10»').onClick(() => this.onJump(10000))
        }.width('100%').justifyContent(FlexAlign.Center).padding(16)
      }
    }
    .width('100%').height('100%')
    .justifyContent(this.locked ? FlexAlign.Center : FlexAlign.Start)
    .backgroundColor('#66000000')
    .onClick(() => this.onBackgroundTap())
  }
}
