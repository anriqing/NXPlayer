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
  accentText: string;
  accentSoft: string;
  danger: string;
  dangerSoft: string;
  inputBg: string;
}

// Central color tokens for the light/dark palettes, taken from the app icon:
// graphite surfaces, near-white text and an electric-cyan accent. `accent` is
// the fill (always paired with `onAccent`), `accentText` is the readable
// variant for links and labels, so the accent never has to be darkened to
// stay legible on a light background. The player stays dark and only borrows
// the accent and danger values.
//
// Contrast (WCAG 2.1, all >= 4.5:1 for body text):
//   light: text 16.6, textSecondary 5.1, accentText 5.35, ink on accent 8.6
//   dark:  text 16.0, textSecondary 5.7, accentText 10.3, ink on accent 7.9
export class AppTheme {
  static isDark(mode: ThemeMode, systemDark: boolean): boolean {
    return mode === 'dark' || (mode === 'system' && systemDark);
  }

  static colors(dark: boolean): ThemeColors {
    if (dark) {
      return {
        background: '#0F1318',
        surface: '#171D25',
        surfaceAlt: '#212832',
        textPrimary: '#E9EEF4',
        textSecondary: '#8B97A6',
        divider: '#2A3340',
        accent: '#2FD6C6',
        onAccent: '#07161A',
        accentText: '#5FE3D6',
        accentSoft: '#12312F',
        danger: '#F2685E',
        dangerSoft: '#33191A',
        inputBg: '#1E262F'
      };
    }
    return {
      background: '#F6F8FA',
      surface: '#FFFFFF',
      surfaceAlt: '#EDF1F5',
      textPrimary: '#131922',
      textSecondary: '#5F6B7A',
      divider: '#E1E7ED',
      accent: '#1FB6A8',
      onAccent: '#04191B',
      accentText: '#0A736E',
      accentSoft: '#DCF5F2',
      danger: '#C0392E',
      dangerSoft: '#FBEAE8',
      inputBg: '#EFF3F7'
    };
  }
}
