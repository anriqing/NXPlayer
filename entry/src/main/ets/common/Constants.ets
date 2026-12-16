export class Limits {
  static readonly MAX_SOURCES: number = 32;
  static readonly MAX_SCAN_DEPTH: number = 8;
  static readonly MAX_ENTRIES_PER_SOURCE: number = 20000;
  static readonly SCAN_TIMEOUT_MS: number = 180000;
  static readonly NEW_BADGE_DAYS: number = 7;
  static readonly MISSING_CLEANUP_DAYS: number = 7;
  static readonly INCREMENTAL_MIN_INTERVAL_MS: number = 600000;
  static readonly THUMB_CACHE_MAX_BYTES: number = 300 * 1024 * 1024;
  static readonly THUMB_WIDTH: number = 480;
  static readonly THUMB_HEIGHT: number = 270;
  static readonly COMPAT_MAX_RECORDS: number = 2000;
  static readonly PREVIEW_WIDTH: number = 160;
  static readonly PREVIEW_HEIGHT: number = 90;
  static readonly PREVIEW_QUALITY: number = 60;
  static readonly PREVIEW_CACHE_MAX_BYTES: number = 200 * 1024 * 1024;
  static readonly COVER_WIDTH: number = 720;
  static readonly COVER_HEIGHT: number = 405;
  // Slow or broken files must not stall the serial thumbnail queue. Each native
  // metadata/frame call is bounded, and a whole thumbnail job gets one overall
  // budget (duration probe + frame extraction + packing + write).
  static readonly DURATION_TIMEOUT_MS: number = 8000;
  static readonly FRAME_TIMEOUT_MS: number = 12000;
  static readonly THUMB_JOB_TIMEOUT_MS: number = 20000;
  static readonly PROGRESS_MAX_ENTRIES: number = 5000;
  static readonly HISTORY_MAX_ENTRIES: number = 300;
  static readonly PROGRESS_SAVE_INTERVAL_MS: number = 5000;
  static readonly RESUME_MIN_POS_MS: number = 10000;
  static readonly RESUME_END_MARGIN_MS: number = 30000;
  static readonly HTTP_PORT_START: number = 18080;
  static readonly HTTP_PORT_END: number = 18099;
  static readonly HTTP_MAX_CONNECTIONS: number = 4;
  static readonly READ_AHEAD_WINDOW: number = 8 * 1024 * 1024;
  static readonly MAX_ACTIVE_STREAMS: number = 2;
  static readonly INDEX_DEBOUNCE_MS: number = 2000;
  static readonly SUBTITLE_MAX_BYTES: number = 2 * 1024 * 1024;
  static readonly SUBTITLE_PREFS_MAX_ENTRIES: number = 1000;
}

export class Paths {
  static readonly SOURCES: string = 'sources.json';
  static readonly RECENT_DIR: string = 'recent';
  static readonly COVERS_DIR: string = 'covers';
  static readonly COVER_INDEX: string = 'covers/index.json';
  static readonly PROGRESS: string = 'progress.json';
  static readonly THUMB_DIR: string = 'thumbs';
  static readonly PREVIEW_DIR: string = 'previews';
}
