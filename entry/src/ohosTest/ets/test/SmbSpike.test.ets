import { describe, it, expect } from '@ohos/hypium';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { setSmbCacheDir } from '@ohos/libsmbclient';
import { HybridSmbAdapter } from '../../../main/ets/service/smb/HybridSmbAdapter';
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
// Mirrors HybridSmbAdapter.MAX_READ_BYTES (8 MiB) and the 1 MiB head read.
const ONE_MIB: number = 1024 * 1024;
const EIGHT_MIB: number = 8 * 1024 * 1024;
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

// The password is never logged; only whether one was provided.
function logPasswordPresence(params: Record<string, string>): void {
  const present = param(params, 'password') !== '';
  log(`passwordPresent=${present}`);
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

async function measureRead(client: SmbClient, handle: number, offset: number,
  length: number, label: string): Promise<void> {
  const started = Date.now();
  const data = await client.read(handle, offset, length);
  const elapsed = Date.now() - started;
  const mib = data.byteLength / ONE_MIB;
  const mibPerSec = elapsed > 0 ? mib * 1000 / elapsed : 0;
  log(`read ${label} off=${offset} len=${length} bytes=${data.byteLength} in ${elapsed}ms (${mibPerSec.toFixed(2)} MiB/s)`);
  expect(data.byteLength > 0).assertTrue();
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
  logParam(params, 'user');
  logPasswordPresence(params);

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
    // libsmbclient needs a cache directory before any connect.
    const context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext();
    setSmbCacheDir(context.cacheDir);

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

    // 1 MiB head read, clamped to file size.
    const headLen = Math.min(ONE_MIB, size);
    if (headLen > 0) {
      await measureRead(adapter, handle, 0, headLen, '1MiB@0');
    }

    // Full 8 MiB head read, clamped to file size.
    const fullLen = Math.min(EIGHT_MIB, size);
    if (fullLen > 0) {
      await measureRead(adapter, handle, 0, fullLen, '8MiB@0');
    }

    // 8 MiB random read near the middle, clamped to the remaining bytes.
    const halfway = Math.floor(size / 2);
    const midLen = Math.min(EIGHT_MIB, size - halfway);
    if (midLen > 0) {
      await measureRead(adapter, handle, halfway, midLen, '8MiB@50%');
    }

    if (size <= 0) {
      log('file is empty, reads skipped');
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
