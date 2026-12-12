import { AtomicJsonFile } from '../../utils/AtomicJsonFile';

export interface AppSettingsData {
  coverFrameSeconds: number;
}

// User-tunable, app-wide settings persisted to files/settings.json. Only the
// default (automatic) cover frame is configurable today; manual covers and the
// picker dialog are unaffected by these values.
export class AppSettings {
  static readonly DEFAULT_COVER_FRAME_SECONDS: number = 10;
  static readonly MIN_COVER_FRAME_SECONDS: number = 0;
  static readonly MAX_COVER_FRAME_SECONDS: number = 3600;
  private path: string;
  private data: AppSettingsData;

  constructor(path: string) {
    this.path = path;
    this.data = { coverFrameSeconds: AppSettings.DEFAULT_COVER_FRAME_SECONDS };
  }

  load(): void {
    const fallback: AppSettingsData = { coverFrameSeconds: AppSettings.DEFAULT_COVER_FRAME_SECONDS };
    let seconds: number = AppSettings.DEFAULT_COVER_FRAME_SECONDS;
    try {
      const raw = AtomicJsonFile.read<AppSettingsData>(this.path, fallback);
      const value = raw.coverFrameSeconds;
      if (Number.isFinite(value) && value >= AppSettings.MIN_COVER_FRAME_SECONDS &&
        value <= AppSettings.MAX_COVER_FRAME_SECONDS) {
        seconds = Math.floor(value);
      }
    } catch (e) {
      // A malformed file (null root, wrong shape) falls back to the default.
      seconds = AppSettings.DEFAULT_COVER_FRAME_SECONDS;
    }
    this.data = { coverFrameSeconds: seconds };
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
    this.data.coverFrameSeconds = seconds;
  }
}
