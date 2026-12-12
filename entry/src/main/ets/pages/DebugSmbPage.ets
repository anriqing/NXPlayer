import { hilog } from '@kit.PerformanceAnalysisKit';
import { setSmbCacheDir } from '@ohos/libsmbclient';
import { SmbClient, SmbCredential, SmbEntry } from '../service/smb/SmbClient';
import { SmbClientFactory } from '../service/smb/SmbClientFactory';
import { Source } from '../model/Types';

const TAG: string = 'SmbSpike';
const DOMAIN: number = 0x0001;
// Read cap, kept in sync with HybridSmbAdapter.MAX_READ_BYTES (8 MiB).
const READ_BYTES: number = 8 * 1024 * 1024;

// Temporary spike page for the M0 hybrid SMB measurement. It times real network
// operations (list + random reads through the hybrid adapter) and logs MiB/s
// under the SmbSpike tag. Credentials are entered by the user and never logged.
// Kept until on-device measurement is recorded, then removed with the debug route.
@Entry
@Component
struct DebugSmbPage {
  @State host: string = '';
  @State share: string = '';
  @State user: string = '';
  @State password: string = '';
  @State log: string = '';

  aboutToAppear(): void {
    try {
      const ctx = this.getUIContext().getHostContext();
      if (ctx !== undefined && ctx.cacheDir !== undefined) {
        setSmbCacheDir(ctx.cacheDir);
      }
    } catch (e) {
      this.logLine(`cache dir not configured: ${(e as Error).message}`);
    }
  }

  private logLine(line: string): void {
    this.log += `${line}\n`;
    hilog.info(DOMAIN, TAG, '%{public}s', line);
  }

  private async timeRead(adapter: SmbClient, token: number, offset: number,
    length: number, label: string): Promise<void> {
    const start = Date.now();
    const data = await adapter.read(token, offset, length);
    const elapsed = Date.now() - start;
    const mib = data.byteLength / (1024 * 1024);
    const mibPerSec = elapsed > 0 ? (mib * 1000 / elapsed).toFixed(2) : 'n/a';
    this.logLine(`read @${label} off=${offset} ${data.byteLength}B in ${elapsed}ms (${mibPerSec} MiB/s)`);
  }

  private async runSpike(): Promise<void> {
    this.logLine('adapter HybridSmbAdapter (libsmb2 metadata + libsmbclient reads)');
    const started = Date.now();
    const cred: SmbCredential = { user: this.user, password: this.password, domain: '' };
    const adapter: SmbClient = SmbClientFactory.create(cred);
    const fakeSource: Source = {
      id: 'debug',
      type: 'smb',
      label: 'debug',
      enabled: true,
      createdAt: 0,
      lastScanAt: 0,
      baselineDone: false,
      smb: { host: this.host, port: 445, share: this.share, rootPath: '' }
    };
    try {
      const connectStart = Date.now();
      await adapter.connect(fakeSource);
      this.logLine(`connect in ${Date.now() - connectStart}ms`);

      const listStart = Date.now();
      const entries = await adapter.list('');
      this.logLine(`list ${entries.length} entries in ${Date.now() - listStart}ms`);

      const file = entries.find((e: SmbEntry) => !e.isDir && e.size > 0);
      if (file === undefined) {
        this.logLine('no non-empty file at share root, reads skipped');
        return;
      }
      const token = await adapter.open(file.path);
      this.logLine(`open ${file.name} size=${file.size}`);

      // Head read: real network I/O, clamped to file size and the 8 MiB cap.
      const headLen = Math.min(READ_BYTES, file.size);
      await this.timeRead(adapter, token, 0, headLen, 'head');

      // Mid-file random read at ~50% offset.
      const halfOffset = Math.floor(file.size / 2);
      const halfLen = Math.min(READ_BYTES, file.size - halfOffset);
      if (halfLen > 0) {
        await this.timeRead(adapter, token, halfOffset, halfLen, '50%');
      } else {
        this.logLine('file too small for a 50% offset read');
      }

      await adapter.close(token);
      this.logLine(`total ${Date.now() - started}ms`);
    } catch (e) {
      this.logLine(`error: ${(e as Error).message}`);
    } finally {
      try {
        await adapter.disconnect();
      } catch (e) {
        this.logLine(`disconnect error: ${(e as Error).message}`);
      }
    }
  }

  build() {
    Column({ space: 8 }) {
      Text('SMB spike (credentials are not logged)').fontSize(16).fontWeight(FontWeight.Bold)
      TextInput({ placeholder: 'host/IP', text: this.host })
        .onChange((v: string) => this.host = v)
      TextInput({ placeholder: 'share', text: this.share })
        .onChange((v: string) => this.share = v)
      TextInput({ placeholder: 'user', text: this.user })
        .onChange((v: string) => this.user = v)
      TextInput({ placeholder: 'password', text: this.password }).type(InputType.Password)
        .onChange((v: string) => this.password = v)
      Button('Run Spike').onClick(() => {
        this.log = '';
        this.runSpike();
      })
      Scroll() {
        Text(this.log).fontSize(12)
      }
      .height(240)
      .width('100%')
    }
    .padding(16)
    .width('100%')
    .height('100%')
  }
}
