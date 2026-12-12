import { AppContext } from '../common/AppContext';
import { Paths } from '../common/Constants';
import { MediaSourceFactory } from '../service/media/MediaSourceFactory';
import { SmbClientFactory } from '../service/smb/SmbClientFactory';
import { RecentIndexStore } from '../service/library/RecentIndexStore';

// Per-source settings, pushed from the sources list (long press). Also shows the
// global thumbnail cache size and lets the user clear it.
@Component
export struct SettingsPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State cacheSize: number = 0;
  @State version: string = '1.0.0';
  @State label: string = '';
  sourceId: string = '';
  @State deleting: boolean = false;

  async aboutToAppear(): Promise<void> {
    this.cacheSize = await AppContext.thumb.cacheSize();
    const source = AppContext.sourceStore.get(this.sourceId);
    if (source !== undefined) {
      this.label = source.label;
    }
  }

  // Tells the sources list (still mounted under this route) to re-read the
  // store after a mutation made here.
  private notifySourcesChanged(): void {
    AppStorage.setOrCreate('sourcesRefreshToken', Date.now());
  }

  // Deleting a source must leave nothing behind that could resurface later:
  // cached clients, the SMB session, stored credentials, the browse cache, the
  // recent index JSON and the source's custom covers. Every step is
  // best-effort so one failure cannot block removing the source entry itself.
  private async deleteSource(): Promise<void> {
    if (this.deleting) {
      return;
    }
    this.deleting = true;
    const id = this.sourceId;
    try {
      MediaSourceFactory.drop(id);
    } catch (e) {
      console.warn(`删除来源: 释放媒体缓存失败: ${e}`);
    }
    try {
      await SmbClientFactory.drop(id);
    } catch (e) {
      console.warn(`删除来源: 断开 SMB 会话失败: ${e}`);
    }
    try {
      await AppContext.credentials.remove(id);
    } catch (e) {
      console.warn(`删除来源: 删除凭据失败: ${e}`);
    }
    try {
      AppContext.libraryStore.invalidate(id);
    } catch (e) {
      console.warn(`删除来源: 清空目录缓存失败: ${e}`);
    }
    try {
      const files = AppContext.ctx?.filesDir ?? '';
      if (files !== '') {
        new RecentIndexStore(`${files}/${Paths.RECENT_DIR}`).remove(id);
      }
    } catch (e) {
      console.warn(`删除来源: 删除最近索引失败: ${e}`);
    }
    try {
      AppContext.cover.removeBySource(id);
    } catch (e) {
      console.warn(`删除来源: 删除封面失败: ${e}`);
    }
    try {
      AppContext.historyStore.removeBySource(id);
      AppContext.historyStore.save();
    } catch (e) {
      console.warn(`删除来源: 删除播放历史失败: ${e}`);
    }
    try {
      AppContext.sourceStore.remove(id);
    } catch (e) {
      console.warn(`删除来源: 写入来源列表失败: ${e}`);
    }
    const errors: string[] = AppStorage.get<string[]>('sourceErrors') ?? [];
    if (errors.includes(id)) {
      AppStorage.setOrCreate('sourceErrors', errors.filter((sid: string) => sid !== id));
    }
    this.deleting = false;
    this.notifySourcesChanged();
    this.pathStack.pop();
  }

  private clearCache(): void {
    AppContext.thumb.cleanup(0).then(async () => {
      this.cacheSize = await AppContext.thumb.cacheSize();
      this.getUIContext().getPromptAction().showToast({ message: '缓存已清理' });
    }).catch((err: Error) => {
      console.warn(`清理缓存失败: ${err.message}`);
      this.getUIContext().getPromptAction().showToast({ message: '清理失败，请重试' });
    });
  }

  build() {
    NavDestination() {
      Column({ space: 16 }) {
        Row({ space: 8 }) {
          Button('←').onClick(() => this.pathStack.pop())
          Text('设置').fontSize(20).fontWeight(FontWeight.Bold).layoutWeight(1)
        }.width('100%').padding(12)

        Row({ space: 12 }) {
          Text('缩略图缓存').fontSize(16)
          Blank()
          Text(`${(this.cacheSize / 1048576).toFixed(1)} MB`).fontSize(14).fontColor('#888')
          Button('清理').onClick(() => this.clearCache())
        }.width('100%').padding({ left: 16, right: 16 })

        if (this.sourceId !== '') {
          Divider().color('#e5e5e5')
          Row({ space: 8 }) {
            TextInput({ text: this.label, placeholder: '显示名称' })
              .layoutWeight(1)
              .onChange((value: string) => this.label = value)
            Button('保存名称').onClick(() => {
              if (this.label.trim() === '') {
                return;
              }
              AppContext.sourceStore.rename(this.sourceId, this.label);
              this.notifySourcesChanged();
              this.getUIContext().getPromptAction().showToast({ message: '已保存' });
            })
          }.width('100%').padding({ left: 16, right: 16 })
          Button('禁用此来源')
            .width('90%')
            .onClick(() => {
              AppContext.sourceStore.setEnabled(this.sourceId, false);
              this.notifySourcesChanged();
              this.pathStack.pop();
            })
          Button('删除此来源')
            .width('90%')
            .backgroundColor('#f2f2f2')
            .fontColor('#c33')
            .enabled(!this.deleting)
            .onClick(() => {
              this.deleteSource().catch((err: Error) => {
                console.warn(`删除来源失败: ${err.message}`);
              });
            })
        }

        Blank()
        Text(`NXplayer ${this.version}`).fontSize(12).fontColor('#888').margin({ bottom: 16 })
      }.width('100%').height('100%')
    }.hideTitleBar(true)
  }
}
