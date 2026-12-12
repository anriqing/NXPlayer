import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { ThemeMode } from '../library/AppSettings';
import { AppTheme } from './AppTheme';

// Resolves the user's theme choice against the system color mode, publishes
// `isDark` for reactive pages and applies the OS color mode for system UI.
export class ThemeService {
  static systemDark(ctx: common.UIAbilityContext): boolean {
    return ctx.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }

  static refresh(mode: ThemeMode, systemDark: boolean): void {
    AppStorage.setOrCreate('isDark', AppTheme.isDark(mode, systemDark));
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
