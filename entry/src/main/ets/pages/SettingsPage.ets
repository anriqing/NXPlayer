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

  // Deleting a source must leave nothing behind that could resurface later:
  // cached clients, the SMB session, stored credentials, the browse cache, the
  // recent index JSON and the source's custom covers.
  private async deleteSource(): Promise<void> {
    if (this.deleting) {
      return;
    }
    this.deleting = true;
    const id = this.sourceId;
    try {
      MediaSourceFactory.drop(id);
      await SmbClientFactory.drop(id);
      await AppContext.credentials.remove(id);
      AppContext.libraryStore.invalidate(id);
      const files = AppContext.ctx?.filesDir ?? '';
      if (files !== '') {
        new RecentIndexStore(`${files}/${Paths.RECENT_DIR}`).remove(id);
      }
      AppContext.cover.removeBySource(id);
      AppContext.sourceStore.remove(id);
    } catch (e) {
      console.error(`SettingsPage: 删除来源失败: ${e}`);
      this.getUIContext().getPromptAction().showToast({ message: '删除失败，请重试' });
      return;
    } finally {
      this.deleting = false;
    }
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
              AppContext.sourceStore.rename(this.sourceId, this.label);
              this.getUIContext().getPromptAction().showToast({ message: '已保存' });
            })
          }.width('100%').padding({ left: 16, right: 16 })
          Button('禁用此来源')
            .width('90%')
            .onClick(() => {
              AppContext.sourceStore.setEnabled(this.sourceId, false);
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
