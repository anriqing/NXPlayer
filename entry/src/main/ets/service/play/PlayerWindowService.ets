import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { PlayerOrientation } from '../library/AppSettings';

// Owns the player page's immersive mode and orientation policy. Every call is
// best-effort so a window API failure never blocks playback.
export class PlayerWindowService {
  private win: window.Window | undefined = undefined;

  async attach(ctx: common.UIAbilityContext): Promise<void> {
    try {
      this.win = await window.getLastWindow(ctx);
      await this.enterImmersive();
    } catch (e) {
      console.warn(`进入全屏失败: ${(e as Error).message}`);
    }
  }

  // Temporarily show system bars so a system dialog (gallery save) can be
  // presented over a normal window, then restore the immersive player.
  async enterImmersive(): Promise<void> {
    if (this.win === undefined) {
      return;
    }
    try {
      await this.win.setWindowLayoutFullScreen(true);
      await this.win.setWindowSystemBarEnable([]);
    } catch (e) {
      console.warn(`进入沉浸式失败: ${(e as Error).message}`);
    }
  }

  async exitImmersive(): Promise<void> {
    if (this.win === undefined) {
      return;
    }
    try {
      await this.win.setWindowSystemBarEnable(['status', 'navigation']);
      await this.win.setWindowLayoutFullScreen(false);
    } catch (e) {
      console.warn(`退出沉浸式失败: ${(e as Error).message}`);
    }
  }

  async applyOrientation(mode: PlayerOrientation): Promise<void> {
    if (this.win === undefined) {
      return;
    }
    const orientation = mode === 'landscape'
      ? window.Orientation.AUTO_ROTATION_LANDSCAPE
      : mode === 'portrait'
        ? window.Orientation.AUTO_ROTATION_PORTRAIT
        : window.Orientation.AUTO_ROTATION;
    try {
      await this.win.setPreferredOrientation(orientation);
    } catch (e) {
      console.warn(`设置方向失败: ${(e as Error).message}`);
    }
  }

  async restore(): Promise<void> {
    if (this.win === undefined) {
      return;
    }
    try {
      await this.win.setWindowSystemBarEnable(['status', 'navigation']);
      await this.win.setWindowLayoutFullScreen(false);
      await this.win.setPreferredOrientation(window.Orientation.AUTO_ROTATION);
    } catch (e) {
      console.warn(`恢复窗口失败: ${(e as Error).message}`);
    }
    this.win = undefined;
  }
}
