// Center overlay used for gesture feedback and buffering hints. It never
// consumes touches; the player page owns its visibility timer.
@Component
export struct PlayerOsd {
  @Prop mode: string = 'none';
  @Prop text: string = '';
  @Prop percent: number = -1;

  private symbol(): string {
    if (this.mode === 'seek') {
      return '⇢';
    }
    if (this.mode === 'brightness') {
      return '☀';
    }
    if (this.mode === 'volume') {
      return '🔊';
    }
    if (this.mode === 'speed') {
      return '×2';
    }
    if (this.mode === 'play') {
      return '⏯';
    }
    if (this.mode === 'orientation') {
      return '⟳';
    }
    return '';
  }

  build() {
    if (this.mode !== 'none') {
      Column({ space: 6 }) {
        Text(this.symbol()).fontSize(28).fontColor(Color.White)
        if (this.percent >= 0) {
          Text(`${Math.round(this.percent)}%`).fontSize(16).fontColor(Color.White)
        }
        if (this.text !== '') {
          Text(this.text).fontSize(14).fontColor(Color.White)
        }
      }
      .padding({ left: 20, right: 20, top: 14, bottom: 14 })
      .backgroundColor('#B3000000')
      .borderRadius(12)
      .hitTestBehavior(HitTestMode.None)
    }
  }
}
