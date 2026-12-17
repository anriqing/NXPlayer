import { AppContext } from '../common/AppContext';
import { Type, Control } from '../common/Typography';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';

type PolicyDoc = '' | 'privacy' | 'agreement';

interface PolicySection {
  heading: string;
  lines: string[];
}

const PRIVACY_SECTIONS: PolicySection[] = [
  {
    heading: '适用范围',
    lines: ['本政策适用于 NXplayer（包名 com.nxplayer.app）。本应用是本地与 SMB 局域网视频播放器，不设账号体系。']
  },
  {
    heading: '我们收集的信息',
    lines: [
      '我们不收集、不上传、不共享你的个人信息。',
      '应用不集成广告、统计或第三方数据收集 SDK。',
      '你的视频文件、文件名、目录路径与 SMB 服务器信息仅在你的设备与本机/局域网服务器之间处理。'
    ]
  },
  {
    heading: '本地保存的数据',
    lines: [
      '应用在本机应用沙箱内保存：视频来源配置与目录索引、播放进度与观看历史、收藏、搜索历史、播放偏好与设置、封面与缩略图缓存。',
      '以上数据仅保存在本机，卸载应用或清除应用数据后即被删除。'
    ]
  },
  {
    heading: 'SMB 凭据',
    lines: ['你添加 SMB 来源时输入的用户名、密码和域名保存在系统 Asset 安全存储中，不会写入日志或普通配置文件，仅用于连接你指定的 SMB 服务器。']
  },
  {
    heading: '权限说明',
    lines: [
      '网络访问：用于在局域网内连接你添加的 SMB 服务器、发现局域网共享设备，以及应用内本机回环（127.0.0.1）视频代理。',
      '持久化文件访问：用于记住你通过系统文件选择器授权的目录，以便下次启动仍可读取你选择的本地视频；应用不会访问你未授权的文件。',
      '截图、GIF 与封面保存均通过系统文件保存对话框完成，应用不申请相册或存储写权限。'
    ]
  },
  {
    heading: '第三方组件',
    lines: ['应用内置开源组件 libsmb2 与 Samba libsmbclient 等用于 SMB 协议通信，均在本机运行，不向第三方传输数据。']
  },
  {
    heading: '你的权利',
    lines: [
      '不同意本政策将无法使用本应用，你可以选择退出。',
      '同意后可随时在系统设置中清除应用数据或卸载应用以删除本地数据。',
      '如需撤回同意，可卸载应用或通过应用市场详情页的开发者联系方式与我们联系。'
    ]
  },
  {
    heading: '政策更新与联系我们',
    lines: [
      '本政策更新时会在应用内提示并重新征得你的同意。',
      '如对本政策有疑问，可通过应用市场中本应用的开发者联系方式与我们联系。'
    ]
  }
];

const AGREEMENT_SECTIONS: PolicySection[] = [
  {
    heading: '服务说明',
    lines: ['NXplayer 是本地与 SMB 局域网视频播放工具，不提供在线视频内容。']
  },
  {
    heading: '使用规范',
    lines: ['你应仅访问自己有权访问的文件与网络共享，不得利用本应用从事违法违规行为。']
  },
  {
    heading: '内容与版权',
    lines: ['你播放的视频、字幕与截图、GIF 内容由你自行提供，请确保拥有相应权利。']
  },
  {
    heading: '免责说明',
    lines: [
      '播放能力取决于设备系统解码能力，少数格式可能无法播放或仅部分播放。',
      'SMB 访问受服务器权限与网络稳定性影响，可能中断或失败。'
    ]
  },
  {
    heading: '开源许可',
    lines: ['本应用包含开源组件，其许可证随应用及开源声明提供。']
  },
  {
    heading: '协议更新',
    lines: ['我们可能因功能更新调整本协议，更新后会在应用内提示。']
  }
];

@Component
export struct PrivacyConsent {
  onAgreed: () => void = () => {};
  @StorageProp('isDark') isDark: boolean = false;
  @State doc: PolicyDoc = '';

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }

  private sections(): PolicySection[] {
    return this.doc === 'agreement' ? AGREEMENT_SECTIONS : PRIVACY_SECTIONS;
  }

  private docTitle(): string {
    return this.doc === 'agreement' ? '用户协议' : '隐私政策';
  }

  private agree(): void {
    AppContext.settings.setPrivacyAccepted(true);
    AppContext.settings.save();
    this.onAgreed();
  }

  private decline(): void {
    const ctx = AppContext.ctx;
    if (ctx !== undefined) {
      ctx.terminateSelf().catch((e: Error) => {
        console.warn(`退出应用失败: ${e.message}`);
      });
    }
  }

  @Builder
  consentView() {
    Column({ space: 12 }) {
      Text('隐私政策与用户协议')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.colors().textPrimary)
        .width('100%')
      Scroll() {
        Column({ space: 10 }) {
          Text('欢迎使用 NXplayer')
            .fontSize(Type.Title)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.colors().textPrimary)
            .width('100%')
          Text('NXplayer 是本地与 SMB 局域网视频播放器。我们不会收集或上传你的个人信息，也不集成广告或统计 SDK；播放记录、来源配置与 SMB 凭据仅保存在你的设备上。')
            .fontSize(Type.Body)
            .lineHeight(20)
            .fontColor(this.colors().textSecondary)
            .width('100%')
          Text('请在使用前阅读并同意以下文件：')
            .fontSize(Type.Body)
            .fontColor(this.colors().textSecondary)
            .width('100%')
          Row({ space: 4 }) {
            Text('《用户协议》')
              .fontSize(Type.Body)
              .fontColor(this.colors().accentText)
              .onClick(() => this.doc = 'agreement')
            Text('和')
              .fontSize(Type.Body)
              .fontColor(this.colors().textSecondary)
            Text('《隐私政策》')
              .fontSize(Type.Body)
              .fontColor(this.colors().accentText)
              .onClick(() => this.doc = 'privacy')
          }
          .width('100%')
          Text('点击"同意并继续"即表示你已阅读并同意上述文件。')
            .fontSize(Type.Meta)
            .fontColor(this.colors().textSecondary)
            .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Auto)

      Row({ space: 10 }) {
        Button('不同意并退出')
          .layoutWeight(1)
          .height(Control.Primary)
          .fontSize(Type.Body)
          .backgroundColor(this.colors().surfaceAlt)
          .fontColor(this.colors().textPrimary)
          .onClick(() => this.decline())
        Button('同意并继续')
          .layoutWeight(1)
          .height(Control.Primary)
          .fontSize(Type.Body)
          .backgroundColor(this.colors().accent)
          .fontColor(this.colors().onAccent)
          .onClick(() => this.agree())
      }
      .width('100%')
    }
    .width('100%')
    .constraintSize({ maxWidth: 480, maxHeight: '86%' })
    .padding(20)
    .backgroundColor(this.colors().surface)
    .borderRadius(14)
  }

  @Builder
  docView() {
    Column({ space: 10 }) {
      Row({ space: 12 }) {
        Text('返回')
          .fontSize(Type.Body)
          .fontColor(this.colors().accentText)
          .onClick(() => this.doc = '')
        Text(this.docTitle())
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors().textPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      Divider().color(this.colors().divider)
      Scroll() {
        Column({ space: 12 }) {
          ForEach(this.sections(), (section: PolicySection) => {
            Column({ space: 4 }) {
              Text(section.heading)
                .fontSize(Type.Title)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.colors().textPrimary)
                .width('100%')
              ForEach(section.lines, (line: string) => {
                Text(line)
                  .fontSize(Type.Body)
                  .lineHeight(20)
                  .fontColor(this.colors().textSecondary)
                  .width('100%')
              }, (line: string) => line)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }, (section: PolicySection) => section.heading)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ bottom: 12 })
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Auto)
      Button('返回')
        .width('100%')
        .height(Control.Primary)
        .fontSize(Type.Body)
        .backgroundColor(this.colors().accent)
        .fontColor(this.colors().onAccent)
        .onClick(() => this.doc = '')
    }
    .width('100%')
    .constraintSize({ maxWidth: 480, maxHeight: '86%' })
    .padding(20)
    .backgroundColor(this.colors().surface)
    .borderRadius(14)
  }

  build() {
    Column() {
      if (this.doc === '') {
        this.consentView()
      } else {
        this.docView()
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding(16)
    .backgroundColor(this.colors().background)
  }
}
