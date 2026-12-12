import { ThemeMode } from '../library/AppSettings';

export interface ThemeColors {
  background: string;
  surface: string;
  surfaceAlt: string;
  textPrimary: string;
  textSecondary: string;
  divider: string;
  accent: string;
  onAccent: string;
  danger: string;
  inputBg: string;
}

// Central color tokens for the light/dark palettes. Colors are sampled from the
// app icon: charcoal surfaces, cream text and an amber accent. The player stays
// dark and only borrows the accent and danger values.
export class AppTheme {
  static isDark(mode: ThemeMode, systemDark: boolean): boolean {
    return mode === 'dark' || (mode === 'system' && systemDark);
  }

  static colors(dark: boolean): ThemeColors {
    if (dark) {
      return {
        background: '#14171D',
        surface: '#1E222B',
        surfaceAlt: '#262B36',
        textPrimary: '#F3ECDF',
        textSecondary: '#9AA1AD',
        divider: '#2E3440',
        accent: '#E08A2E',
        onAccent: '#1E222B',
        danger: '#E5675C',
        inputBg: '#2B303C'
      };
    }
    return {
      background: '#FAF7F1',
      surface: '#FFFFFF',
      surfaceAlt: '#F2EDE3',
      textPrimary: '#1E222B',
      textSecondary: '#6E6A62',
      divider: '#E4DCCD',
      accent: '#A85A08',
      onAccent: '#FAF7F1',
      danger: '#B83A2E',
      inputBg: '#F1EBE0'
    };
  }
}
