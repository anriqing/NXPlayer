import { Source, MediaItem, ScanResult } from '../../model/Types';
import { MediaSource } from '../media/MediaSource';
import { MediaSourceFactory } from '../media/MediaSourceFactory';
import { LocalHttpServer } from '../http/LocalHttpServer';
import { SmbCredential } from '../smb/SmbClient';
import { SourceStore } from './SourceStore';
import { CredentialStore } from './CredentialStore';
import { RecentIndexStore } from './RecentIndexStore';
import { mergeEntries, MergeInput } from './RecentAddedIndex';
import { scanAll, ScanSource, ScanToken } from './RecentAddedScanner';
import { shouldScan } from './ScanPolicy';

class MediaScanSource implements ScanSource {
  private source: MediaSource;

  constructor(source: MediaSource) {
    this.source = source;
  }

  list(path: string): Promise<MediaItem[]> {
    return this.source.list(path);
  }
}

export type SourceFactory = (source: Source, cred: SmbCredential) => Promise<MediaSource>;

export interface ScanOutcome {
  status: string;
}

// Application-wide scan scheduler. It owns baseline/incremental/partial logic,
// runs one source at a time and pauses between directories while playback is
// active. Pages observe AppStorage state instead of driving their own scans.
export class ScanCoordinator {
  private sourceStore: SourceStore;
  private credentials: CredentialStore;
  private indexStore: RecentIndexStore;
  private server: LocalHttpServer;
  private createSource: SourceFactory;
  private running: Promise<void> | undefined = undefined;
  private token: ScanToken | undefined = undefined;
  private playbackActive: boolean = false;

  constructor(sourceStore: SourceStore, credentials: CredentialStore,
    indexStore: RecentIndexStore, server: LocalHttpServer, createSource?: SourceFactory) {
    this.sourceStore = sourceStore;
    this.credentials = credentials;
    this.indexStore = indexStore;
    this.server = server;
    this.createSource = createSource === undefined
      ? (source: Source, cred: SmbCredential): Promise<MediaSource> =>
        MediaSourceFactory.create(source, this.server, cred)
      : createSource;
  }

  setPlaybackActive(active: boolean): void {
    this.playbackActive = active;
    if (this.token !== undefined) {
      if (active) {
        this.token.pause();
      } else {
        this.token.resume();
      }
    }
  }

  ensureScanned(force: boolean = false): Promise<void> {
    return this.startRun(force, false);
  }

  // Auto-run on launch/home: builds missing baselines only. Routine
  // incremental scans wait for an explicit pull-to-refresh instead.
  ensureBaselineScanned(): Promise<void> {
    if (this.running !== undefined) {
      return this.running;
    }
    const pending = this.sourceStore.list().filter((s: Source) =>
      s.enabled && !s.baselineDone);
    if (pending.length === 0) {
      return Promise.resolve();
    }
    return this.startRun(false, true);
  }

  private startRun(force: boolean, baselineOnly: boolean): Promise<void> {
    if (this.running !== undefined) {
      return this.running;
    }
    const run = this.run(force, baselineOnly);
    this.running = run.then(() => {
      this.running = undefined;
    }).catch((err: Error) => {
      this.running = undefined;
      console.warn(`扫描失败: ${err.message}`);
    });
    return this.running;
  }

  async scanSourceNow(sourceId: string): Promise<void> {
    if (this.running !== undefined) {
      await this.running;
    }
    const source = this.sourceStore.get(sourceId);
    if (source === undefined || !source.enabled) {
      return;
    }
    const token = new ScanToken();
    this.token = token;
    if (this.playbackActive) {
      token.pause();
    }
    this.publish(true, 0, source.label, false, false);
    try {
      await this.scanOne(source, token, (count: number) => {
        this.publish(true, count, source.label, false, false);
      });
    } finally {
      this.token = undefined;
      this.publish(false, 0, '', false, false);
      AppStorage.setOrCreate('scanDoneToken', Date.now());
    }
  }

  private async run(force: boolean, baselineOnly: boolean): Promise<void> {
    const token = new ScanToken();
    this.token = token;
    if (this.playbackActive) {
      token.pause();
    }
    let partial = false;
    let failed = false;
    this.publish(true, 0, '', false, false);
    try {
      const sources = this.sourceStore.list().filter((s: Source) => s.enabled);
      for (const source of sources) {
        if (token.cancelled) {
          break;
        }
        const current = this.sourceStore.get(source.id) ?? source;
        if (baselineOnly && current.baselineDone) {
          continue;
        }
        if (!shouldScan(current.lastScanAt, current.baselineDone, Date.now(), force)) {
          continue;
        }
        this.publish(true, 0, current.label, partial, failed);
        const outcome = await this.scanOne(current, token, (count: number) => {
          this.publish(true, count, current.label, partial, failed);
        });
        if (outcome === 'failed') {
          failed = true;
        } else if (outcome === 'partial') {
          partial = true;
        }
      }
    } finally {
      this.token = undefined;
      this.publish(false, 0, '', partial, failed);
      AppStorage.setOrCreate('scanDoneToken', Date.now());
    }
  }

  private async scanOne(source: Source, token: ScanToken,
    onProgress: (count: number) => void): Promise<string> {
    const credential = await this.credentials.get(source.id);
    const cred: SmbCredential = credential === undefined
      ? { user: '', password: '', domain: '' }
      : credential;
    let mediaSource: MediaSource;
    try {
      mediaSource = await this.createSource(source, cred);
    } catch (e) {
      this.markError(source.id);
      return 'failed';
    }
    if (token.cancelled) {
      return 'ok';
    }
    const loaded = this.indexStore.load(source.id);
    const current = this.sourceStore.get(source.id) ?? source;
    if (loaded.corrupted) {
      current.baselineDone = false;
      current.baselineAt = undefined;
      this.sourceStore.update(current);
    }
    const baselineMode = !current.baselineDone;
    const scanStart = Date.now();
    const result: ScanResult = await scanAll(new MediaScanSource(mediaSource), token, onProgress);
    if (token.cancelled) {
      return 'ok';
    }
    if (result.failed === true) {
      this.markError(source.id);
      return 'failed';
    }
    const partial = result.truncated || result.timedOut === true;
    const now = Date.now();
    const input: MergeInput = {
      sourceId: current.id,
      items: result.entries,
      scanStart: scanStart,
      baselineMode: baselineMode,
      partial: partial
    };
    const merged = mergeEntries(this.indexStore.load(current.id).entries, input, now);
    this.indexStore.save(current.id, merged);
    current.lastScanAt = now;
    if (!partial && baselineMode) {
      current.baselineDone = true;
      current.baselineAt = Math.max(now, scanStart + 1);
    }
    this.sourceStore.update(current);
    this.clearError(current.id);
    return partial ? 'partial' : 'ok';
  }

  private publish(running: boolean, count: number, label: string,
    partial: boolean, failed: boolean): void {
    AppStorage.setOrCreate('scanRunning', running);
    AppStorage.setOrCreate('scanCount', count);
    AppStorage.setOrCreate('scanLabel', label);
    AppStorage.setOrCreate('scanPartial', partial);
    AppStorage.setOrCreate('scanFailed', failed);
  }

  private markError(sourceId: string): void {
    const current: string[] = AppStorage.get<string[]>('sourceErrors') ?? [];
    if (!current.includes(sourceId)) {
      const next = current.slice();
      next.push(sourceId);
      AppStorage.setOrCreate('sourceErrors', next);
    }
  }

  private clearError(sourceId: string): void {
    const current: string[] = AppStorage.get<string[]>('sourceErrors') ?? [];
    if (current.includes(sourceId)) {
      AppStorage.setOrCreate('sourceErrors',
        current.filter((id: string) => id !== sourceId));
    }
  }
}
