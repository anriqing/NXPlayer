import { SubtitleBackground, SubtitleColor } from '../service/library/AppSettings';

// Renders the active subtitle text inside the player's full-screen Stack. It
// never consumes touches so player gesture handling stays intact.
@Component
export struct SubtitleOverlay {
  @Prop text: string = '';
  @Prop fontVp: number = 20;
  @Prop colorValue: SubtitleColor = 'white';
  // Named outlineEnabled/backgroundMode because CustomComponent already
  // declares outline() and background() attribute methods.
  @Prop outlineEnabled: boolean = true;
  @Prop backgroundMode: SubtitleBackground = 'translucent';
  @Prop bottomVp: number = 40;

  private textColor(): string {
    return this.colorValue === 'yellow' ? '#FFFFE066' : '#FFFFFFFF';
  }

  private backgroundColorValue(): string {
    if (this.backgroundMode === 'none') {
      return '#00000000';
    }
    if (this.backgroundMode === 'black') {
      return '#CC000000';
    }
    return '#80000000';
  }

  build() {
    if (this.text !== '') {
      Column() {
        Text(this.text)
          .fontSize(this.fontVp)
          .fontColor(this.textColor())
          .textAlign(TextAlign.Center)
          .textShadow(this.outlineEnabled ? { radius: 2, color: '#E6000000', offsetX: 0, offsetY: 1 } : {
            radius: 0, color: '#00000000', offsetX: 0, offsetY: 0
          })
      }
      .width('90%')
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 4, right: 4, top: 2, bottom: 2 })
      .backgroundColor(this.backgroundColorValue())
      .borderRadius(4)
      .position({ bottom: this.bottomVp, left: '5%' })
      .hitTestBehavior(HitTestMode.None)
    }
  }
}
