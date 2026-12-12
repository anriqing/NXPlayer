import { hilog } from '@kit.PerformanceAnalysisKit';
import { setSmbCacheDir } from '@ohos/libsmbclient';
import { SmbClient, SmbCredential, SmbEntry } from '../service/smb/SmbClient';
import { Libsmb2Adapter } from '../service/smb/Libsmb2Adapter';
import { LibsmbclientAdapter } from '../service/smb/LibsmbclientAdapter';
import { Source } from '../model/Types';

const TAG: string = 'SmbSpike';
const DOMAIN: number = 0x0001;

// Temporary spike page for SMB candidate measurement (M0). It is kept until
// on-device measurement selects an adapter, then removed with the debug route.
@Entry
@Component
struct DebugSmbPage {
  @State host: string = '';
  @State share: string = '';
  @State user: string = '';
  @State password: string = '';
  @State log: string = '';
  @State candidate: number = 0;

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

  private makeAdapter(cred: SmbCredential): SmbClient {
    if (this.candidate === 1) {
      return new LibsmbclientAdapter(cred);
    }
    return new Libsmb2Adapter(cred);
  }

  private candidateName(): string {
    return this.candidate === 1 ? '@ohos/libsmbclient' : '@isaced/libsmb2-ohos';
  }

  private async runSpike(): Promise<void> {
    const name = this.candidateName();
    this.logLine(`candidate ${name}`);
    const started = Date.now();
    const cred: SmbCredential = { user: this.user, password: this.password, domain: '' };
    const adapter = this.makeAdapter(cred);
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

      const file = entries.find((e: SmbEntry) => !e.isDir);
      if (file !== undefined) {
        const info = await adapter.stat(file.path);
        this.logLine(`stat size=${info.size} mtime=${info.mtime === undefined ? 'none' : info.mtime}`);
        const want = Math.min(1024 * 1024, info.size);
        if (want > 0) {
          const handle = await adapter.open(file.path);
          const readStart = Date.now();
          const data = await adapter.read(handle, 0, want);
          const elapsed = Date.now() - readStart;
          const mib = data.byteLength / (1024 * 1024);
          const mibPerSec = elapsed > 0 ? (mib * 1000 / elapsed).toFixed(2) : 'n/a';
          this.logLine(`read ${data.byteLength} bytes in ${elapsed}ms (${mibPerSec} MiB/s)`);
          await adapter.close(handle);
        } else {
          this.logLine('first file is empty, read skipped');
        }
      } else {
        this.logLine('no file at share root, read skipped');
      }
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
      Select([{ value: '@isaced/libsmb2-ohos' }, { value: '@ohos/libsmbclient' }])
        .selected(this.candidate)
        .value(this.candidateName())
        .onSelect((index: number) => this.candidate = index)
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
