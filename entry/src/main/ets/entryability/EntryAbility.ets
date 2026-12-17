import {
  AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want
} from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { AppContext } from '../common/AppContext';
import { ThemeService } from '../service/theme/ThemeService';

const DOMAIN = 0x0000;

// Exposed to pages via @StorageProp('windowWidthVp'); pages pick their layout
// breakpoint from it (phone portrait vs tablet/landscape).
const WINDOW_WIDTH_KEY = 'windowWidthVp';

function publishWindowWidth(widthPx: number): void {
  AppStorage.setOrCreate(WINDOW_WIDTH_KEY, px2vp(widthPx));
}

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | undefined = undefined;
  private sizeListener: (size: window.Size) => void = (size: window.Size) => {
    publishWindowWidth(size.width);
  };

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppContext.init(this.context);
    ThemeService.apply(this.context, AppContext.settings.getThemeMode(),
      ThemeService.systemDark(this.context));
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    // Never call setColorMode here: it would re-enter this callback and loop.
    const systemDark = newConfig.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    ThemeService.refresh(AppContext.settings.getThemeMode(), systemDark);
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    // Publish the theme before the first page builds so its initial render
    // already uses the right palette.
    ThemeService.apply(this.context, AppContext.settings.getThemeMode(),
      ThemeService.systemDark(this.context));

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
      ThemeService.applyComponentTheme();
    });

    // Seed the current width, then keep it current on rotation / resize so the
    // grids reflow without needing a page restart.
    windowStage.getMainWindow((err: BusinessError, win: window.Window) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to get main window. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      this.mainWindow = win;
      publishWindowWidth(win.getWindowProperties().windowRect.width);
      try {
        win.on('windowSizeChange', this.sizeListener);
      } catch (e) {
        hilog.error(DOMAIN, 'testTag', 'Failed to watch window size: %{public}s', JSON.stringify(e));
      }
    });

    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
    if (this.mainWindow !== undefined) {
      try {
        this.mainWindow.off('windowSizeChange', this.sizeListener);
      } catch (e) {
        hilog.error(DOMAIN, 'testTag', 'Failed to unwatch window size: %{public}s', JSON.stringify(e));
      }
      this.mainWindow = undefined;
    }
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
    // Refresh the library indexes on every return to the app; the coordinator
    // throttles per-source work and pauses while playback is active. Skip
    // until the user has accepted the privacy policy on the gate screen.
    if (AppContext.settings.getPrivacyAccepted()) {
      AppContext.scan.ensureScanned(false);
    }
    ThemeService.apply(this.context, AppContext.settings.getThemeMode(),
      ThemeService.systemDark(this.context));
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}