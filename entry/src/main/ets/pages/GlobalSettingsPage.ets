import { AppContext } from '../common/AppContext';
import { AppSettings, PlayerOrientation, ThemeMode } from '../service/library/AppSettings';
import { AppTheme, ThemeColors } from '../service/theme/AppTheme';
import { Type, Control } from '../common/Typography';
import { ThemeService } from '../service/theme/ThemeService';

const DOUBLE_TAP_LABELS: string[] = ['5 秒', '10 秒', '20 秒', '30 秒'];
const SEEK_STEP_LABELS: string[] = ['5 秒', '10 秒', '15 秒', '30 秒'];
const AUTO_HIDE_LABELS: string[] = ['2 秒', '4 秒', '6 秒', '8 秒'];
const SPEED_LABELS: string[] = ['0.5×', '0.75×', '1.0×', '1.25×', '1.5×', '2.0×', '3.0×', '4.0×'];
const SPEEDS: number[] = [0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4];

@Component
export struct GlobalSettingsPage {
  @Consume('pathStack') pathStack: NavPathStack;
  @StorageProp('isDark') isDark: boolean = false;
  @State themeMode: ThemeMode = 'system';
  @State coverSecondsText: string = '10';
  @State cacheSize: number = 0;
  @State doubleTapSeekMs: number = 10000;
  @State seekStepMs: number = 10000;
  @State defaultSpeed: number = 1;
  @State rememberSpeed: boolean = false;
  @State autoPlayNext: boolean = true;
  @State autoHideControlsMs: number = 3000;
  @State playerOrientation: PlayerOrientation = 'auto';
  @State version: string = '1.0.0';

  async aboutToAppear(): Promise<void> {
    this.themeMode = AppContext.settings.getThemeMode();
    this.coverSecondsText = `${AppContext.settings.getCoverFrameSeconds()}`;
    this.doubleTapSeekMs = AppContext.settings.getDoubleTapSeekMs();
    this.seekStepMs = AppContext.settings.getSeekStepMs();
    this.defaultSpeed = AppContext.settings.getDefaultSpeed();
    this.rememberSpeed = AppContext.settings.getRememberSpeed();
    this.autoPlayNext = AppContext.settings.getAutoPlayNext();
    this.autoHideControlsMs = AppContext.settings.getAutoHideControlsMs();
    this.playerOrientation = AppContext.settings.getPlayerOrientation();
    this.cacheSize = await AppContext.thumb.cacheSize() + await AppContext.preview.cacheSize();
  }

  private colors(): ThemeColors {
    return AppTheme.colors(this.isDark);
  }

  private applyTheme(mode: ThemeMode): void {
    this.themeMode = mode;
    AppContext.settings.setThemeMode(mode);
    AppContext.settings.save();
    const ctx = AppContext.ctx;
    if (ctx !== undefined) {
      ThemeService.apply(ctx, mode, ThemeService.systemDark(ctx));
    }
  }

  private savePlayback(): void {
    AppContext.settings.setDoubleTapSeekMs(this.doubleTapSeekMs);
    AppContext.settings.setSeekStepMs(this.seekStepMs);
    AppContext.settings.setDefaultSpeed(this.defaultSpeed);
    AppContext.settings.setRememberSpeed(this.rememberSpeed);
    AppContext.settings.setAutoPlayNext(this.autoPlayNext);
    AppContext.settings.setAutoHideControlsMs(this.autoHideControlsMs);
    AppContext.settings.setPlayerOrientation(this.playerOrientation);
    AppContext.settings.save();
  }

  private clearCache(): void {
    AppContext.preview.cleanup(0).then(() => AppContext.thumb.cleanup(0)).then(async () => {
      this.cacheSize = await AppContext.thumb.cacheSize() + await AppContext.preview.cacheSize();
      this.getUIContext().getPromptAction().showToast({ message: '缓存已清理' });
    }).catch((err: Error) => {
      console.warn(`清理缓存失败: ${err.message}`);
      this.getUIContext().getPromptAction().showToast({ message: '清理失败，请重试' });
    });
  }

  private saveCoverSeconds(): void {
    const text = this.coverSecondsText.trim();
    const n = Number(text);
    if (text === '' || !Number.isInteger(n) || n < 0 || n > 3600) {
      this.getUIContext().getPromptAction().showToast({ message: '请输入 0-3600 的整数' });
      return;
    }
    AppContext.settings.setCoverFrameSeconds(n);
    AppContext.settings.save();
    AppContext.thumb.setDefaultFrameSeconds(n);
    this.coverSecondsText = `${n}`;
    AppContext.thumb.cleanup(0).then(async () => {
      this.cacheSize = await AppContext.thumb.cacheSize();
      this.getUIContext().getPromptAction().showToast({ message: '已保存，缩略图缓存已清理' });
    }).catch((err: Error) => {
      console.warn(`清理缩略图缓存失败: ${err.message}`);
    });
  }

  private themeIndex(): number {
    return this.themeMode === 'light' ? 1 : this.themeMode === 'dark' ? 2 : 0;
  }

  private orientationIndex(): number {
    return this.playerOrientation === 'landscape' ? 1 : this.playerOrientation === 'portrait' ? 2 : 0;
  }

  @Builder
  private sectionTitle(text: string) {
    Text(text).fontSize(Type.Meta).fontColor(this.colors().textSecondary)
      .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 4 })
  }

  @Builder
  private labelRow(label: string, value: string) {
    Row() {
      Text(label).fontSize(15).fontColor(this.colors().textPrimary).layoutWeight(1)
      Text(value).fontSize(13).fontColor(this.colors().textSecondary)
    }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 10 })
  }

  build() {
    NavDestination() {
      Column() {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Circle }) {
            Image($r('app.media.ic_back')).width(20).height(20)
              .fillColor(this.colors().textPrimary)
          }
          .width(Control.Primary).height(Control.Primary)
          .backgroundColor(this.colors().surfaceAlt)
          .onClick(() => this.pathStack.pop())
          Text('设置').fontSize(Type.Display).fontWeight(FontWeight.Bold)
            .fontColor(this.colors().textPrimary).layoutWeight(1)
        }.width('100%').padding(12)

        Scroll() {
          Column() {
            this.sectionTitle('播放')
            Row({ space: 8 }) {
              Text('双击跳转').fontSize(15).fontColor(this.colors().textPrimary).layoutWeight(1)
              Select(DOUBLE_TAP_LABELS.map((v: string) => {
                const option: SelectOption = { value: v };
                return option;
              }))
                .selected(AppSettings.DOUBLE_TAP_OPTIONS.indexOf(this.doubleTapSeekMs))
                .value(`${Math.round(this.doubleTapSeekMs / 1000)} 秒`)
                .onSelect((index: number) => {
                  this.doubleTapSeekMs = AppSettings.DOUBLE_TAP_OPTIONS[index];
                  this.savePlayback();
                })
            }.width('100%').padding({ left: 16, right: 16, top: 6, bottom: 6 })

            Row({ space: 8 }) {
              Text('快进/快退步长').fontSize(15).fontColor(this.colors().textPrimary).layoutWeight(1)
              Select(SEEK_STEP_LABELS.map((v: string) => {
                const option: SelectOption = { value: v };
                return option;
              }))
                .selected(AppSettings.SEEK_STEP_OPTIONS.indexOf(this.seekStepMs))
                .value(`${Math.round(this.seekStepMs / 1000)} 秒`)
                .onSelect((index: number) => {
                  this.seekStepMs = AppSettings.SEEK_STEP_OPTIONS[index];
                  this.savePlayback();
                })
            }.width('100%').padding({ left: 16, right: 16, top: 6, bottom: 6 })

            Row({ space: 8 }) {
              Text('默认倍速').fontSize(15).fontColor(this.colors().textPrimary).layoutWeight(1)
              Select(SPEED_LABELS.map((v: string) => {
                const option: SelectOption = { value: v };
                return option;
              }))
                .selected(SPEEDS.indexOf(this.defaultSpeed))
                .value(`${this.defaultSpeed}×`)
                .onSelect((index: number) => {
                  this.defaultSpeed = SPEEDS[index];
                  this.savePlayback();
                })
            }.width('100%').padding({ left: 16, right: 16, top: 6, bottom: 6 })

            Row({ space: 12 }) {
              Text('按片记住倍速').fontSize(15).fontColor(this.colors().textPrimary).layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.rememberSpeed })
                .onChange((value: boolean) => {
                  this.rememberSpeed = value;
                  this.savePlayback();
                })
            }.width('100%').padding({ left: 16, right: 16, top: 6, bottom: 6 })

            Row({ space: 12 }) {
              Text('播放结束自动连播').fontSize(15).fontColor(this.colors().textPrimary)
                .layoutWeight(1)
              Toggle({ type: ToggleType.Switch, isOn: this.autoPlayNext })
                .onChange((value: boolean) => {
                  this.autoPlayNext = value;
                  this.savePlayback();
                })
            }.width('100%').padding({ left: 16, right: 16, top: 6, bottom: 6 })

            Row({ space: 8 }) {
              Text('控件自动隐藏').fontSize(15).fontColor(this.colors().textPrimary).layoutWeight(1)
              Select(AUTO_HIDE_LABELS.map((v: string) => {
                const option: SelectOption = { value: v };
                return option;
              }))
                .selected(AppSettings.AUTO_HIDE_OPTIONS.indexOf(this.autoHideControlsMs))
                .value(`${Math.round(this.autoHideControlsMs / 1000)} 秒`)
                .onSelect((index: number) => {
                  this.autoHideControlsMs = AppSettings.AUTO_HIDE_OPTIONS[index];
                  this.savePlayback();
                })
            }.width('100%').padding({ left: 16, right: 16, top: 6, bottom: 6 })

            Row({ space: 8 }) {
              Text('默认屏幕方向').fontSize(15).fontColor(this.colors().textPrimary).layoutWeight(1)
              Select([{ value: '自动' }, { value: '横屏' }, { value: '竖屏' }])
                .selected(this.orientationIndex())
                .value(this.playerOrientation === 'landscape' ? '横屏'
                  : this.playerOrientation === 'portrait' ? '竖屏' : '自动')
                .onSelect((index: number) => {
                  this.playerOrientation = index === 1 ? 'landscape' : index === 2 ? 'portrait' : 'auto';
                  this.savePlayback();
                })
            }.width('100%').padding({ left: 16, right: 16, top: 6, bottom: 10 })

            Divider().color(this.colors().divider)

            this.sectionTitle('外观')
            Row({ space: 8 }) {
              Text('主题').fontSize(15).fontColor(this.colors().textPrimary).layoutWeight(1)
              Select([{ value: '跟随系统' }, { value: '浅色' }, { value: '深色' }])
                .selected(this.themeIndex())
                .value(this.themeMode === 'light' ? '浅色' : this.themeMode === 'dark' ? '深色' : '跟随系统')
                .onSelect((index: number) => {
                  this.applyTheme(index === 1 ? 'light' : index === 2 ? 'dark' : 'system');
                })
            }.width('100%').padding({ left: 16, right: 16, top: 6, bottom: 10 })

            Divider().color(this.colors().divider)

            this.sectionTitle('存储')
            Row({ space: 12 }) {
              Text('缩略图/预览缓存').fontSize(15).fontColor(this.colors().textPrimary)
                .layoutWeight(1)
              Text(`${(this.cacheSize / 1048576).toFixed(1)} MB`)
                .fontSize(13).fontColor(this.colors().textSecondary)
              Button('清理').fontSize(Type.Body).height(Control.Chip)
                .backgroundColor(this.colors().surfaceAlt).fontColor(this.colors().textPrimary)
                .onClick(() => this.clearCache())
            }.width('100%').padding({ left: 16, right: 16, top: 6, bottom: 6 })

            Row({ space: 8 }) {
              Text('默认封面时间（秒）').fontSize(15).fontColor(this.colors().textPrimary)
                .layoutWeight(1)
              TextInput({ text: this.coverSecondsText })
                .type(InputType.Number)
                .width(80)
                .onChange((value: string) => this.coverSecondsText = value)
              Button('保存').fontSize(Type.Body).height(Control.Chip)
                .backgroundColor(this.colors().accent).fontColor(this.colors().onAccent)
                .onClick(() => this.saveCoverSeconds())
            }.width('100%').padding({ left: 16, right: 16, top: 6, bottom: 10 })

            Divider().color(this.colors().divider)

            this.labelRow('版本', `NXplayer ${this.version}`)
            Blank().height(24)
          }.width('100%')
        }
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.colors().background)
    }.hideTitleBar(true)
  }
}
