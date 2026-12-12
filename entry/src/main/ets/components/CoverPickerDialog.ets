import { MediaSource, PlaybackTarget } from '../service/media/MediaSource';
import { FrameExtractor } from '../service/media/FrameExtractor';
import { image } from '@kit.ImageKit';
import { AppTheme } from '../service/theme/AppTheme';

const PREVIEW_WIDTH: number = 480;
const PREVIEW_HEIGHT: number = 270;
const DEBOUNCE_MS: number = 500;

// Frame scrubber for picking a custom cover. Requests are strictly serialized:
// a newer request arriving mid-flight sets `again` and the loop re-runs at the
// latest position. A monotonically increasing requestSeq drops results that were
// overtaken while extracting. Apply is only enabled once the displayed preview
// is settled, and it submits previewPositionMs — the position that produced that
// preview — so the saved cover cannot differ from what the user saw.
@Component
export struct CoverPickerDialog {
  source: MediaSource | undefined = undefined;
  path: string = '';
  // @Prop so a probed duration updates the slider and labels; callers still
  // pass the entry's stored duration, and 0 means "probe it".
  @Prop durationMs: number = 0;
  @State preview: image.PixelMap | undefined = undefined;
  @State positionMs: number = 0;
  @State busy: boolean = false;
  @State scheduled: boolean = false;
  @State applying: boolean = false;
  @State probing: boolean = false;
  @State hint: string = '';
  @StorageProp('isDark') isDark: boolean = false;
  onApplied: (positionMs: number) => void = () => {};
  onCancel: () => void = () => {};
  private requestSeq: number = 0;
  private debounce: number = -1;
  private inFlight: boolean = false;
  private again: boolean = false;
  private active: boolean = true;
  // Position of the frame currently shown in `preview`; -1 until one arrives.
  private previewPositionMs: number = -1;

  aboutToAppear(): void {
    this.active = true;
    this.positionMs = 0;
    this.initPreview().catch((err: Error) => {
      console.warn(`初始化封面预览失败: ${err.message}`);
    });
  }

  aboutToDisappear(): void {
    this.active = false;
    this.scheduled = false;
    if (this.debounce >= 0) {
      clearTimeout(this.debounce);
      this.debounce = -1;
    }
    const pm = this.preview;
    this.preview = undefined;
    if (pm !== undefined) {
      pm.release().catch((err: Error) => {
        console.warn(`释放预览帧失败: ${err.message}`);
      });
    }
  }

  // Unknown duration (RecentEntry.durationMs is optional) would leave the
  // slider at max 1 and every preview at frame 0. Probe with a throwaway frame
  // source first; on failure keep the slider disabled but still preview/allow
  // frame 0.
  private async initPreview(): Promise<void> {
    if (this.durationMs > 0) {
      this.positionMs = Math.floor(this.durationMs / 2);
      await this.requestPreview();
      return;
    }
    this.durationMs = 0;
    const source = this.source;
    if (source !== undefined && this.path !== '') {
      this.probing = true;
      let target: PlaybackTarget | undefined = undefined;
      try {
        target = await source.openForFrame(this.path);
        const probed = await FrameExtractor.duration(target);
        if (this.active && probed > 0) {
          this.durationMs = probed;
          this.positionMs = Math.floor(probed / 2);
        } else if (this.active) {
          this.hint = '无法读取时长，可截取第一帧';
        }
      } catch (e) {
        if (this.active) {
          this.hint = '无法读取时长，可截取第一帧';
        }
      } finally {
        if (target !== undefined) {
          try {
            await source.releaseFrame(target);
          } catch (e) {
            // Best effort; the preview request below opens its own stream.
          }
        }
        this.probing = false;
      }
      if (!this.active) {
        return;
      }
    }
    await this.requestPreview();
  }

  private schedulePreview(): void {
    if (this.debounce >= 0) {
      clearTimeout(this.debounce);
    }
    this.scheduled = true;
    this.debounce = setTimeout(() => {
      this.debounce = -1;
      this.scheduled = false;
      this.requestPreview().catch((err: Error) => {
        console.warn(`取帧失败: ${err.message}`);
      });
    }, DEBOUNCE_MS);
  }

  private async requestPreview(): Promise<void> {
    const source = this.source;
    if (source === undefined || this.path === '') {
      return;
    }
    if (this.inFlight) {
      // Coalesce slider events into one extra run after the current extraction.
      this.again = true;
      return;
    }
    this.inFlight = true;
    this.busy = true;
    try {
      do {
        this.again = false;
        const seq = ++this.requestSeq;
        let target: PlaybackTarget | undefined = undefined;
        try {
          target = await source.openForFrame(this.path);
          // A newer position superseded this request while the frame source was
          // opening; skip the expensive extraction and loop to the new one.
          if (seq === this.requestSeq) {
            // Snapshot the position this frame is extracted at; the preview and
            // apply must refer to the same time even if the slider keeps moving.
            const pos = Math.round(this.positionMs);
            const pm = await FrameExtractor.frame(target, pos, PREVIEW_WIDTH, PREVIEW_HEIGHT);
            if (seq === this.requestSeq && this.active) {
              this.previewPositionMs = pos;
              this.swapPreview(pm);
            } else {
              await pm.release();
            }
          }
        } finally {
          if (target !== undefined) {
            await source.releaseFrame(target);
          }
        }
      } while (this.again && this.active);
    } finally {
      this.inFlight = false;
      this.busy = false;
      // A slide that landed between the loop exit and the flag flip still gets
      // served; otherwise a drag can end on an outdated preview.
      if (this.again && this.active) {
        this.again = false;
        this.requestPreview().catch((err: Error) => {
          console.warn(`取帧失败: ${err.message}`);
        });
      }
    }
  }

  private swapPreview(pm: image.PixelMap): void {
    const old = this.preview;
    this.preview = pm;
    if (old !== undefined) {
      // Give the UI one render pass on the new PixelMap before releasing the
      // previous one it was drawing.
      setTimeout(() => {
        old.release().catch((err: Error) => {
          console.warn(`释放预览帧失败: ${err.message}`);
        });
      }, 1000);
    }
  }

  private apply(): void {
    if (!this.canApply()) {
      return;
    }
    this.applying = true;
    this.onApplied(Math.max(0, this.previewPositionMs));
  }

  // Never apply before the first preview exists: previewPositionMs only means
  // something once a frame has actually been shown.
  private canApply(): boolean {
    return this.source !== undefined && this.preview !== undefined &&
      !this.busy && !this.scheduled && !this.applying && !this.probing;
  }

  build() {
    Column({ space: 12 }) {
      Text(`截取 ${format(this.positionMs)} 作为封面`).fontSize(16)
        .fontColor(AppTheme.colors(this.isDark).textPrimary)
      if (this.hint !== '') {
        Text(this.hint).fontSize(11).fontColor('#c80')
      }
      if (this.preview !== undefined) {
        // Contain keeps the source aspect ratio, so a vertical preview is shown
        // whole against the dark backing instead of being cropped to 16:9.
        Image(this.preview).width('100%').aspectRatio(16 / 9)
          .objectFit(ImageFit.Contain).backgroundColor('#111111')
      } else {
        Column() {
          LoadingProgress().width(36).height(36)
        }
        .width('100%').aspectRatio(16 / 9).justifyContent(FlexAlign.Center)
        .backgroundColor('#111111')
      }
      Row({ space: 8 }) {
        Text(format(this.positionMs)).fontSize(12)
        Slider({ value: this.positionMs, min: 0, max: Math.max(1, this.durationMs) })
          .layoutWeight(1)
          .enabled(!this.probing && this.durationMs > 0)
          .onChange((value: number) => {
            this.positionMs = value;
            this.schedulePreview();
          })
        Text(format(this.durationMs)).fontSize(12)
      }.width('100%')
      Row({ space: 16 }) {
        Button('取消').onClick(() => this.onCancel())
        Button('设为封面').enabled(this.canApply())
          .onClick(() => this.apply())
      }
    }
    .padding(20).width('90%')
    .backgroundColor(AppTheme.colors(this.isDark).surface).borderRadius(12)
  }
}

function format(ms: number): string {
  const total = Math.floor(Math.max(0, ms) / 1000);
  const m = Math.floor(total / 60);
  const s = total % 60;
  return `${m}:${s < 10 ? '0' : ''}${s}`;
}
