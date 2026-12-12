import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { CustomTheme, ThemeControl } from '@kit.ArkUI';
import { ThemeMode } from '../library/AppSettings';
import { AppTheme } from './AppTheme';

// Recolors the stock ArkUI components (buttons, sliders, switches, dialogs) so
// their defaults follow the app palette instead of the system blue. The light
// and dark sets are both registered; the active color mode picks one.
const COMPONENT_THEME: CustomTheme = {
  colors: {
    brand: '#A85A08',
    warning: '#B4761F',
    alert: '#B83A2E',
    fontPrimary: '#1E222B',
    fontSecondary: '#6E6A62',
    fontOnPrimary: '#FAF7F1',
    fontOnSecondary: '#1E222B',
    container: '#FAF7F1',
    compBackgroundPrimary: '#FAF7F1',
    compBackgroundSecondary: '#F2EDE3',
    compBackgroundTertiary: '#FFFFFF',
    compBackgroundNeutral: '#E4DCCD'
  },
  darkColors: {
    brand: '#E08A2E',
    warning: '#C9903F',
    alert: '#E5675C',
    fontPrimary: '#F3ECDF',
    fontSecondary: '#9AA1AD',
    fontOnPrimary: '#1E222B',
    fontOnSecondary: '#F3ECDF',
    container: '#14171D',
    compBackgroundPrimary: '#14171D',
    compBackgroundSecondary: '#1E222B',
    compBackgroundTertiary: '#262B36',
    compBackgroundNeutral: '#2E3440'
  }
};

// Resolves the user's theme choice against the system color mode, publishes
// `isDark` for reactive pages and applies the OS color mode for system UI.
export class ThemeService {
  static systemDark(ctx: common.UIAbilityContext): boolean {
    return ctx.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }

  static refresh(mode: ThemeMode, systemDark: boolean): void {
    AppStorage.setOrCreate('isDark', AppTheme.isDark(mode, systemDark));
  }

  // Called once the window stage has loaded its content, as ThemeControl
  // requires; the theme then stays registered for the ability's lifetime.
  static applyComponentTheme(): void {
    try {
      ThemeControl.setDefaultTheme(COMPONENT_THEME);
    } catch (e) {
      console.warn(`应用组件主题失败: ${(e as Error).message}`);
    }
  }

  static apply(ctx: common.UIAbilityContext, mode: ThemeMode, systemDark: boolean): void {
    ThemeService.refresh(mode, systemDark);
    try {
      // Resolve "system" to the current mode instead of COLOR_MODE_NOT_SET:
      // resetting the color mode at runtime rebuilds the ability on this device.
      const dark = mode === 'dark' || (mode === 'system' && systemDark);
      ctx.getApplicationContext().setColorMode(
        dark ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
          : ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    } catch (e) {
      console.warn(`应用主题失败: ${(e as Error).message}`);
    }
  }
}
