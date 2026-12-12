import { TimeFormat } from '../utils/TimeFormat';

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
          Button('倍速').onClick(() => this.onSpeed(1.5))
          Button('比例').onClick(() => this.onScale())
          Button('⋮').onClick(() => this.onMore())
        }.width('100%').padding(12)
        Blank()
        Row({ space: 8 }) {
          Text(TimeFormat.duration(this.positionMs)).fontSize(12).fontColor(Color.White)
          Slider({ value: this.positionMs, min: 0, max: Math.max(1, this.durationMs) })
            .layoutWeight(1)
            .onChange((value: number, mode: SliderChangeMode) => {
              if (mode === SliderChangeMode.Begin) {
                this.onSeekStateChange(true);
              }
              this.onSeek(value);
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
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
