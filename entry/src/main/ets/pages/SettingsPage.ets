import { AppContext } from '../common/AppContext';
import { Routes } from '../common/NavigationRoutes';
import { Source } from '../model/Types';
import { SmbProbe } from '../service/smb/SmbProbe';
import { fileShare, picker } from '@kit.CoreFileKit';
import { LocalPermission } from '../service/media/LocalPermission';
import { common } from '@kit.AbilityKit';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';
import { Type, Control } from '../common/Typography';

// Per-source settings, pushed from the sources list (long press or the row's
// settings action). Connection identity (host/share/root) is immutable because
// the source id is derived from it; credentials can be updated in place.
@Component
export struct SettingsPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @State version: string = '1.0.0';
  @State source: Source | undefined = undefined;
  @State label: string = '';
  @State user: string = '';
  @State password: string = '';
  @State domain: string = '';
  @State sourceEnabled: boolean = true;
  @State testing: boolean = false;
  @State saving: boolean = false;
  @State deleting: boolean = false;
  @StorageProp('isDark') isDark: boolean = false;
  sourceId: string = '';

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }

  async aboutToAppear(): Promise<void> {
    const source = AppContext.sourceStore.get(this.sourceId);
    this.source = source;
    if (source === undefined) {
      return;
    }
    this.label = source.label;
    this.sourceEnabled = source.enabled;
    const credential = await AppContext.credentials.get(source.id);
    if (credential !== undefined) {
      this.user = credential.user;
      this.domain = credential.domain;
    }
  }

  private notifySourcesChanged(): void {
    AppStorage.setOrCreate('sourcesRefreshToken', Date.now());
  }

  private async credentialPassword(): Promise<string> {
    if (this.password !== '') {
      return this.password;
    }
    const existing = await AppContext.credentials.get(this.sourceId);
    return existing === undefined ? '' : existing.password;
  }

  private async save(): Promise<void> {
    const source = this.source;
    if (source === undefined || this.saving) {
      return;
    }
    this.saving = true;
    try {
      if (this.label.trim() !== '') {
        AppContext.sourceStore.rename(source.id, this.label.trim());
      }
      if (source.type === 'smb') {
        const password = await this.credentialPassword();
        const user = this.user.trim();
        const domain = this.domain.trim();
        if (user === '' && password === '') {
          await AppContext.credentials.remove(source.id);
        } else {
          await AppContext.credentials.put(source.id, { user: user, password: password, domain: domain });
        }
      }
      this.password = '';
      this.getUIContext().getPromptAction().showToast({ message: '已保存' });
      this.notifySourcesChanged();
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({ message: '保存失败，请重试' });
    } finally {
      this.saving = false;
    }
  }

  private async testConnection(): Promise<void> {
    const source = this.source;
    if (source === undefined || source.type !== 'smb' || source.smb === undefined ||
      this.testing) {
      return;
    }
    this.testing = true;
    try {
      const password = await this.credentialPassword();
      await SmbProbe.test(source.smb, this.user.trim(), password, this.domain.trim());
      this.getUIContext().getPromptAction().showToast({ message: '连接成功' });
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({
        message: '连接失败，请检查主机、共享名与账号密码'
      });
    } finally {
      this.testing = false;
    }
  }

  private toggleEnabled(value: boolean): void {
    this.sourceEnabled = value;
    AppContext.sourceStore.setEnabled(this.sourceId, value);
    this.notifySourcesChanged();
  }

  private async deleteSource(): Promise<void> {
    if (this.deleting) {
      return;
    }
    const result = await this.getUIContext().getPromptAction().showDialog({
      title: '删除来源',
      message: '将同时清除该来源的凭据、缓存、播放历史、收藏与封面，且不可撤销。',
      buttons: [{ text: '取消', color: '#666666' }, { text: '删除', color: this.colors().danger }]
    });
    if (result.index !== 1) {
      return;
    }
    this.deleting = true;
    try {
      await AppContext.mutations.removeSource(this.sourceId);
      this.notifySourcesChanged();
      this.pathStack.pop();
    } finally {
      this.deleting = false;
    }
  }

  private async reauthorizeLocal(): Promise<void> {
    const source = this.source;
    if (source === undefined || source.type !== 'local' || source.localRootUri === undefined) {
      return;
    }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    const uris = await new picker.DocumentViewPicker(context).select(options);
    if (uris.length === 0) {
      return;
    }
    if (uris[0] !== source.localRootUri) {
      this.getUIContext().getPromptAction().showToast({ message: '请选择同一文件夹' });
      return;
    }
    try {
      const readWrite = fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE;
      const allModes = readWrite | fileShare.OperationMode.CREATE_MODE |
        fileShare.OperationMode.DELETE_MODE | fileShare.OperationMode.RENAME_MODE;
      let granted = allModes;
      try {
        await fileShare.persistPermission([{ uri: uris[0], operationMode: allModes }]);
      } catch (e) {
        await fileShare.persistPermission([{ uri: uris[0], operationMode: readWrite }]);
        granted = readWrite;
      }
      source.localMode = granted;
      AppContext.sourceStore.update(source);
      LocalPermission.clearCache(uris[0]);
      await LocalPermission.ensureActivated(uris[0], granted);
      this.getUIContext().getPromptAction().showToast({ message: '目录授权已更新' });
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({ message: '授权失败，请重试' });
    }
  }

  build() {
    NavDestination() {
      Column({ space: 14 }) {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Circle }) {
            Image($r('app.media.ic_back')).width(20).height(20)
              .fillColor(this.colors().textPrimary)
          }
          .width(Control.Primary).height(Control.Primary)
          .backgroundColor(this.colors().surfaceAlt)
          .onClick(() => this.pathStack.pop())
          Text('来源设置').fontSize(Type.Display).fontWeight(FontWeight.Bold)
            .fontColor(this.colors().textPrimary).layoutWeight(1)
          Button('全局设置').fontSize(Type.Body).height(Control.Chip)
            .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
            .onClick(() => this.pathStack.pushPath({ name: Routes.SETTINGS_GENERAL }))
        }.width('100%').padding(12)

        if (this.source === undefined) {
          Text('来源不存在').fontSize(Type.Body).fontColor(this.colors().textSecondary)
        } else {
          Row({ space: 10 }) {
            TextInput({ text: this.label, placeholder: '显示名称' })
              .layoutWeight(1)
              .onChange((value: string) => this.label = value)
            Button('保存名称').fontSize(Type.Body).height(Control.Chip)
              .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
              .onClick(() => this.save().catch((err: Error) => {
              console.warn(`保存失败: ${err.message}`);
            }))
          }.width('100%').padding({ left: 16, right: 16 })

          if (this.source.type === 'smb' && this.source.smb !== undefined) {
            Column({ space: 4 }) {
              Text(`主机：${this.source.smb.host}:${this.source.smb.port}`)
                .fontSize(Type.Meta).fontColor(this.colors().textSecondary).width('100%')
              Text(`共享：${this.source.smb.share}`).fontSize(12)
                .fontColor(this.colors().textSecondary).width('100%')
              if (this.source.smb.rootPath !== '') {
                Text(`根路径：${this.source.smb.rootPath}`).fontSize(12)
                  .fontColor(this.colors().textSecondary)
                  .width('100%')
              }
              Text('如需更换主机、端口或共享，请删除来源后重新添加')
                .fontSize(Type.Meta).fontColor(this.colors().textSecondary).width('100%')
            }.padding({ left: 16, right: 16 })

            TextInput({ text: this.user, placeholder: '账号' })
              .padding({ left: 16, right: 16 })
              .onChange((value: string) => this.user = value)
            TextInput({ text: this.password, placeholder: '密码（留空不修改）' })
              .type(InputType.Password)
              .padding({ left: 16, right: 16 })
              .onChange((value: string) => this.password = value)
            TextInput({ text: this.domain, placeholder: '域（可空）' })
              .padding({ left: 16, right: 16 })
              .onChange((value: string) => this.domain = value)
            Row({ space: 12 }) {
              Button(this.testing ? '测试中…' : '测试连接')
                .layoutWeight(1).height(Control.Primary).fontSize(Type.Body)
                .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
                .enabled(!this.testing)
                .onClick(() => this.testConnection().catch((err: Error) => {
                  console.warn(`测试连接失败: ${err.message}`);
                }))
              Button(this.saving ? '保存中…' : '保存')
                .layoutWeight(1).height(Control.Primary).fontSize(Type.Body)
                .backgroundColor(this.colors().accent).fontColor(this.colors().onAccent)
                .enabled(!this.saving)
                .onClick(() => this.save().catch((err: Error) => {
                  console.warn(`保存失败: ${err.message}`);
                }))
            }.padding({ left: 16, right: 16 })
          }

          if (this.source.type === 'local') {
            Text(this.source.localRootUri ?? '').fontSize(Type.Meta)
              .fontColor(this.colors().textSecondary)
              .padding({ left: 16, right: 16 }).width('100%')
            Button('重新授权写入')
              .width('90%').height(Control.Primary).fontSize(Type.Body)
              .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
              .onClick(() => this.reauthorizeLocal().catch((err: Error) => {
                console.warn(`重新授权失败: ${err.message}`);
              }))
          }

          Divider().color(this.colors().divider)
          Row({ space: 12 }) {
            Text('启用此来源').fontSize(Type.Title).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.sourceEnabled })
              .onChange((value: boolean) => this.toggleEnabled(value))
          }.width('100%').padding({ left: 16, right: 16 })

          Button('删除此来源')
            .width('90%').height(Control.Row).fontSize(Type.Title)
            .backgroundColor(this.colors().dangerSoft)
            .fontColor(this.colors().danger)
            .enabled(!this.deleting)
            .onClick(() => this.deleteSource().catch((err: Error) => {
              console.warn(`删除来源失败: ${err.message}`);
            }))
        }

        Blank()
        Text(`NXplayer ${this.version}`).fontSize(12)
          .fontColor(this.colors().textSecondary).margin({ bottom: 16 })
      }.width('100%').height('100%').backgroundColor(this.colors().background)
    }.hideTitleBar(true)
  }
}
