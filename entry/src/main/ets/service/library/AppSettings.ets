import { AtomicJsonFile } from '../../utils/AtomicJsonFile';

export type ThemeMode = 'system' | 'light' | 'dark';
export type PlayerOrientation = 'auto' | 'landscape' | 'portrait';
export type BrowseSort = 'name' | 'mtime' | 'size';
export type SubtitleFontScale = 'small' | 'medium' | 'large' | 'xlarge';
export type SubtitleColor = 'white' | 'yellow';
export type SubtitleBackground = 'none' | 'translucent' | 'black';
export type SubtitleBottomGap = 'low' | 'medium' | 'high';

export interface AppSettingsData {
  coverFrameSeconds: number;
  themeMode: ThemeMode;
  browseSortMode: BrowseSort;
  browseGridView: boolean;
  browseOnlyPlayable: boolean;
  doubleTapSeekMs: number;
  seekStepMs: number;
  defaultSpeed: number;
  rememberSpeed: boolean;
  autoPlayNext: boolean;
  autoHideControlsMs: number;
  playerOrientation: PlayerOrientation;
  subtitleFontScale: SubtitleFontScale;
  subtitleColor: SubtitleColor;
  subtitleOutline: boolean;
  subtitleBackground: SubtitleBackground;
  subtitleBottomGap: SubtitleBottomGap;
  autoLoadSubtitle: boolean;
  gestureGuideSeen: boolean;
  privacyAccepted: boolean;
}

export interface AppSettingsInput {
  coverFrameSeconds?: number;
  themeMode?: string;
  browseSortMode?: string;
  browseGridView?: boolean;
  browseOnlyPlayable?: boolean;
  doubleTapSeekMs?: number;
  seekStepMs?: number;
  defaultSpeed?: number;
  rememberSpeed?: boolean;
  autoPlayNext?: boolean;
  autoHideControlsMs?: number;
  playerOrientation?: string;
  subtitleFontScale?: string;
  subtitleColor?: string;
  subtitleOutline?: boolean;
  subtitleBackground?: string;
  subtitleBottomGap?: string;
  autoLoadSubtitle?: boolean;
  gestureGuideSeen?: boolean;
  privacyAccepted?: boolean;
}

// User-tunable, app-wide settings persisted to files/settings.json. Missing
// fields fall back to defaults so settings written by older builds keep working.
export class AppSettings {
  static readonly DEFAULT_COVER_FRAME_SECONDS: number = 10;
  static readonly MIN_COVER_FRAME_SECONDS: number = 0;
  static readonly MAX_COVER_FRAME_SECONDS: number = 3600;
  static readonly DOUBLE_TAP_OPTIONS: number[] = [5000, 10000, 20000, 30000];
  static readonly SEEK_STEP_OPTIONS: number[] = [5000, 10000, 15000, 30000];
  static readonly AUTO_HIDE_OPTIONS: number[] = [2000, 4000, 6000, 8000];
  static readonly MIN_SPEED: number = 0.25;
  static readonly MAX_SPEED: number = 4;
  static readonly SPEED_STEP: number = 0.25;

  private path: string;
  private data: AppSettingsData;

  constructor(path: string) {
    this.path = path;
    this.data = AppSettings.normalize(undefined);
  }

  static normalize(raw: AppSettingsInput | undefined): AppSettingsData {
    const input: AppSettingsInput = raw === undefined ? {} : raw;
    return {
      coverFrameSeconds: AppSettings.intInRange(input.coverFrameSeconds,
        AppSettings.DEFAULT_COVER_FRAME_SECONDS, AppSettings.MIN_COVER_FRAME_SECONDS,
        AppSettings.MAX_COVER_FRAME_SECONDS),
      themeMode: AppSettings.pickTheme(input.themeMode),
      browseSortMode: AppSettings.pickSort(input.browseSortMode),
      browseGridView: input.browseGridView === undefined ? true : input.browseGridView,
      browseOnlyPlayable: input.browseOnlyPlayable === true,
      doubleTapSeekMs: AppSettings.pickNumber(input.doubleTapSeekMs,
        AppSettings.DOUBLE_TAP_OPTIONS, 10000),
      seekStepMs: AppSettings.pickNumber(input.seekStepMs, AppSettings.SEEK_STEP_OPTIONS, 10000),
      defaultSpeed: AppSettings.pickSpeed(input.defaultSpeed),
      rememberSpeed: input.rememberSpeed === true,
      autoPlayNext: input.autoPlayNext === undefined ? true : input.autoPlayNext,
      autoHideControlsMs: AppSettings.pickNumber(input.autoHideControlsMs,
        AppSettings.AUTO_HIDE_OPTIONS, 3000),
      playerOrientation: AppSettings.pickOrientation(input.playerOrientation),
      subtitleFontScale: AppSettings.pickSubtitleFontScale(input.subtitleFontScale),
      subtitleColor: AppSettings.pickSubtitleColor(input.subtitleColor),
      subtitleOutline: input.subtitleOutline === undefined ? true : input.subtitleOutline,
      subtitleBackground: AppSettings.pickSubtitleBackground(input.subtitleBackground),
      subtitleBottomGap: AppSettings.pickSubtitleBottomGap(input.subtitleBottomGap),
      autoLoadSubtitle: input.autoLoadSubtitle === undefined ? true : input.autoLoadSubtitle,
      gestureGuideSeen: input.gestureGuideSeen === true,
      privacyAccepted: input.privacyAccepted === true
    };
  }

  private static intInRange(value: number | undefined, fallback: number, min: number,
    max: number): number {
    if (value === undefined || !Number.isFinite(value)) {
      return fallback;
    }
    const n = Math.floor(value);
    return n < min || n > max ? fallback : n;
  }

  private static pickTheme(value: string | undefined): ThemeMode {
    return value === 'light' || value === 'dark' ? value : 'system';
  }

  private static pickSort(value: string | undefined): BrowseSort {
    return value === 'mtime' || value === 'size' ? value : 'name';
  }

  private static pickOrientation(value: string | undefined): PlayerOrientation {
    return value === 'landscape' || value === 'portrait' ? value : 'auto';
  }

  private static pickSubtitleFontScale(value: string | undefined): SubtitleFontScale {
    return value === 'small' || value === 'large' || value === 'xlarge' ? value : 'medium';
  }

  private static pickSubtitleColor(value: string | undefined): SubtitleColor {
    return value === 'yellow' ? 'yellow' : 'white';
  }

  private static pickSubtitleBackground(value: string | undefined): SubtitleBackground {
    return value === 'none' || value === 'black' ? value : 'translucent';
  }

  private static pickSubtitleBottomGap(value: string | undefined): SubtitleBottomGap {
    return value === 'low' || value === 'high' ? value : 'medium';
  }

  private static pickNumber(value: number | undefined, options: number[], fallback: number): number {
    if (value === undefined) {
      return fallback;
    }
    return options.includes(value) ? value : fallback;
  }

  private static pickSpeed(value: number | undefined): number {
    if (value === undefined || !Number.isFinite(value) || value < AppSettings.MIN_SPEED ||
      value > AppSettings.MAX_SPEED) {
      return 1;
    }
    return Math.round(value / AppSettings.SPEED_STEP) * AppSettings.SPEED_STEP;
  }

  load(): void {
    let raw: AppSettingsInput = {};
    try {
      raw = AtomicJsonFile.read<AppSettingsInput>(this.path, {});
    } catch (e) {
      raw = {};
    }
    this.data = AppSettings.normalize(raw);
  }

  save(): void {
    const slash = this.path.lastIndexOf('/');
    if (slash > 0) {
      AtomicJsonFile.ensureDir(this.path.substring(0, slash));
    }
    AtomicJsonFile.write(this.path, this.data);
  }

  getCoverFrameSeconds(): number {
    return this.data.coverFrameSeconds;
  }

  setCoverFrameSeconds(seconds: number): void {
    this.data.coverFrameSeconds = AppSettings.intInRange(seconds,
      AppSettings.DEFAULT_COVER_FRAME_SECONDS, AppSettings.MIN_COVER_FRAME_SECONDS,
      AppSettings.MAX_COVER_FRAME_SECONDS);
  }

  getThemeMode(): ThemeMode {
    return this.data.themeMode;
  }

  setThemeMode(mode: ThemeMode): void {
    this.data.themeMode = mode;
  }

  getBrowseSortMode(): BrowseSort {
    return this.data.browseSortMode;
  }

  setBrowseSortMode(mode: BrowseSort): void {
    this.data.browseSortMode = mode;
  }

  getBrowseGridView(): boolean {
    return this.data.browseGridView;
  }

  setBrowseGridView(grid: boolean): void {
    this.data.browseGridView = grid;
  }

  getBrowseOnlyPlayable(): boolean {
    return this.data.browseOnlyPlayable;
  }

  setBrowseOnlyPlayable(onlyPlayable: boolean): void {
    this.data.browseOnlyPlayable = onlyPlayable;
  }

  getDoubleTapSeekMs(): number {
    return this.data.doubleTapSeekMs;
  }

  setDoubleTapSeekMs(ms: number): void {
    this.data.doubleTapSeekMs = AppSettings.pickNumber(ms, AppSettings.DOUBLE_TAP_OPTIONS, 10000);
  }

  getSeekStepMs(): number {
    return this.data.seekStepMs;
  }

  setSeekStepMs(ms: number): void {
    this.data.seekStepMs = AppSettings.pickNumber(ms, AppSettings.SEEK_STEP_OPTIONS, 10000);
  }

  getDefaultSpeed(): number {
    return this.data.defaultSpeed;
  }

  setDefaultSpeed(speed: number): void {
    this.data.defaultSpeed = AppSettings.pickSpeed(speed);
  }

  getRememberSpeed(): boolean {
    return this.data.rememberSpeed;
  }

  setRememberSpeed(remember: boolean): void {
    this.data.rememberSpeed = remember;
  }

  getAutoPlayNext(): boolean {
    return this.data.autoPlayNext;
  }

  setAutoPlayNext(autoPlayNext: boolean): void {
    this.data.autoPlayNext = autoPlayNext;
  }

  getAutoHideControlsMs(): number {
    return this.data.autoHideControlsMs;
  }

  setAutoHideControlsMs(ms: number): void {
    this.data.autoHideControlsMs = AppSettings.pickNumber(ms, AppSettings.AUTO_HIDE_OPTIONS, 3000);
  }

  getPlayerOrientation(): PlayerOrientation {
    return this.data.playerOrientation;
  }

  setPlayerOrientation(orientation: PlayerOrientation): void {
    this.data.playerOrientation = orientation;
  }

  getSubtitleFontScale(): SubtitleFontScale {
    return this.data.subtitleFontScale;
  }

  setSubtitleFontScale(v: SubtitleFontScale): void {
    this.data.subtitleFontScale = AppSettings.pickSubtitleFontScale(v);
  }

  getSubtitleColor(): SubtitleColor {
    return this.data.subtitleColor;
  }

  setSubtitleColor(v: SubtitleColor): void {
    this.data.subtitleColor = AppSettings.pickSubtitleColor(v);
  }

  getSubtitleOutline(): boolean {
    return this.data.subtitleOutline;
  }

  setSubtitleOutline(v: boolean): void {
    this.data.subtitleOutline = v;
  }

  getSubtitleBackground(): SubtitleBackground {
    return this.data.subtitleBackground;
  }

  setSubtitleBackground(v: SubtitleBackground): void {
    this.data.subtitleBackground = AppSettings.pickSubtitleBackground(v);
  }

  getSubtitleBottomGap(): SubtitleBottomGap {
    return this.data.subtitleBottomGap;
  }

  setSubtitleBottomGap(v: SubtitleBottomGap): void {
    this.data.subtitleBottomGap = AppSettings.pickSubtitleBottomGap(v);
  }

  getAutoLoadSubtitle(): boolean {
    return this.data.autoLoadSubtitle;
  }

  setAutoLoadSubtitle(v: boolean): void {
    this.data.autoLoadSubtitle = v;
  }

  getGestureGuideSeen(): boolean {
    return this.data.gestureGuideSeen;
  }

  setGestureGuideSeen(v: boolean): void {
    this.data.gestureGuideSeen = v;
  }

  getPrivacyAccepted(): boolean {
    return this.data.privacyAccepted;
  }

  setPrivacyAccepted(v: boolean): void {
    this.data.privacyAccepted = v;
  }
}
