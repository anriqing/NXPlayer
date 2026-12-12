import { Source, SmbServer } from '../model/Types';
import { AppContext } from '../common/AppContext';
import { Routes, BrowseParams } from '../common/NavigationRoutes';
import { SourceEditDialog } from '../components/SourceEditDialog';
import { EmptyState } from '../components/EmptyState';
import { MediaSourceFactory } from '../service/media/MediaSourceFactory';
import { SmbClientFactory } from '../service/smb/SmbClientFactory';
import { SmbClient, SmbCredential } from '../service/smb/SmbClient';
import { RecentIndexStore } from '../service/library/RecentIndexStore';
import { Paths } from '../common/Constants';
import { sha1Hex } from '../utils/Hash';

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
  // Source ids that failed to connect in BrowsePage; shown as a red badge.
  @StorageLink('sourceErrors') sourceErrors: string[] = [];

  aboutToAppear(): void {
    this.sources = AppContext.sourceStore.list();
  }

  private async saveLocal(label: string, uri: string): Promise<void> {
    await AppContext.sourceStore.addLocal(label, uri);
    this.sources = AppContext.sourceStore.list();
  }

  // The source is only persisted after a real connect + root listing succeeds,
  // so a typo in the share name or password fails in the form instead of
  // leaving a dead source in the list. The candidate id must match what
  // SourceStore.addSmb will derive (same stable-id inputs).
  private async saveSmb(label: string, server: SmbServer, user: string, password: string): Promise<void> {
    const id = await sha1Hex(`smb:${server.host}:${server.port}/${server.share}/${server.rootPath}`);
    const candidate: Source = {
      id: id,
      type: 'smb',
      label: label,
      smb: server,
      enabled: true,
      createdAt: Date.now(),
      lastScanAt: 0,
      baselineDone: false
    };
    const credential: SmbCredential = { user: user, password: password, domain: '' };
    const client: SmbClient = SmbClientFactory.create(credential);
    try {
      await client.connect(candidate);
      await client.list('');
    } catch (e) {
      // Never surface the underlying error text here: it can echo credentials.
      throw new Error('连接失败，请检查主机、共享名与账号密码');
    } finally {
      try {
        await client.disconnect();
      } catch (e) {
        // The session is being discarded anyway.
      }
    }
    const source = await AppContext.sourceStore.addSmb(label, server);
    if (user !== '') {
      await AppContext.credentials.put(source.id, { user: user, password: password, domain: '' });
    }
    // A successful test clears any stale failure badge for this id.
    if (this.sourceErrors.includes(source.id)) {
      this.sourceErrors = this.sourceErrors.filter((sid: string) => sid !== source.id);
    }
    this.sources = AppContext.sourceStore.list();
  }

  private async deleteSource(id: string): Promise<void> {
    // Drop cached media clients before forgetting the source so no orphaned
    // SMB session or open file handle outlives the source entry. The same
    // cleanup as the settings page: cache, recent index and covers too.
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
    if (this.sourceErrors.includes(id)) {
      this.sourceErrors = this.sourceErrors.filter((sid: string) => sid !== id);
    }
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
                  if (this.sourceErrors.includes(source.id)) {
                    Text('连接失败').fontSize(12).fontColor('#c33')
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
              if (server === undefined) {
                try {
                  await this.saveLocal(label, uri);
                } catch (e) {
                  console.error(`SourcesPage: failed to save local source: ${e}`);
                  this.getUIContext().getPromptAction().showToast({ message: '保存失败，请重试' });
                }
                return;
              }
              // SMB failures propagate so SourceEditDialog can keep the form
              // open and show the reason instead of silently closing.
              await this.saveSmb(label, server, user, password);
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
