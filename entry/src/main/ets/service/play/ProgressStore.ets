import { ProgressRecord } from '../../model/Types';
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { Limits } from '../../common/Constants';
import { sha1Hex } from '../../utils/Hash';

// A stored position is only worth resuming when it is past the opening credits
// and far enough from the end that the user would not rather just restart.
export function shouldResume(positionMs: number, durationMs: number): boolean {
  return positionMs >= Limits.RESUME_MIN_POS_MS &&
    durationMs > 0 &&
    positionMs <= durationMs - Limits.RESUME_END_MARGIN_MS;
}

// Per-file playback positions keyed by "<sourceId><NUL><path><NUL><size>".
// Insertion order doubles as the LRU order: re-putting a key moves it to the
// tail, and the head is evicted once the cap is exceeded. The backing file is
// rewritten atomically on save(). NUL is built via fromCharCode so the source
// stays free of raw control bytes; it cannot occur in an ID or path.
export class ProgressStore {
  private static readonly SEP: string = String.fromCharCode(0);
  private data: Map<string, ProgressRecord> = new Map();
  private path: string;

  constructor(path: string) {
    this.path = path;
  }

  load(): void {
    const raw = AtomicJsonFile.read<Record<string, ProgressRecord>>(this.path, {});
    this.data.clear();
    for (const key of Object.keys(raw)) {
      this.data.set(key, raw[key]);
    }
    // Oldest entries were serialized first, so trimming the head enforces the
    // cap even if the file was written by an older/larger build.
    while (this.data.size > Limits.PROGRESS_MAX_ENTRIES) {
      const first = this.data.keys().next();
      if (first.done === true) {
        break;
      }
      this.data.delete(first.value);
    }
  }

  save(): void {
    const obj: Record<string, ProgressRecord> = {};
    this.data.forEach((value: ProgressRecord, key: string) => {
      obj[key] = value;
    });
    const dir = this.path.substring(0, this.path.lastIndexOf('/'));
    if (dir !== '') {
      AtomicJsonFile.ensureDir(dir);
    }
    AtomicJsonFile.write(this.path, obj);
  }

  get(key: string): ProgressRecord | undefined {
    return this.data.get(key);
  }

  put(key: string, record: ProgressRecord): void {
    this.data.delete(key);
    this.data.set(key, record);
    while (this.data.size > Limits.PROGRESS_MAX_ENTRIES) {
      const first = this.data.keys().next();
      if (first.done === true) {
        break;
      }
      this.data.delete(first.value);
    }
  }

  remove(key: string): void {
    this.data.delete(key);
  }

  static async keyOf(sourceId: string, path: string, size: number): Promise<string> {
    return await sha1Hex(`${sourceId}${ProgressStore.SEP}${path}${ProgressStore.SEP}${size}`);
  }
}
