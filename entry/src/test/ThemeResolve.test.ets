import { describe, it, expect } from '@ohos/hypium';
import { AppTheme } from '../main/ets/service/theme/AppTheme';

export default function themeResolveTest() {
  describe('ThemeResolve', () => {
    it('resolvesMode', 0, () => {
      expect(AppTheme.isDark('system', true)).assertTrue();
      expect(AppTheme.isDark('system', false)).assertFalse();
      expect(AppTheme.isDark('dark', false)).assertTrue();
      expect(AppTheme.isDark('light', true)).assertFalse();
    });
    it('colorsDiffer', 0, () => {
      expect(AppTheme.colors(true).background === AppTheme.colors(false).background).assertFalse();
    });
  });
}
