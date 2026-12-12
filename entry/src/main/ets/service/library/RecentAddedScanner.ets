import { MediaItem, ScanResult } from '../../model/Types';
import { Limits } from '../../common/Constants';
import { FileType } from '../../utils/FileType';

export const EXCLUDED_DIRS: string[] = [
  '@eaDir', '#recycle', '$RECYCLE.BIN', 'System Volume Information',
  '.Trash', '.thumbnails', 'lost+found', '.git'
];

export class ScanToken {
  cancelled: boolean = false;
  private pauseFlag: boolean = false;

  cancel(): void {
    this.cancelled = true;
  }

  pause(): void {
    this.pauseFlag = true;
  }

  resume(): void {
    this.pauseFlag = false;
  }

  get paused(): boolean {
    return this.pauseFlag;
  }
}

export interface ScanSource {
  list(path: string): Promise<MediaItem[]>;
}

export async function scanAll(source: ScanSource, token: ScanToken, onProgress: (count: number) => void): Promise<ScanResult> {
  const queue: string[] = [''];
  const entries: MediaItem[] = [];
  let truncated = false;
  let timedOut = false;
  let listErrors = 0;
  let listedDirs = 0;
  let rootFailed = false;
  const deadline = Date.now() + Limits.SCAN_TIMEOUT_MS;
  while (queue.length > 0) {
    // Playback takes priority on slow SMB links; wait between directories
    // instead of cancelling so the scan resumes where it left off.
    while (token.paused && !token.cancelled) {
      await new Promise<void>((resolve) => setTimeout(resolve, 250));
    }
    if (token.cancelled) {
      break;
    }
    if (Date.now() > deadline) {
      timedOut = true;
      break;
    }
    const dir = queue.shift();
    if (dir === undefined) {
      break;
    }
    let children: MediaItem[] = [];
    try {
      children = await source.list(dir);
      listedDirs++;
    } catch (e) {
      // A single unreadable subdirectory is skipped; a failed root means the
      // scan proved nothing about the tree and must be reported as failed.
      listErrors++;
      if (dir === '') {
        rootFailed = true;
      }
      continue;
    }
    for (const child of children) {
      if (token.cancelled) {
        break;
      }
      if (child.isDir) {
        if (EXCLUDED_DIRS.includes(child.name)) {
          continue;
        }
        const depth = child.path.split('/').length;
        if (depth <= Limits.MAX_SCAN_DEPTH) {
          queue.push(child.path);
        }
      } else if (FileType.isVideo(child.name)) {
        if (entries.length >= Limits.MAX_ENTRIES_PER_SOURCE) {
          truncated = true;
          break;
        }
        entries.push(child);
      }
    }
    onProgress(entries.length);
    if (truncated) {
      break;
    }
  }
  const failed = rootFailed && listedDirs === 0;
  return {
    entries: entries,
    truncated: truncated,
    timedOut: timedOut,
    listErrors: listErrors,
    failed: failed
  };
}
