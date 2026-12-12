import { picker, fileShare } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { SmbServer } from '../model/Types';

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
  onSave: (label: string, localUri: string, server: SmbServer | undefined, user: string, password: string) => void =
    (label: string, localUri: string, server: SmbServer | undefined, user: string, password: string) => {
    };

  private async pickFolder(): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    const uris = await new picker.DocumentViewPicker(context).select(options);
    if (uris.length === 0) {
      return;
    }
    await fileShare.persistPermission([{ uri: uris[0], operationMode: fileShare.OperationMode.READ_MODE }]);
    this.onSave(this.label === '' ? '本地目录' : this.label, uris[0], undefined, '', '');
    this.show = false;
  }

  build() {
    Column({ space: 12 }) {
      Text('添加来源').fontSize(20)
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
        TextInput({ placeholder: '共享名', text: this.share })
          .onChange((v: string) => this.share = v)
        TextInput({ placeholder: '根路径（可空）', text: this.rootPath })
          .onChange((v: string) => this.rootPath = v)
        TextInput({ placeholder: '账号（可空）', text: this.user })
          .onChange((v: string) => this.user = v)
        TextInput({ placeholder: '密码（可空）', text: this.password })
          .type(InputType.Password)
          .onChange((v: string) => this.password = v)
        Button('保存 SMB').onClick(() => {
          const server: SmbServer = {
            host: this.host,
            port: Number(this.port),
            share: this.share,
            rootPath: this.rootPath
          };
          this.onSave(this.label === '' ? `${this.host}/${this.share}` : this.label, '', server,
            this.user, this.password);
          this.show = false;
        })
      }
      Button('取消').onClick(() => this.show = false)
    }
    .padding(20)
    .width('90%')
  }
}
