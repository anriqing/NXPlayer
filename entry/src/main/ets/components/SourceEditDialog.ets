import { picker, fileShare, fileIo as fs } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { SmbServer } from '../model/Types';
import { MdnsDiscovery, DiscoveredServer } from '../service/smb/MdnsDiscovery';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';

// Add-source form. Local mode opens the system folder picker and persists read
// permission on the chosen URI; SMB mode collects server and credential fields,
// can discover LAN hosts and list/select multiple shares.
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
  @State domain: string = '';
  @State errorText: string = '';
  @State discovered: DiscoveredServer[] = [];
  @State discovering: boolean = false;
  @State shareOptions: string[] = [];
  @State selectedShares: string[] = [];
  @State listingShares: boolean = false;
  @StorageProp('isDark') isDark: boolean = false;
  onListShares: (server: SmbServer, user: string, password: string,
    domain: string) => Promise<string[]> = async (server: SmbServer, user: string,
    password: string, domain: string): Promise<string[]> => [];
  onSave: (label: string, localUri: string, server: SmbServer | undefined,
    user: string, password: string, shares: string[], domain: string, localMode: number) => Promise<void> =
    async (label: string, localUri: string, server: SmbServer | undefined, user: string,
      password: string, shares: string[], domain: string, localMode: number): Promise<void> => {
    };

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }

  private async pickFolder(): Promise<void> {
    this.errorText = '';
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    let uris: string[] = [];
    try {
      uris = await new picker.DocumentViewPicker(context).select(options);
    } catch (e) {
      this.errorText = `无法打开文件夹选择器：${(e as Error).message}`;
      return;
    }
    if (uris.length === 0) {
      return;
    }
    const uri = uris[0];
    try {
      const st = fs.statSync(uri);
      if (!st.isDirectory()) {
        this.errorText = '请选择文件夹，而不是单个文件';
        return;
      }
    } catch (e) {
      // The picker may return a URI that fs cannot stat before permission is
      // persisted; continue and let the save step report a real failure.
    }
    // Read/write is the minimum needed to browse and play. Write-delete-rename
    // modes are an optional upgrade: some ROMs reject the combined mask.
    const readWrite = fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE;
    let grantedMode: number = readWrite;
    try {
      await fileShare.persistPermission([{ uri: uri, operationMode: readWrite }]);
    } catch (e) {
      try {
        await fileShare.persistPermission([{ uri: uri, operationMode: fileShare.OperationMode.READ_MODE }]);
        grantedMode = fileShare.OperationMode.READ_MODE;
      } catch (readErr) {
        this.errorText = `无法获得文件夹访问权限：${(readErr as Error).message}`;
        return;
      }
    }
    try {
      const allModes = readWrite | fileShare.OperationMode.CREATE_MODE |
        fileShare.OperationMode.DELETE_MODE | fileShare.OperationMode.RENAME_MODE;
      await fileShare.persistPermission([{
        uri: uri,
        operationMode: allModes
      }]);
      grantedMode = allModes;
    } catch (e) {
      // Browsing/playback still work with read/write; file management will
      // report that the folder needs re-authorization.
    }
    try {
      await this.onSave(this.label === '' ? '本地目录' : this.label, uri, undefined,
        '', '', [], '', grantedMode);
      this.show = false;
    } catch (e) {
      this.errorText = `保存本地来源失败：${(e as Error).message}`;
    }
  }

  private async scanLan(): Promise<void> {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.discovering = true;
    this.errorText = '';
    try {
      this.discovered = await MdnsDiscovery.discover(ctx);
      if (this.discovered.length === 0) {
        this.errorText = '未发现设备，可能是服务器未广播，请手动输入';
      }
    } catch (e) {
      this.errorText = '局域网扫描失败，请手动输入';
    } finally {
      this.discovering = false;
    }
  }

  private toggleShare(name: string): void {
    if (this.selectedShares.includes(name)) {
      this.selectedShares = this.selectedShares.filter((item: string) => item !== name);
    } else {
      this.selectedShares = this.selectedShares.concat([name]);
    }
  }

  private async loadShares(): Promise<void> {
    const host = this.host.trim();
    const port = Number(this.port);
    if (host === '' || !Number.isInteger(port) || port < 1 || port > 65535) {
      this.errorText = '请先填写有效的主机与端口';
      return;
    }
    this.listingShares = true;
    this.errorText = '';
    try {
      const server: SmbServer = {
        host: host,
        port: port,
        share: '',
        rootPath: this.rootPath.trim(),
        domain: this.domain.trim()
      };
      this.shareOptions = await this.onListShares(server, this.user, this.password,
        this.domain.trim());
      if (this.share.trim() !== '' && this.shareOptions.includes(this.share.trim())) {
        this.selectedShares = [this.share.trim()];
      }
      if (this.shareOptions.length === 0) {
        this.errorText = '没有可列出的共享，请手动填写共享名';
      }
    } catch (e) {
      this.errorText = '无法列出共享，请检查账号权限或手动填写共享名';
    } finally {
      this.listingShares = false;
    }
  }

  private async submitSmb(): Promise<void> {
    const host = this.host.trim();
    const typedShare = this.share.trim();
    const port = Number(this.port);
    if (host === '') {
      this.errorText = '请填写主机或 IP';
      return;
    }
    if (!Number.isInteger(port) || port < 1 || port > 65535) {
      this.errorText = '端口需为 1-65535 之间的整数';
      return;
    }
    const shares = this.selectedShares.length > 0
      ? this.selectedShares.slice()
      : (typedShare === '' ? [] : [typedShare]);
    if (shares.length === 0) {
      this.errorText = '请选择或填写至少一个共享名';
      return;
    }
    this.errorText = '';
    const server: SmbServer = {
      host: host,
      port: port,
      share: shares[0],
      rootPath: this.rootPath.trim(),
      domain: this.domain.trim()
    };
    try {
      await this.onSave(this.label.trim(), '', server, this.user, this.password,
        shares, this.domain.trim(), 0);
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
              this.pickFolder().catch((err: Error) => {
                this.errorText = `选择文件夹失败：${err.message}`;
              });
            })
          } else {
            TextInput({ placeholder: '主机或 IP', text: this.host })
              .onChange((v: string) => this.host = v)
            TextInput({ placeholder: '端口 445', text: this.port })
              .onChange((v: string) => this.port = v)
            Row({ space: 8 }) {
              TextInput({ placeholder: '域（可空）', text: this.domain })
                .layoutWeight(1)
                .onChange((v: string) => this.domain = v)
              Button(this.discovering ? '扫描中…' : '扫描局域网')
                .fontSize(12)
                .enabled(!this.discovering)
                .onClick(() => {
                  this.scanLan().catch((err: Error) => {
                    console.warn(`扫描局域网失败: ${err.message}`);
                  });
                })
            }
            if (this.discovered.length > 0) {
              Column({ space: 6 }) {
                ForEach(this.discovered, (server: DiscoveredServer) => {
                  Row({ space: 8 }) {
                    Text(`${server.name}  ${server.host}:${server.port}`)
                      .fontSize(12).layoutWeight(1)
                      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    Button('使用').fontSize(11).onClick(() => {
                      this.host = server.host;
                      this.port = `${server.port}`;
                    })
                  }.width('100%')
                }, (server: DiscoveredServer) => `${server.host}:${server.port}`)
              }.width('100%')
            }
            Row({ space: 8 }) {
              TextInput({ placeholder: '共享名', text: this.share })
                .layoutWeight(1)
                .onChange((v: string) => this.share = v)
              Button(this.listingShares ? '加载中…' : '浏览共享')
                .fontSize(12)
                .enabled(!this.listingShares)
                .onClick(() => {
                  this.loadShares().catch((err: Error) => {
                    console.warn(`列出共享失败: ${err.message}`);
                  });
                })
            }
            if (this.shareOptions.length > 0) {
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.shareOptions, (name: string) => {
                  Button(`${this.selectedShares.includes(name) ? '✓ ' : ''}${name}`)
                    .fontSize(11)
                    .margin(4)
                    .backgroundColor(this.selectedShares.includes(name)
                      ? this.colors().accent : this.colors().surfaceAlt)
                    .fontColor(this.selectedShares.includes(name)
                      ? this.colors().onAccent : this.colors().textPrimary)
                    .onClick(() => this.toggleShare(name))
                }, (name: string) => name)
              }.width('100%')
            }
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
              this.submitSmb().catch((err: Error) => {
                this.errorText = err.message;
              });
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
