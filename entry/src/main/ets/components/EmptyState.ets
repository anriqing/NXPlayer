@Component
export struct EmptyState {
  @Prop title: string = '';
  @Prop hint: string = '';

  build() {
    Column({ space: 8 }) {
      Text(this.title).fontSize(18).fontWeight(FontWeight.Medium)
      Text(this.hint).fontSize(14).fontColor('#888')
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}
