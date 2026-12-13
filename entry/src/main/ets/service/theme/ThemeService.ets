import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { CustomTheme, ThemeControl } from '@kit.ArkUI';
import { ThemeMode } from '../library/AppSettings';
import { AppTheme } from './AppTheme';

// Recolors the stock ArkUI components (buttons, sliders, switches, dialogs) so
// their defaults follow the app palette instead of the system blue. The light
// and dark sets are both registered; the active color mode picks one.
const COMPONENT_THEME: CustomTheme = {
  colors: {
    brand: '#1FB6A8',
    warning: '#9A6A10',
    alert: '#C0392E',
    fontPrimary: '#131922',
    fontSecondary: '#5F6B7A',
    fontOnPrimary: '#04191B',
    fontOnSecondary: '#131922',
    container: '#F6F8FA',
    compBackgroundPrimary: '#F6F8FA',
    compBackgroundSecondary: '#EDF1F5',
    compBackgroundTertiary: '#FFFFFF',
    compBackgroundNeutral: '#E1E7ED'
  },
  darkColors: {
    brand: '#2FD6C6',
    warning: '#D6A657',
    alert: '#F2685E',
    fontPrimary: '#E9EEF4',
    fontSecondary: '#8B97A6',
    fontOnPrimary: '#07161A',
    fontOnSecondary: '#E9EEF4',
    container: '#0F1318',
    compBackgroundPrimary: '#0F1318',
    compBackgroundSecondary: '#171D25',
    compBackgroundTertiary: '#212832',
    compBackgroundNeutral: '#2A3340'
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
