import { TimeFormat } from '../utils/TimeFormat';
import { AppTheme } from '../service/theme/AppTheme';

// The player is always dark, so it borrows the dark palette's accent directly
// instead of hard-coding the hex a second time.
const PLAYER_ACCENT: string = AppTheme.colors(true).accent;
const PLAYER_ON_ACCENT: string = AppTheme.colors(true).onAccent;

function speedLabel(value: number): string {
  return Math.abs(value - 1) < 0.001 ? '1.0×' : `${value}×`;
}

// Translucent overlay for the player: title/back bar, a seek slider flanked by
// elapsed/total labels, transport buttons and secondary options. All behavior
// is delegated to the page so the engine state stays in one place.
@Component
export struct PlayerControls {
  @Prop title: string = '';
  @Prop positionMs: number = 0;
  @Prop durationMs: number = 1;
  @Prop playing: boolean = false;
  @Prop locked: boolean = false;
  @Prop currentSpeed: number = 1;
  @Prop seekStepMs: number = 10000;
  @Prop remainingMode: boolean = false;
  @Prop buffering: boolean = false;
  @Prop orientationLabel: string = '自动';
  @Prop hasPrev: boolean = false;
  @Prop hasNext: boolean = false;
  @Prop speedOptions: number[] = [0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4];
  @Prop previewUris: string[] = [];
  @Prop previewIntervalMs: number = 0;
  @Prop previewCount: number = 0;
  @Prop scaleLabel: string = '自适应';
  @Prop subtitleLabel: string = '关';
  @Prop audioLabel: string = '';
  @Prop hasAudioTracks: boolean = false;
  @State scrubbing: boolean = false;
  onBack: () => void = () => {};
  onTogglePlay: () => void = () => {};
  onSeek: (ms: number) => void = () => {};
  onSeekStateChange: (dragging: boolean) => void = () => {};
  onSeekBy: (deltaMs: number) => void = () => {};
  onSpeed: (speed: number) => void = () => {};
  onCustomSpeed: () => void = () => {};
  onScaleMode: (index: number) => void = () => {};
  onOrientationMode: (mode: string) => void = () => {};
  onMenuOpenChange: (open: boolean) => void = () => {};
  onToggleTimeMode: () => void = () => {};
  onLock: () => void = () => {};
  onMore: () => void = () => {};
  onPrev: () => void = () => {};
  onNext: () => void = () => {};
  onBackgroundTap: () => void = () => {};
  onSubtitle: () => void = () => {};
  onAudioTrack: () => void = () => {};

  private previewRatio(): number {
    if (this.durationMs <= 0) {
      return 0.5;
    }
    return Math.max(0, Math.min(1, this.positionMs / this.durationMs));
  }

  private previewIndex(): number {
    if (this.previewIntervalMs <= 0) {
      return -1;
    }
    const raw = Math.floor(this.positionMs / this.previewIntervalMs);
    return Math.min(this.previewCount - 1, Math.max(0, raw));
  }

  private previewUri(): string {
    const index = this.previewIndex();
    return index >= 0 && index < this.previewUris.length ? this.previewUris[index] : '';
  }

  private previewTimeMs(): number {
    const index = this.previewIndex();
    return index >= 0 ? index * this.previewIntervalMs : this.positionMs;
  }

  private durationLabel(): string {
    if (this.remainingMode) {
      const rest = Math.max(0, this.durationMs - this.positionMs);
      return `-${TimeFormat.duration(rest)}`;
    }
    return TimeFormat.duration(this.durationMs);
  }

  private speedMenu(): MenuElement[] {
    const items: MenuElement[] = [];
    for (const value of this.speedOptions) {
      items.push({ value: speedLabel(value), action: () => this.onSpeed(value) });
    }
    items.push({ value: '自定义…', action: () => this.onCustomSpeed() });
    return items;
  }

  private scaleMenu(): MenuElement[] {
    const items: MenuElement[] = [
      { value: '自适应', action: () => this.onScaleMode(0) },
      { value: '填充（裁剪）', action: () => this.onScaleMode(1) },
      { value: '拉伸', action: () => this.onScaleMode(2) }
    ];
    return items;
  }

  private orientationMenu(): MenuElement[] {
    const items: MenuElement[] = [
      { value: '自动', action: () => this.onOrientationMode('auto') },
      { value: '横屏', action: () => this.onOrientationMode('landscape') },
      { value: '竖屏', action: () => this.onOrientationMode('portrait') }
    ];
    return items;
  }

  private menuOptions(): MenuOptions {
    return {
      placement: Placement.Top,
      onAppear: () => this.onMenuOpenChange(true),
      onDisappear: () => this.onMenuOpenChange(false)
    };
  }

  @Builder
  private iconButton(icon: Resource, enabled: boolean, action: () => void,
    hold: (() => void) | undefined = undefined) {
    Button({ type: ButtonType.Circle }) {
      Image(icon).width(26).height(26).fillColor(Color.White)
    }
    .width(48)
    .height(48)
    .backgroundColor('#33FFFFFF')
    .opacity(enabled ? 1 : 0.35)
    .enabled(enabled)
    .onClick(action)
    .gesture(LongPressGesture({ repeat: true, duration: 400 }).onAction(() => {
      if (hold !== undefined) {
        hold();
      }
    }))
  }

  build() {
    Column() {
      if (this.locked) {
        Column({ space: 12 }) {
          Button({ type: ButtonType.Circle }) {
            Image($r('app.media.ic_unlock')).width(30).height(30).fillColor(Color.White)
          }
          .width(56).height(56).backgroundColor('#33FFFFFF')
          .onClick(() => this.onLock())
          Text('已锁定，点击解锁').fontSize(12).fontColor(Color.White)
        }
      } else {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Circle }) {
            Image($r('app.media.ic_back')).width(24).height(24).fillColor(Color.White)
          }
          .width(40).height(40).backgroundColor('#33FFFFFF')
          .onClick(() => this.onBack())
          Text(this.title).fontSize(15).fontColor(Color.White).layoutWeight(1)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Button({ type: ButtonType.Circle }) {
            Image($r('app.media.ic_lock')).width(22).height(22).fillColor(Color.White)
          }
          .width(40).height(40).backgroundColor('#33FFFFFF')
          .onClick(() => this.onLock())
          Button({ type: ButtonType.Circle }) {
            Image($r('app.media.ic_more')).width(22).height(22).fillColor(Color.White)
          }
          .width(40).height(40).backgroundColor('#33FFFFFF')
          .onClick(() => this.onMore())
        }.width('100%').padding(12)

        Blank()

        if (this.scrubbing && this.previewCount > 0 && this.previewIntervalMs > 0) {
          Row() {
            Blank().layoutWeight(Math.max(5, Math.min(95, this.previewRatio() * 100)))
            Column({ space: 2 }) {
              if (this.previewUri() !== '') {
                Image(this.previewUri()).width(160).height(90).objectFit(ImageFit.Contain)
              }
              Text(TimeFormat.duration(this.previewTimeMs())).fontSize(11).fontColor(Color.White)
            }
            .padding(4)
            .backgroundColor('#CC000000')
            .borderRadius(6)
            Blank().layoutWeight(Math.max(5, 100 - Math.min(95, this.previewRatio() * 100)))
          }.width('100%').padding({ left: 16, right: 16 })
        }

        Row({ space: 8 }) {
          Text(TimeFormat.duration(this.positionMs)).fontSize(12).fontColor(Color.White)
          Slider({ value: this.positionMs, min: 0, max: Math.max(1, this.durationMs) })
            .layoutWeight(1)
            .onChange((value: number, mode: SliderChangeMode) => {
              if (mode === SliderChangeMode.Begin) {
                this.scrubbing = true;
                this.onSeekStateChange(true);
              }
              this.onSeek(value);
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                this.scrubbing = false;
                this.onSeekStateChange(false);
              }
            })
          Text(this.durationLabel()).fontSize(12).fontColor(Color.White)
            .onClick(() => this.onToggleTimeMode())
        }.width('100%').padding({ left: 16, right: 16 })

        Row({ space: 14 }) {
          this.iconButton($r('app.media.ic_prev'), this.hasPrev, () => this.onPrev())
          this.iconButton($r('app.media.ic_rewind'), true, () => this.onSeekBy(-this.seekStepMs),
            () => this.onSeekBy(-this.seekStepMs))
          Button({ type: ButtonType.Circle }) {
            Image(this.playing ? $r('app.media.ic_pause') : $r('app.media.ic_play'))
              .width(30).height(30).fillColor(PLAYER_ON_ACCENT)
          }
          .width(56).height(56).backgroundColor(PLAYER_ACCENT)
          .onClick(() => this.onTogglePlay())
          this.iconButton($r('app.media.ic_forward'), true, () => this.onSeekBy(this.seekStepMs),
            () => this.onSeekBy(this.seekStepMs))
          this.iconButton($r('app.media.ic_next'), this.hasNext, () => this.onNext())
        }.width('100%').justifyContent(FlexAlign.Center).padding(12)

        Column() {
          Scroll() {
            Row({ space: 10 }) {
              Button(`字幕 ${this.subtitleLabel}`)
                .fontSize(12)
                .backgroundColor('#33FFFFFF')
                .fontColor(Color.White)
                .onClick(() => this.onSubtitle())
              if (this.hasAudioTracks) {
                Button(`音轨 ${this.audioLabel}`)
                  .fontSize(12)
                  .backgroundColor('#33FFFFFF')
                  .fontColor(Color.White)
                  .onClick(() => this.onAudioTrack())
              }
              Button(`倍速 ${speedLabel(this.currentSpeed)}`)
                .fontSize(12)
                .backgroundColor('#33FFFFFF')
                .fontColor(Color.White)
                .onClick(() => this.onMenuOpenChange(true))
                .bindMenu(this.speedMenu(), this.menuOptions())
              Button(`比例 ${this.scaleLabel}`)
                .fontSize(12)
                .backgroundColor('#33FFFFFF')
                .fontColor(Color.White)
                .onClick(() => this.onMenuOpenChange(true))
                .bindMenu(this.scaleMenu(), this.menuOptions())
              Button(`方向 ${this.orientationLabel}`)
                .fontSize(12)
                .backgroundColor('#33FFFFFF')
                .fontColor(Color.White)
                .onClick(() => this.onMenuOpenChange(true))
                .bindMenu(this.orientationMenu(), this.menuOptions())
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .align(Alignment.Start)
          .width('100%')
          .height(44)
        }.width('100%').padding({ left: 16, right: 16, bottom: 12 })
      }
    }
    .width('100%').height('100%')
    .justifyContent(this.locked ? FlexAlign.Center : FlexAlign.Start)
    .backgroundColor('#66000000')
    .onClick(() => this.onBackgroundTap())
  }
}
