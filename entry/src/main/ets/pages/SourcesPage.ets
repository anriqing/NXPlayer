import { Source, SmbServer } from '../model/Types';
import { AppContext } from '../common/AppContext';
import { Routes, BrowseParams } from '../common/NavigationRoutes';
import { SourceEditDialog } from '../components/SourceEditDialog';
import { EmptyState } from '../components/EmptyState';
import { MediaSourceFactory } from '../service/media/MediaSourceFactory';
import { SmbClientFactory } from '../service/smb/SmbClientFactory';

// Some SDK versions expose stopPropagation() on ClickEvent; the installed
// SDK's type definition does not, so declare it as an optional extension and
// guard the call. hitTestBehavior(HitTestMode.Block) on the delete button is
// the portable mechanism that keeps the row's click from firing.
interface ClickEventWithPropagation extends ClickEvent {
  stopPropagation?: () => void;
}

@Component
export struct SourcesPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State sources: Source[] = [];
  @State showEdit: boolean = false;

  aboutToAppear(): void {
    this.sources = AppContext.sourceStore.list();
  }

  private async saveLocal(label: string, uri: string): Promise<void> {
    await AppContext.sourceStore.addLocal(label, uri);
    this.sources = AppContext.sourceStore.list();
  }

  private async saveSmb(label: string, server: SmbServer, user: string, password: string): Promise<void> {
    const source = await AppContext.sourceStore.addSmb(label, server);
    if (user !== '') {
      await AppContext.credentials.put(source.id, { user: user, password: password, domain: '' });
    }
    this.sources = AppContext.sourceStore.list();
  }

  private async deleteSource(id: string): Promise<void> {
    // Drop cached media clients before forgetting the source so no orphaned
    // SMB session or open file handle outlives the source entry.
    MediaSourceFactory.drop(id);
    await SmbClientFactory.drop(id);
    await AppContext.credentials.remove(id);
    AppContext.sourceStore.remove(id);
    this.sources = AppContext.sourceStore.list();
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        Row({ space: 8 }) {
          Text('来源').fontSize(24).fontWeight(FontWeight.Bold).layoutWeight(1)
          Button('最近添加').onClick(() => this.pathStack.pushPath({ name: Routes.RECENT }))
          Button('+ 添加').onClick(() => this.showEdit = true)
        }
        .width('100%')
        .padding(16)

        if (this.sources.length === 0) {
          EmptyState({ title: '还没有来源', hint: '添加本地文件夹或 SMB 共享开始使用' })
        } else {
          List({ space: 8 }) {
            ForEach(this.sources, (source: Source) => {
              ListItem() {
                Row({ space: 12 }) {
                  Text(source.type === 'local' ? '📁' : '🖧').fontSize(24)
                  Column({ space: 2 }) {
                    Text(source.label).fontSize(16)
                    Text(source.type === 'local' ? '本地目录' : `SMB · ${source.smb?.host ?? ''}`)
                      .fontSize(12)
                      .fontColor('#888')
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  if (!source.enabled) {
                    Text('已禁用').fontSize(12).fontColor('#c33')
                  }
                  Button('删除')
                    .fontSize(12)
                    .height(28)
                    .backgroundColor('#f2f2f2')
                    .fontColor('#c33')
                    .hitTestBehavior(HitTestMode.Block)
                    .onClick((event: ClickEvent) => {
                      const ev = event as ClickEventWithPropagation;
                      if (ev.stopPropagation !== undefined) {
                        ev.stopPropagation();
                      }
                      this.deleteSource(source.id);
                    })
                }
                .width('100%')
                .padding(12)
              }
              .onClick(() => {
                if (!source.enabled) {
                  return;
                }
                const params: BrowseParams = { sourceId: source.id, path: '' };
                this.pathStack.pushPath({ name: Routes.BROWSE, param: params });
              })
              .gesture(LongPressGesture().onAction(() => {
                this.pathStack.pushPath({ name: Routes.SETTINGS, param: source.id });
              }))
            }, (source: Source) => source.id)
          }
          .layoutWeight(1)
          .padding({ left: 16, right: 16 })
        }
      }
      .width('100%')
      .height('100%')

      if (this.showEdit) {
        Column() {
          SourceEditDialog({
            show: $showEdit,
            onSave: async (label: string, uri: string, server: SmbServer | undefined,
              user: string, password: string): Promise<void> => {
              try {
                if (server === undefined) {
                  await this.saveLocal(label, uri);
                } else {
                  await this.saveSmb(label, server, user, password);
                }
              } catch (e) {
                console.error(`SourcesPage: failed to save source: ${e}`);
                this.getUIContext().getPromptAction().showToast({ message: '保存失败，请重试' });
              }
            }
          })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
  }
}
