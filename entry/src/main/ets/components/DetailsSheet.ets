import { RecentEntry } from '../model/Types';

// Action sheet shown on long-press of a recently-added entry. The page owns all
// behavior; this component only renders file info and forwards taps.
@Component
export struct DetailsSheet {
  entry: RecentEntry = {
    key: '', sourceId: '', path: '', name: '', size: 0, firstSeen: 0, lastSeen: 0
  };
  compatText: string = '';
  onPlay: () => void = () => {};
  onPickCover: () => void = () => {};
  onRestore: () => void = () => {};
  onHide: () => void = () => {};

  build() {
    Column({ space: 10 }) {
      Text(this.entry.name).fontSize(16).maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(`${(this.entry.size / 1048576).toFixed(0)} MB`).fontSize(12).fontColor('#888')
      if (this.compatText !== '') {
        Text(this.compatText).fontSize(11).fontColor('#666').maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      Button('播放').width('100%').onClick(() => this.onPlay())
      Button('设为封面').width('100%').onClick(() => this.onPickCover())
      Button('恢复默认封面').width('100%').onClick(() => this.onRestore())
      Button('隐藏此条').width('100%').onClick(() => this.onHide())
    }
    .padding(20).width('90%').backgroundColor(Color.White).borderRadius(12)
  }
}
