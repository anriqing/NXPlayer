import { describe, it, expect } from '@ohos/hypium';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { setSmbCacheDir } from '@ohos/libsmbclient';
import { HybridSmbAdapter, setHybridSmbCacheDir } from '../../../main/ets/service/smb/HybridSmbAdapter';
import { SmbClient, SmbCredential, SmbEntry } from '../../../main/ets/service/smb/SmbClient';
import { Source } from '../../../main/ets/model/Types';

// Parameterized on-device SMB measurement for the Task 4 M0 gate.
//
// Nothing about the NAS is baked in: everything comes from `aa test -s key value`
// parameters. With no parameters the test logs a skip line and passes, so the
// normal suite stays green on every build.
//
// Host, share and credentials are read from AbilityDelegatorArgs.parameters and
// are never written to hilog or the console.

const TAG: string = 'SmbSpike';
const DOMAIN: number = 0x0001;
// Mirrors HybridSmbAdapter.MAX_READ_BYTES (8 MiB) and the head-read sizes.
const PROBE_BYTES: number = 256 * 1024;
const ONE_MIB: number = 1024 * 1024;
const EIGHT_MIB: number = 8 * 1024 * 1024;
// Wait before retrying a read that timed out (once).
const RETRY_DELAY_MS: number = 2000;
// Soak mode logs a progress line at most once per interval.
const SOAK_LOG_INTERVAL_MS: number = 30000;
// Pacing between soak reads to approximate playback bitrate (avoid saturating).
const SOAK_READ_DELAY_MS: number = 500;
// BFS traversal stops descending once a directory reaches this depth (root = 0).
const MAX_DEPTH: number = 3;
// Video container extensions preferred when choosing a file to read.
const PREFERRED_EXTENSIONS: string[] = ['mp4', 'mkv', 'ts', 'm2ts'];

interface QueueItem {
  path: string;
  depth: number;
}

function log(line: string): void {
  const text = `SmbSpike: ${line}`;
  hilog.info(DOMAIN, TAG, '%{public}s', text);
  console.info(text);
}

// `aa test -s key value` delivers keys verbatim (e.g. '-s host'), while other
// harnesses may expose the bare key. Accept either form.
function param(params: Record<string, string>, key: string): string {
  const direct = params[key];
  if (direct !== undefined) {
    return direct;
  }
  const prefixed = params[`-s ${key}`];
  return prefixed === undefined ? '' : prefixed;
}

// Log a non-secret parameter only when it was supplied, so diagnostics never
// imply a value the caller did not pass.
function logParam(params: Record<string, string>, key: string): void {
  if (params[key] !== undefined || params[`-s ${key}`] !== undefined) {
    log(`${key}=${param(params, key)}`);
  }
}

// Credential values (user, password) are never logged; only presence.
function logPresence(params: Record<string, string>, key: string): void {
  const present = param(params, key) !== '';
  log(`${key}Present=${present}`);
}

function hasPreferredExtension(name: string): boolean {
  const lower = name.toLowerCase();
  for (const ext of PREFERRED_EXTENSIONS) {
    if (lower.endsWith(`.${ext}`)) {
      return true;
    }
  }
  return false;
}

// Breadth-first scan (depth <= MAX_DEPTH) for the largest file. Files with a
// preferred video extension win when any exist; otherwise the largest file of
// any type is returned.
async function findLargestFile(client: SmbClient, startRoot: string): Promise<SmbEntry | undefined> {
  let largestPreferred: SmbEntry | undefined = undefined;
  let largestAny: SmbEntry | undefined = undefined;
  const queue: QueueItem[] = [{ path: startRoot, depth: 0 }];

  while (queue.length > 0) {
    const item = queue.shift() as QueueItem;
    const entries = await client.list(item.path);
    for (const entry of entries) {
      if (entry.isDir) {
        if (item.depth < MAX_DEPTH) {
          queue.push({ path: entry.path, depth: item.depth + 1 });
        }
        continue;
      }
      if (largestAny === undefined || entry.size > largestAny.size) {
        largestAny = entry;
      }
      if (hasPreferredExtension(entry.name)) {
        if (largestPreferred === undefined || entry.size > largestPreferred.size) {
          largestPreferred = entry;
        }
      }
    }
  }

  return largestPreferred !== undefined ? largestPreferred : largestAny;
}

function isTimeout(e: Error): boolean {
  const m = e.message.toLowerCase();
  return m.includes('timed out') || m.includes('timeout');
}

function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve) => {
    setTimeout(() => {
      resolve();
    }, ms);
  });
}

// One timed read attempt: logs a "start" line before the await so a hang is
// visible in logs, then logs elapsed ms and bytes on success.
async function measureOnce(client: SmbClient, handle: number, offset: number,
  length: number, label: string): Promise<void> {
  log(`read ${label} start (off=${offset} len=${length})`);
  const started = Date.now();
  const data = await client.read(handle, offset, length);
  const elapsed = Date.now() - started;
  const mib = data.byteLength / ONE_MIB;
  const mibPerSec = elapsed > 0 ? mib * 1000 / elapsed : 0;
  log(`read ${label} bytes=${data.byteLength} in ${elapsed}ms (${mibPerSec.toFixed(2)} MiB/s)`);
  expect(data.byteLength > 0).assertTrue();
}

// Timed read with a single retry on timeout: waits RETRY_DELAY_MS, then reads
// the same range again, logging a "retry" line. Non-timeout errors propagate.
async function measureRead(client: SmbClient, handle: number, offset: number,
  length: number, label: string): Promise<void> {
  try {
    await measureOnce(client, handle, offset, length, label);
  } catch (e) {
    const err = e as Error;
    if (!isTimeout(err)) {
      throw err;
    }
    log(`read ${label} timeout; retry after ${RETRY_DELAY_MS}ms`);
    await delay(RETRY_DELAY_MS);
    await measureOnce(client, handle, offset, length, `${label} retry`);
  }
}

// Soak: reuse the already-open adapter/handle and keep issuing 8 MiB reads at
// deterministic pseudo-random offsets (offset = (i * 8MiB) % (size - len)) until
// soakSeconds elapse. The connection is never re-established, so this exercises
// session stability. Any read error propagates and fails the test. Progress is
// logged at most once per SOAK_LOG_INTERVAL_MS.
async function runSoak(client: SmbClient, handle: number, size: number,
  soakSeconds: number): Promise<void> {
  const len = Math.min(EIGHT_MIB, size);
  const span = Math.max(1, size - len);
  const started = Date.now();
  const deadline = started + soakSeconds * 1000;
  let nextLog = started + SOAK_LOG_INTERVAL_MS;
  let iter = 0;
  log(`soak start seconds=${soakSeconds} readLen=${len} span=${span}`);

  while (Date.now() < deadline) {
    const offset = (iter * EIGHT_MIB) % span;
    const data = await client.read(handle, offset, len);
    if (data.byteLength <= 0) {
      throw new Error(`soak read returned no bytes at offset=${offset}`);
    }
    iter++;
    const now = Date.now();
    if (now >= nextLog) {
      log(`soak iter=${iter} elapsed=${((now - started) / 1000).toFixed(1)}s`);
      nextLog = now + SOAK_LOG_INTERVAL_MS;
    }
    // Pace reads to approximate playback bitrate instead of max throughput.
    await delay(SOAK_READ_DELAY_MS);
  }

  log(`soak done iter=${iter} elapsed=${((Date.now() - started) / 1000).toFixed(1)}s`);
}

async function runSpike(): Promise<void> {
  const args = abilityDelegatorRegistry.getArguments();
  const params: Record<string, string> = args.parameters;

  // Diagnostics: what did `aa test -s key value` actually deliver? The key list
  // and non-secret values make a "skipped" run self-explanatory.
  log(`params keys=[${Object.keys(params).sort().join(',')}]`);
  logParam(params, 'host');
  logParam(params, 'share');
  logParam(params, 'port');
  logParam(params, 'root');
  logPresence(params, 'user');
  logParam(params, 'soak');
  logPresence(params, 'password');

  const host = param(params, 'host');
  const share = param(params, 'share');

  if (host === '' || share === '') {
    if (host === '') {
      log('parameters empty');
    }
    log('skipped (no parameters)');
    return;
  }

  const root = param(params, 'root');
  const user = param(params, 'user');
  const password = param(params, 'password');
  const portText = param(params, 'port');
  const parsedPort = Number.parseInt(portText === '' ? '445' : portText, 10);
  const port = Number.isNaN(parsedPort) ? 445 : parsedPort;
  // Optional soak duration in seconds (`-s soak <n>`); 0 disables soak mode.
  const soakText = param(params, 'soak');
  const parsedSoak = Number.parseInt(soakText === '' ? '0' : soakText, 10);
  const soakSeconds = Number.isNaN(parsedSoak) || parsedSoak < 0 ? 0 : parsedSoak;

  const credential: SmbCredential = { user: user, password: password, domain: '' };
  const source: Source = {
    id: 'spike',
    type: 'smb',
    label: 'spike',
    enabled: true,
    createdAt: 0,
    lastScanAt: 0,
    baselineDone: false,
    smb: { host: host, port: port, share: share, rootPath: root }
  };

  const adapter = new HybridSmbAdapter(credential);
  let handle = -1;
  try {
    // libsmbclient needs a cache directory before any connect. The test ability
    // has no AppContext.init, so set both the main-thread and worker cache dirs.
    const context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext();
    setSmbCacheDir(context.cacheDir);
    setHybridSmbCacheDir(context.cacheDir);

    const connectStart = Date.now();
    await adapter.connect(source);
    log(`connected in ${Date.now() - connectStart}ms`);

    // list() takes a path relative to Source.smb.rootPath, so browse the root
    // with an empty path (root is already applied by the adapter).
    const listStart = Date.now();
    const entries = await adapter.list('');
    log(`list count=${entries.length} in ${Date.now() - listStart}ms`);
    expect(entries.length > 0).assertTrue();

    const target = await findLargestFile(adapter, '');
    if (target === undefined) {
      throw new Error('no files found within depth ' + MAX_DEPTH);
    }
    log(`largest file ${target.path} size=${target.size}B preferred=${hasPreferredExtension(target.name)}`);

    const info = await adapter.stat(target.path);
    log(`stat size=${info.size}B`);
    const size = info.size > 0 ? info.size : target.size;

    handle = await adapter.open(target.path);
    log(`open ok size=${size}B`);

    // 256 KiB probe at offset 0: smallest real network read, most likely to
    // surface a worker/session setup problem quickly.
    const probeLen = Math.min(PROBE_BYTES, size);
    if (probeLen > 0) {
      await measureRead(adapter, handle, 0, probeLen, '256KB@0');
    }

    // 1 MiB head read, clamped to file size.
    const headLen = Math.min(ONE_MIB, size);
    if (headLen > 0) {
      await measureRead(adapter, handle, 0, headLen, '1MB@0');
    }

    // Full 8 MiB head read, clamped to file size.
    const fullLen = Math.min(EIGHT_MIB, size);
    if (fullLen > 0) {
      await measureRead(adapter, handle, 0, fullLen, '8MB@0');
    }

    // 8 MiB random read near the middle, clamped to the remaining bytes.
    const halfway = Math.floor(size / 2);
    const midLen = Math.min(EIGHT_MIB, size - halfway);
    if (midLen > 0) {
      await measureRead(adapter, handle, halfway, midLen, '8MB@50%');
    }

    if (size <= 0) {
      log('file is empty, reads skipped');
    }

    // Optional soak: keep reading through the same session until soakSeconds.
    if (soakSeconds > 0) {
      if (size <= 0) {
        log('soak skipped: empty file');
      } else {
        await runSoak(adapter, handle, size, soakSeconds);
      }
    }
  } catch (e) {
    log(`error ${(e as Error).message}`);
    throw e as Error;
  } finally {
    if (handle >= 0) {
      try {
        await adapter.close(handle);
      } catch (e) {
        log(`close error ${(e as Error).message}`);
      }
    }
    try {
      await adapter.disconnect();
    } catch (e) {
      log(`disconnect error ${(e as Error).message}`);
    }
  }
}

export default function smbSpikeTest() {
  describe('SmbSpike', () => {
    it('measure', 0, async () => {
      await runSpike();
    });
  });
}
