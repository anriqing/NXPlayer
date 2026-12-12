import { RecentEntry } from '../model/Types';
import { AppTheme } from '../service/theme/AppTheme';

// Action sheet shown on long-press of a recently-added entry. The page owns all
// behavior; this component only renders file info and forwards taps.
@Component
export struct DetailsSheet {
  entry: RecentEntry = {
    key: '', sourceId: '', path: '', name: '', size: 0, firstSeen: 0, lastSeen: 0
  };
  compatText: string = '';
  isFavorite: boolean = false;
  onPlay: () => void = () => {};
  onInfo: () => void = () => {};
  onToggleFavorite: () => void = () => {};
  onPickCover: () => void = () => {};
  onRestore: () => void = () => {};
  onHide: () => void = () => {};
  @StorageProp('isDark') isDark: boolean = false;

  build() {
    Column({ space: 10 }) {
      Text(this.entry.name).fontSize(16)
        .fontColor(AppTheme.colors(this.isDark).textPrimary)
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(`${(this.entry.size / 1048576).toFixed(0)} MB`).fontSize(12)
        .fontColor(AppTheme.colors(this.isDark).textSecondary)
      if (this.compatText !== '') {
        Text(this.compatText).fontSize(11)
          .fontColor(AppTheme.colors(this.isDark).textSecondary).maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      Button('播放').width('100%').onClick(() => this.onPlay())
      Button('视频信息').width('100%').onClick(() => this.onInfo())
      Button(this.isFavorite ? '取消收藏' : '加入收藏').width('100%')
        .onClick(() => this.onToggleFavorite())
      Button('设为封面').width('100%').onClick(() => this.onPickCover())
      Button('恢复默认封面').width('100%').onClick(() => this.onRestore())
      Button('隐藏此条').width('100%').onClick(() => this.onHide())
    }
    .padding(20).width('90%')
    .backgroundColor(AppTheme.colors(this.isDark).surface).borderRadius(12)
  }
}
