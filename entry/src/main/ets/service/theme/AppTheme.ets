import { ThemeMode } from '../library/AppSettings';

export interface ThemeColors {
  background: string;
  surface: string;
  surfaceAlt: string;
  textPrimary: string;
  textSecondary: string;
  divider: string;
  accent: string;
  danger: string;
  inputBg: string;
}

// Central color tokens for the light/dark palettes. The player stays dark and
// does not use these tokens.
export class AppTheme {
  static isDark(mode: ThemeMode, systemDark: boolean): boolean {
    return mode === 'dark' || (mode === 'system' && systemDark);
  }

  static colors(dark: boolean): ThemeColors {
    if (dark) {
      return {
        background: '#121212',
        surface: '#1E1E1E',
        surfaceAlt: '#252525',
        textPrimary: '#F2F2F2',
        textSecondary: '#9E9E9E',
        divider: '#333333',
        accent: '#22AA77',
        danger: '#E5534B',
        inputBg: '#2A2A2A'
      };
    }
    return {
      background: '#FFFFFF',
      surface: '#FFFFFF',
      surfaceAlt: '#F5F5F5',
      textPrimary: '#1A1A1A',
      textSecondary: '#888888',
      divider: '#E5E5E5',
      accent: '#22AA77',
      danger: '#CC3333',
      inputBg: '#F2F2F2'
    };
  }
}
