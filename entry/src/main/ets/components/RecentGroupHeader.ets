@Component
export struct RecentGroupHeader {
  @Prop title: string = '';

  build() {
    Text(this.title).fontSize(14).fontColor('#888').width('100%').padding({ left: 16, top: 12, bottom: 6 })
  }
}
