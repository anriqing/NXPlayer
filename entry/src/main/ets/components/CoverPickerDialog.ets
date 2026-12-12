import { MediaSource, PlaybackTarget } from '../service/media/MediaSource';
import { FrameExtractor } from '../service/media/FrameExtractor';
import { image } from '@kit.ImageKit';

const PREVIEW_WIDTH: number = 480;
const PREVIEW_HEIGHT: number = 270;
const DEBOUNCE_MS: number = 500;

// Frame scrubber for picking a custom cover. Requests are strictly serialized
// because LocalSource/SmbSource track one frame fd per path; a newer request
// arriving mid-flight sets `again` and the loop re-runs at the latest position.
// A monotonically increasing requestSeq drops results that were overtaken while
// extracting, and `busy` disables apply so the canvas cannot change under it.
@Component
export struct CoverPickerDialog {
  source: MediaSource | undefined = undefined;
  path: string = '';
  durationMs: number = 0;
  @State preview: image.PixelMap | undefined = undefined;
  @State positionMs: number = 0;
  @State busy: boolean = false;
  onApplied: (positionMs: number) => void = () => {};
  onCancel: () => void = () => {};
  private requestSeq: number = 0;
  private debounce: number = -1;
  private inFlight: boolean = false;
  private again: boolean = false;
  private active: boolean = true;

  aboutToAppear(): void {
    this.active = true;
    this.positionMs = Math.floor(Math.max(0, this.durationMs) / 2);
    this.requestPreview().catch((err: Error) => {
      console.warn(`取帧失败: ${err.message}`);
    });
  }

  aboutToDisappear(): void {
    this.active = false;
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

  private schedulePreview(): void {
    if (this.debounce >= 0) {
      clearTimeout(this.debounce);
    }
    this.debounce = setTimeout(() => {
      this.debounce = -1;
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
            const pm = await FrameExtractor.frame(target, this.positionMs, PREVIEW_WIDTH, PREVIEW_HEIGHT);
            if (seq === this.requestSeq && this.active) {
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

  build() {
    Column({ space: 12 }) {
      Text(`截取 ${format(this.positionMs)} 作为封面`).fontSize(16)
      if (this.preview !== undefined) {
        Image(this.preview).width('100%').aspectRatio(16 / 9).objectFit(ImageFit.Cover)
      } else {
        Column() {
          LoadingProgress().width(36).height(36)
        }
        .width('100%').aspectRatio(16 / 9).justifyContent(FlexAlign.Center)
        .backgroundColor('#222222')
      }
      Row({ space: 8 }) {
        Text(format(this.positionMs)).fontSize(12)
        Slider({ value: this.positionMs, min: 0, max: Math.max(1, this.durationMs) })
          .layoutWeight(1)
          .onChange((value: number) => {
            this.positionMs = value;
            this.schedulePreview();
          })
        Text(format(this.durationMs)).fontSize(12)
      }.width('100%')
      Row({ space: 16 }) {
        Button('取消').onClick(() => this.onCancel())
        Button('设为封面').enabled(!this.busy)
          .onClick(() => this.onApplied(Math.round(this.positionMs)))
      }
    }
    .padding(20).width('90%').backgroundColor(Color.White).borderRadius(12)
  }
}

function format(ms: number): string {
  const total = Math.floor(Math.max(0, ms) / 1000);
  const m = Math.floor(total / 60);
  const s = total % 60;
  return `${m}:${s < 10 ? '0' : ''}${s}`;
}
