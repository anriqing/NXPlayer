import { MediaItem, ScanResult } from '../../model/Types';
import { Limits } from '../../common/Constants';
import { FileType } from '../../utils/FileType';

export const EXCLUDED_DIRS: string[] = [
  '@eaDir', '#recycle', '$RECYCLE.BIN', 'System Volume Information',
  '.Trash', '.thumbnails', 'lost+found', '.git'
];

export class ScanToken {
  cancelled: boolean = false;

  cancel(): void {
    this.cancelled = true;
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
  const deadline = Date.now() + Limits.SCAN_TIMEOUT_MS;
  while (queue.length > 0) {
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
    } catch (e) {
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
  return { entries: entries, truncated: truncated, timedOut: timedOut };
}
