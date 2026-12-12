// Translucent overlay for the player: title/back bar, a seek slider flanked by
// elapsed/total labels, and the central transport buttons. All behavior is
// delegated to the callbacks so the page owns engine state.
@Component
export struct PlayerControls {
  @Prop title: string = '';
  @Prop positionMs: number = 0;
  @Prop durationMs: number = 1;
  @Prop playing: boolean = false;
  onBack: () => void = () => {};
  onTogglePlay: () => void = () => {};
  onSeek: (ms: number) => void = () => {};
  onJump: (deltaMs: number) => void = () => {};

  build() {
    Column() {
      Row({ space: 12 }) {
        Button('←').onClick(() => this.onBack())
        Text(this.title).fontSize(16).fontColor(Color.White).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%').padding(12)
      Blank()
      Row({ space: 8 }) {
        Text(format(this.positionMs)).fontSize(12).fontColor(Color.White)
        Slider({ value: this.positionMs, min: 0, max: Math.max(1, this.durationMs) })
          .layoutWeight(1)
          .onChange((value: number) => this.onSeek(value))
        Text(format(this.durationMs)).fontSize(12).fontColor(Color.White)
      }.width('100%').padding({ left: 16, right: 16 })
      Row({ space: 24 }) {
        Button('«10').onClick(() => this.onJump(-10000))
        Button(this.playing ? '⏸' : '▶').onClick(() => this.onTogglePlay())
        Button('10»').onClick(() => this.onJump(10000))
      }.width('100%').justifyContent(FlexAlign.Center).padding(16)
    }
    .width('100%').height('100%')
    .backgroundColor('#66000000')
  }
}

function format(ms: number): string {
  const total = Math.floor(ms / 1000);
  const m = Math.floor(total / 60);
  const s = total % 60;
  return `${m}:${s < 10 ? '0' : ''}${s}`;
}
