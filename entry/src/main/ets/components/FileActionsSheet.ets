import { MediaItem } from '../model/Types';
import { AppTheme } from '../service/theme/AppTheme';

// Long-press action sheet for a library item. The page owns all behavior and
// decides which entries are enabled.
@Component
export struct FileActionsSheet {
  item: MediaItem = { sourceId: '', path: '', name: '', size: 0, isDir: false, playable: false };
  isFavorite: boolean = false;
  canWrite: boolean = true;
  canShare: boolean = false;
  onPlay: () => void = () => {};
  onInfo: () => void = () => {};
  onRename: () => void = () => {};
  onDelete: () => void = () => {};
  onSetCover: () => void = () => {};
  onToggleFavorite: () => void = () => {};
  onEnqueue: () => void = () => {};
  onCopyPath: () => void = () => {};
  onShare: () => void = () => {};
  onClose: () => void = () => {};
  @StorageProp('isDark') isDark: boolean = false;

  build() {
    Column({ space: 8 }) {
      Text(this.item.name).fontSize(15).fontWeight(FontWeight.Bold)
        .fontColor(AppTheme.colors(this.isDark).textPrimary)
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(`${(this.item.size / 1048576).toFixed(0)} MB`)
        .fontSize(11).fontColor(AppTheme.colors(this.isDark).textSecondary).width('100%')
      if (this.item.playable) {
        Button('播放').width('100%').onClick(() => this.onPlay())
      }
      Button('视频信息').width('100%').onClick(() => this.onInfo())
      Button(this.isFavorite ? '取消收藏' : '加入收藏').width('100%')
        .onClick(() => this.onToggleFavorite())
      Button('加入播放队列').width('100%').onClick(() => this.onEnqueue())
      Button('设为封面').width('100%').onClick(() => this.onSetCover())
      Button('复制路径').width('100%').onClick(() => this.onCopyPath())
      if (this.canShare) {
        Button('分享').width('100%').onClick(() => this.onShare())
      }
      if (this.canWrite) {
        Button('重命名').width('100%').onClick(() => this.onRename())
        Button('删除').width('100%')
          .backgroundColor(AppTheme.colors(this.isDark).surfaceAlt)
          .fontColor(AppTheme.colors(this.isDark).danger)
          .onClick(() => this.onDelete())
      }
      Button('取消').width('100%').onClick(() => this.onClose())
    }
    .padding(20)
    .width('88%')
    .backgroundColor(AppTheme.colors(this.isDark).surface)
    .borderRadius(12)
    .constraintSize({ maxHeight: '86%' })
  }
}
