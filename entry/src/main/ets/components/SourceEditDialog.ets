import { picker, fileShare } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { SmbServer } from '../model/Types';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';

// Add-source form. Local mode opens the system folder picker and persists read
// permission on the chosen URI; SMB mode collects server and credential fields.
// Credentials are handed to the caller and never logged here.
@Component
export struct SourceEditDialog {
  @Link show: boolean;
  @State label: string = '';
  @State mode: string = 'local';
  @State host: string = '';
  @State port: string = '445';
  @State share: string = '';
  @State rootPath: string = '';
  @State user: string = '';
  @State password: string = '';
  @State errorText: string = '';
  @StorageProp('isDark') isDark: boolean = false;
  onSave: (label: string, localUri: string, server: SmbServer | undefined, user: string, password: string) => Promise<void> =
    async (label: string, localUri: string, server: SmbServer | undefined, user: string, password: string) => {
    };

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }

  private async pickFolder(): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    const uris = await new picker.DocumentViewPicker(context).select(options);
    if (uris.length === 0) {
      return;
    }
    // Read plus write so the library can rename/delete files in this folder.
    const mode = fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE |
      fileShare.OperationMode.CREATE_MODE | fileShare.OperationMode.DELETE_MODE |
      fileShare.OperationMode.RENAME_MODE;
    await fileShare.persistPermission([{ uri: uris[0], operationMode: mode }]);
    await this.onSave(this.label === '' ? '本地目录' : this.label, uris[0], undefined, '', '');
    this.show = false;
  }

  private async submitSmb(): Promise<void> {
    const host = this.host.trim();
    const share = this.share.trim();
    const port = Number(this.port);
    if (host === '') {
      this.errorText = '请填写主机或 IP';
      return;
    }
    if (share === '') {
      this.errorText = '请填写共享名';
      return;
    }
    if (!Number.isInteger(port) || port < 1 || port > 65535) {
      this.errorText = '端口需为 1-65535 之间的整数';
      return;
    }
    this.errorText = '';
    const server: SmbServer = {
      host: host,
      port: port,
      share: share,
      rootPath: this.rootPath
    };
    // The caller verifies the connection before persisting; when that fails it
    // throws a user-facing message that keeps the form open (nothing is saved).
    try {
      await this.onSave(this.label === '' ? `${host}/${share}` : this.label, '', server,
        this.user, this.password);
    } catch (e) {
      const message = (e as Error).message;
      this.errorText = message === '' ? '连接失败，请检查地址与账号密码' : message;
      return;
    }
    this.show = false;
  }

  build() {
    Column() {
      Scroll() {
        Column({ space: 12 }) {
          Text('添加来源').fontSize(20).fontColor(this.colors().textPrimary)
          Row({ space: 12 }) {
            Button('本地目录')
              .type(this.mode === 'local' ? ButtonType.Capsule : ButtonType.Normal)
              .onClick(() => this.mode = 'local')
            Button('SMB')
              .type(this.mode === 'smb' ? ButtonType.Capsule : ButtonType.Normal)
              .onClick(() => this.mode = 'smb')
          }
          TextInput({ placeholder: '显示名称', text: this.label })
            .onChange((v: string) => this.label = v)
          if (this.mode === 'local') {
            Button('选择文件夹').onClick(() => {
              this.pickFolder();
            })
          } else {
            TextInput({ placeholder: '主机或 IP', text: this.host })
              .onChange((v: string) => this.host = v)
            TextInput({ placeholder: '端口 445', text: this.port })
              .onChange((v: string) => this.port = v)
            TextInput({ placeholder: '共享名（例如 anriqing_存储空间1）', text: this.share })
              .onChange((v: string) => this.share = v)
            TextInput({ placeholder: '根路径（共享内子目录，例如 tmp，不带开头 /）', text: this.rootPath })
              .onChange((v: string) => this.rootPath = v)
            TextInput({ placeholder: '账号（可空）', text: this.user })
              .onChange((v: string) => this.user = v)
            TextInput({ placeholder: '密码（可空）', text: this.password })
              .type(InputType.Password)
              .onChange((v: string) => this.password = v)
            if (this.errorText !== '') {
              Text(this.errorText).fontSize(12).fontColor(this.colors().danger)
            }
            Button('保存 SMB').onClick(() => {
              this.submitSmb();
            })
          }
          Button('取消').onClick(() => this.show = false)
        }
        .width('100%')
      }
      .constraintSize({ maxHeight: '80%' })
    }
    .padding(20)
    .width('90%')
    .backgroundColor(this.colors().surface)
    .borderRadius(12)
  }
}
