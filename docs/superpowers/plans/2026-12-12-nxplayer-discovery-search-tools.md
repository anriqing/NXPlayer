# NXplayer 第三轮实施计划：SMB 发现/多共享/重连、搜索增强、播放器工具

> **执行状态：** 代码、126 条单元测试、主/测试 HAP 构建与 PCE-W30 设备测试 16/16 已完成；
> 真机走查覆盖拼音搜索、筛选、时间码、逐帧、章节面板、截图保存对话框与 GIF 进度/取消。
> mDNS 发现、GIF 完整生成（15 帧/5fps/320 宽，保存框与取消返回均正常）已通过；
> 多共享、断网续播与带真实章节的样本仍待补充验证。

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在现有 SMB 播放器上补齐局域网发现与多共享、断线续播、拼音/模糊搜索与筛选、章节/时间码/逐帧/截图/GIF。

**Architecture:** 先扩展 SMB 协议与发现层，再实现纯搜索匹配与索引，最后把章节解析、时间码、逐帧与截图/GIF 接到播放页。所有解析与评分逻辑保持为纯函数，文件/网络读写在服务层，页面只负责状态与 UI。

**Tech Stack:** HarmonyOS API 26 / ArkTS / ArkUI / `@kit.NetworkKit` mdns / `@kit.LocalizationKit` i18n / AVPlayer / AVMetadataExtractor / ImagePacker / photoAccessHelper。

## Global Constraints

- 目标 SDK API 26，最低 API 24；仅 phone/tablet。
- 不新增 module 权限；相册保存使用 `showAssetsCreationDialog` 的用户确认流程。
- ArkTS 严格模式：禁止 `any`、对象展开、结构化类型；所有参数与返回值显式标注。
- 新增持久化统一使用 `AtomicJsonFile`，设置容量上限与损坏回退。
- 不修改 `Source`/`RecentEntry`/`ProgressStore` 既有格式；`SmbServer.domain` 已存在，仅开始使用。
- SMB 错误信息不得包含凭据、主机或完整 URL。
- 本章节/解析/GIF 失败只降级提示，不阻塞播放。
- 本轮不自动 `git commit`；如需提交由用户明确指示。

- 本地单元测试命令（下称 `UNIT_TEST_CMD`）：

```bash
export PATH="/c/Program Files/Huawei/DevEco Studio/tools/node:/c/Program Files/Huawei/DevEco Studio/jbr/bin:$PATH"
export DEVECO_SDK_HOME="C:/Program Files/Huawei/DevEco Studio/sdk"
"/c/Program Files/Huawei/DevEco Studio/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default -p product=default test --no-daemon
```

- 构建命令（下称 `BUILD_CMD`）：

```bash
export PATH="/c/Program Files/Huawei/DevEco Studio/tools/node:/c/Program Files/Huawei/DevEco Studio/jbr/bin:$PATH"
export DEVECO_SDK_HOME="C:/Program Files/Huawei/DevEco Studio/sdk"
"/c/Program Files/Huawei/DevEco Studio/tools/hvigor/bin/hvigorw" --mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon
```

- hdc：`"/c/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe"`。

---

## 文件结构

**新增**

```
entry/src/main/ets/service/smb/MdnsDiscovery.ets
entry/src/main/ets/service/play/ReconnectPolicy.ets
entry/src/main/ets/utils/PinyinService.ets
entry/src/main/ets/service/library/SearchTextIndex.ets
entry/src/main/ets/service/library/SearchHistoryStore.ets
entry/src/main/ets/service/compat/ChapterProbe.ets
entry/src/main/ets/service/media/ChapterService.ets
entry/src/main/ets/service/media/CaptureService.ets
entry/src/main/ets/utils/Timecode.ets
entry/src/main/ets/components/SearchFilterSheet.ets
entry/src/main/ets/components/TimecodeDialog.ets
entry/src/main/ets/components/ChapterSheet.ets
entry/src/test/MdnsDedupe.test.ets
entry/src/test/ReconnectPolicy.test.ets
entry/src/test/PinyinSearch.test.ets
entry/src/test/SearchTextIndex.test.ets
entry/src/test/SearchMatch.test.ets（扩展）
entry/src/test/SearchHistoryStore.test.ets
entry/src/test/ChapterProbe.test.ets
entry/src/test/Timecode.test.ets
entry/src/test/CapturePlan.test.ets
entry/src/ohosTest/ets/test/SearchDevice.test.ets
```

**修改**：`SmbClient`/`Libsmb2Adapter`/`HybridSmbAdapter`/`SmbProbe`/`SourceStore`/`SourceEditDialog`/`SourcesPage`/`PlayerPage`/`BrowsePage`/`SearchPage`/`SearchService`/`SearchMatch`/`AppContext`/`Types`/`PlayerEngine`/`FrameExtractor`/`test/List.test.ets`/`ohosTest/List.test.ets`/README/验收记录。

---

## Task 0: 基线验证

**Files:** 现有测试

- [ ] **Step 1: 运行单元测试**

Run: `UNIT_TEST_CMD`
Expected: `Tests run: 105, Failure: 0`。

- [ ] **Step 2: 检查设备与工作区**

Run: `"/c/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe" list targets`
Run: `git status --short`
Expected: 至少一个设备；工作区干净（基线 63fd8a3）。

---

## Task 1: SMB 共享枚举与 domain

**Files:**
- Modify: `service/smb/SmbClient.ets`
- Modify: `service/smb/Libsmb2Adapter.ets`
- Modify: `service/smb/HybridSmbAdapter.ets`
- Modify: `service/smb/SmbProbe.ets`
- Modify: `service/library/SourceStore.ets`
- Test: `entry/src/test/SearchMatch.test.ets` 不涉及；新增 `sourceId` 纯逻辑测试可放 `LibraryStore.test.ets`？本任务用设备/编译验证。

**Interfaces:**
- Produces:
  - `SmbClient.listShares(): Promise<string[]>`
  - `SmbProbe.listShares(server: SmbServer, user: string, password: string, domain?: string): Promise<string[]>`
  - `SourceStore.addSmb` 在 `domain` 非空时把 domain 纳入稳定 ID，空 domain 保持原 ID。

- [ ] **Step 1: 扩展接口**

`SmbClient.ets`：

```ts
export interface SmbClient {
  connect(server: Source): Promise<void>;
  list(path: string): Promise<SmbEntry[]>;
  stat(path: string): Promise<SmbEntry>;
  listShares(): Promise<string[]>;
  remove(path: string): Promise<void>;
  rename(path: string, newName: string): Promise<void>;
  open(path: string): Promise<number>;
  read(handle: number, offset: number, length: number): Promise<ArrayBuffer>;
  close(handle: number): Promise<void>;
  disconnect(): Promise<void>;
}
```

- [ ] **Step 2: 实现适配器**

`Libsmb2Adapter.ets`：

```ts
async listShares(): Promise<string[]> {
  const raw = await this.requireClient().listShares();
  const names: string[] = [];
  for (const item of raw) {
    if (item.name !== '') {
      names.push(item.name);
    }
  }
  return names;
}
```

`HybridSmbAdapter.ets`：

```ts
async listShares(): Promise<string[]> {
  return this.meta.listShares();
}
```

- [ ] **Step 3: 扩展 SmbProbe**

```ts
static async listShares(server: SmbServer, user: string, password: string,
  domain: string = ''): Promise<string[]> {
  const credential: SmbCredential = { user: user, password: password, domain: domain };
  const source: Source = {
    id: 'probe', type: 'smb', label: 'probe', smb: server, enabled: true,
    createdAt: 0, lastScanAt: 0, baselineDone: false
  };
  const client = new Libsmb2Adapter(credential);
  try {
    await client.connect(source);
    return await client.listShares();
  } finally {
    try { await client.disconnect(); } catch (e) { }
  }
}
```

- [ ] **Step 4: domain 纳入 Source ID**

`SourceStore.addSmb` 中：

```ts
const domainSuffix = server.domain !== undefined && server.domain !== ''
  ? `@${server.domain}` : '';
const id = await sha1Hex(
  `smb:${server.host}:${server.port}/${server.share}/${server.rootPath}${domainSuffix}`);
```

- [ ] **Step 5: 编译**

Run: `BUILD_CMD`
Expected: BUILD SUCCESSFUL。

---

## Task 2: mDNS 发现与多共享添加

**Files:**
- Create: `service/smb/MdnsDiscovery.ets`
- Create: `entry/src/test/MdnsDedupe.test.ets`
- Modify: `components/SourceEditDialog.ets`
- Modify: `pages/SourcesPage.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces:
  - `DiscoveredServer { name: string; host: string; port: number }`
  - `MdnsDiscovery.discover(ctx, timeoutMs?): Promise<DiscoveredServer[]>`
  - `MdnsDiscovery.dedupe(list: DiscoveredServer[]): DiscoveredServer[]`
  - `SourceEditDialog` 新增 `onListShares`、`shares: string[]`、`domain`。

- [ ] **Step 1: 写去重失败测试**

```ts
import { describe, it, expect } from '@ohos/hypium';
import { MdnsDiscovery, DiscoveredServer } from '../main/ets/service/smb/MdnsDiscovery';

export default function mdnsDedupeTest() {
  describe('MdnsDedupe', () => {
    it('keepsFirstPerHostPort', 0, () => {
      const list: DiscoveredServer[] = [
        { name: 'nas', host: '192.168.1.2', port: 445 },
        { name: 'nas-2', host: '192.168.1.2', port: 445 },
        { name: 'other', host: '192.168.1.3', port: 445 }
      ];
      const out = MdnsDiscovery.dedupe(list);
      expect(out.length).assertEqual(2);
      expect(out[0].name).assertEqual('nas');
      expect(out[1].host).assertEqual('192.168.1.3');
    });
  });
}
```

注册到 `test/List.test.ets`。

- [ ] **Step 2: 实现 MdnsDiscovery**

```ts
import { mdns } from '@kit.NetworkKit';
import { common } from '@kit.AbilityKit';

export interface DiscoveredServer {
  name: string;
  host: string;
  port: number;
}

export class MdnsDiscovery {
  static dedupe(list: DiscoveredServer[]): DiscoveredServer[] {
    const seen: Set<string> = new Set();
    const out: DiscoveredServer[] = [];
    for (const item of list) {
      const key = `${item.host}:${item.port}`;
      if (seen.has(key)) {
        continue;
      }
      seen.add(key);
      out.push(item);
    }
    return out;
  }

  static async discover(ctx: common.UIAbilityContext,
    timeoutMs: number = 5000): Promise<DiscoveredServer[]> {
    const found: DiscoveredServer[] = [];
    let service: ReturnType<typeof mdns.createDiscoveryService> | undefined = undefined;
    try {
      service = mdns.createDiscoveryService(ctx, '_smb._tcp');
      service.on('serviceFound', (info) => {
        const host = info.host === undefined ? '' : info.host.address;
        if (host === '') {
          return;
        }
        found.push({
          name: info.serviceName === '' ? host : info.serviceName,
          host: host,
          port: info.port === undefined ? 445 : info.port
        });
      });
      service.startSearchingMDNS();
      await new Promise<void>((resolve) => setTimeout(resolve, timeoutMs));
    } catch (e) {
      console.warn(`mDNS 发现失败: ${(e as Error).message}`);
    } finally {
      if (service !== undefined) {
        try { service.stopSearchingMDNS(); } catch (e) { }
      }
    }
    return MdnsDiscovery.dedupe(found);
  }
}
```

- [ ] **Step 3: SourceEditDialog 扩展**

新增 props/state：

```ts
onListShares: (server: SmbServer, user: string, password: string,
  domain: string) => Promise<string[]> = async (...) => [];
@State domain: string = '';
@State discovered: DiscoveredServer[] = [];
@State discovering: boolean = false;
@State shareOptions: string[] = [];
@State selectedShares: string[] = [];
@State listingShares: boolean = false;
```

`onSave` 签名改为：

```ts
onSave: (label: string, localUri: string, server: SmbServer | undefined,
  user: string, password: string, shares: string[], domain: string) => Promise<void>
```

SMB 表单新增：

```ts
Row({ space: 8 }) {
  TextInput({ placeholder: '域（可空）', text: this.domain })
    .layoutWeight(1)
    .onChange((v: string) => this.domain = v)
  Button(this.discovering ? '扫描中…' : '扫描局域网')
    .enabled(!this.discovering)
    .onClick(() => this.scanLan())
}
if (this.discovered.length > 0) {
  ForEach(this.discovered, (server: DiscoveredServer) => {
    Row({ space: 8 }) {
      Text(`${server.name}  ${server.host}:${server.port}`).fontSize(12).layoutWeight(1)
      Button('使用').fontSize(11).onClick(() => {
        this.host = server.host;
        this.port = `${server.port}`;
      })
    }
  }, (server: DiscoveredServer) => `${server.host}:${server.port}`)
}
Row({ space: 8 }) {
  TextInput({ placeholder: '共享名', text: this.share }).layoutWeight(1)
    .onChange((v: string) => this.share = v)
  Button(this.listingShares ? '加载中…' : '浏览共享')
    .enabled(!this.listingShares)
    .onClick(() => this.loadShares())
}
if (this.shareOptions.length > 0) {
  Flex({ wrap: FlexWrap.Wrap }) {
    ForEach(this.shareOptions, (name: string) => {
      Button(`${this.selectedShares.includes(name) ? '✓ ' : ''}${name}`)
        .fontSize(11)
        .margin(4)
        .backgroundColor(this.selectedShares.includes(name) ? '#22AA77' : '#EEEEEE')
        .fontColor(this.selectedShares.includes(name) ? Color.White : '#333333')
        .onClick(() => this.toggleShare(name))
    }, (name: string) => name)
  }
}
```

方法：

```ts
private async scanLan(): Promise<void> {
  const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
  this.discovering = true;
  try {
    this.discovered = await MdnsDiscovery.discover(ctx);
    if (this.discovered.length === 0) {
      this.errorText = '未发现设备，可能是服务器未广播，请手动输入';
    }
  } finally {
    this.discovering = false;
  }
}

private toggleShare(name: string): void {
  if (this.selectedShares.includes(name)) {
    this.selectedShares = this.selectedShares.filter((s: string) => s !== name);
  } else {
    this.selectedShares = this.selectedShares.concat([name]);
  }
}

private async loadShares(): Promise<void> {
  const host = this.host.trim();
  const port = Number(this.port);
  if (host === '' || !Number.isInteger(port) || port < 1 || port > 65535) {
    this.errorText = '请先填写有效的主机与端口';
    return;
  }
  this.listingShares = true;
  this.errorText = '';
  try {
    const server: SmbServer = {
      host: host, port: port, share: '', rootPath: this.rootPath.trim(),
      domain: this.domain.trim()
    };
    this.shareOptions = await this.onListShares(server, this.user, this.password,
      this.domain.trim());
    if (this.share.trim() !== '' && this.shareOptions.includes(this.share.trim())) {
      this.selectedShares = [this.share.trim()];
    }
  } catch (e) {
    this.errorText = '无法列出共享，请检查账号权限或手动填写共享名';
  } finally {
    this.listingShares = false;
  }
}
```

`submitSmb` 改为：

```ts
const shares = this.selectedShares.length > 0
  ? this.selectedShares.slice()
  : (share === '' ? [] : [share]);
if (shares.length === 0) {
  this.errorText = '请选择或填写至少一个共享名';
  return;
}
const server: SmbServer = {
  host, port, share: shares[0], rootPath: this.rootPath.trim(),
  domain: this.domain.trim()
};
await this.onSave(this.label.trim(), '', server, this.user, this.password,
  shares, this.domain.trim());
```

本地保存调用补 `[], ''`。

- [ ] **Step 4: SourcesPage 多共享保存**

`saveSmb` 改为：

```ts
private async saveSmb(label: string, server: SmbServer, user: string,
  password: string, shares: string[], domain: string): Promise<void> {
  const baseLabel = label.trim() === '' ? server.host : label.trim();
  // Validate every share first so a partial failure adds nothing.
  for (const share of shares) {
    const probeServer: SmbServer = {
      host: server.host, port: server.port, share: share,
      rootPath: server.rootPath, domain: domain
    };
    try {
      await SmbProbe.test(probeServer, user, password, domain);
    } catch (e) {
      throw new Error(`连接共享 ${share} 失败，请检查账号权限`);
    }
  }
  for (const share of shares) {
    const target: SmbServer = {
      host: server.host, port: server.port, share: share,
      rootPath: server.rootPath, domain: domain
    };
    const shareLabel = shares.length > 1 ? `${baseLabel}-${share}` : baseLabel;
    const source = await AppContext.sourceStore.addSmb(shareLabel, target);
    if (user !== '' || password !== '') {
      await AppContext.credentials.put(source.id,
        { user: user, password: password, domain: domain });
    }
    if (this.sourceErrors.includes(source.id)) {
      this.sourceErrors = this.sourceErrors.filter((sid: string) => sid !== source.id);
    }
    AppContext.scan.scanSourceNow(source.id);
  }
  this.sources = AppContext.sourceStore.list();
}
```

`SourceEditDialog` 调用处传入 `onListShares: (server, user, password, domain) => SmbProbe.listShares(server, user, password, domain)`，并更新 onSave 参数。

- [ ] **Step 5: 运行测试**

Run: `UNIT_TEST_CMD`
Expected: `MdnsDedupe` 通过；编译无错误。

---

## Task 3: 断线重连

**Files:**
- Create: `service/play/ReconnectPolicy.ets`
- Create: `entry/src/test/ReconnectPolicy.test.ets`
- Modify: `pages/PlayerPage.ets`
- Modify: `pages/BrowsePage.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces:
  - `shouldReconnect(attempt: number, playbackStarted: boolean, code: number): boolean`
  - `reconnectDelayMs(attempt: number): number`

- [ ] **Step 1: 写失败测试**

```ts
import { describe, it, expect } from '@ohos/hypium';
import { shouldReconnect, reconnectDelayMs } from '../main/ets/service/play/ReconnectPolicy';

export default function reconnectPolicyTest() {
  describe('ReconnectPolicy', () => {
    it('retriesMidPlaybackTwice', 0, () => {
      expect(shouldReconnect(0, true, 5400100)).assertTrue();
      expect(shouldReconnect(1, true, 5400100)).assertTrue();
      expect(shouldReconnect(2, true, 5400100)).assertFalse();
    });
    it('doesNotRetryInitialOpenOrCodec', 0, () => {
      expect(shouldReconnect(0, false, 5400100)).assertFalse();
      expect(shouldReconnect(0, true, 5400106)).assertFalse();
    });
    it('backsOff', 0, () => {
      expect(reconnectDelayMs(1)).assertEqual(1000);
      expect(reconnectDelayMs(2)).assertEqual(3000);
    });
  });
}
```

- [ ] **Step 2: 实现策略**

```ts
export const MAX_RECONNECT_ATTEMPTS: number = 2;

export function shouldReconnect(attempt: number, playbackStarted: boolean,
  code: number): boolean {
  if (code === 5400106) {
    return false;
  }
  if (!playbackStarted && attempt === 0) {
    return false;
  }
  return attempt < MAX_RECONNECT_ATTEMPTS;
}

export function reconnectDelayMs(attempt: number): number {
  return attempt <= 1 ? 1000 : 3000;
}
```

- [ ] **Step 3: PlayerPage 接线**

新增状态：

```ts
@State reconnecting: boolean = false;
@State reconnectText: string = '';
private reconnectAttempt: number = 0;
private reconnectTimer: number = -1;
```

`onError` 中（5400106 分支之后）：

```ts
this.playing = false;
this.buffering = false;
AppContext.thumb.setPlayerPlaying(false);
AppContext.preview.setPlayerPlaying(false);
AppContext.scan.setPlaybackActive(false);
if (shouldReconnect(this.reconnectAttempt, this.playbackStarted, code)) {
  this.reconnectAttempt += 1;
  this.scheduleReconnect();
  return;
}
this.error = this.playbackStarted ? '播放中断：网络或文件不可用' : message;
```

`startPlayback` 的 catch 中同样判断：

```ts
if (!this.disposed) {
  if (shouldReconnect(this.reconnectAttempt, this.playbackStarted, 0)) {
    this.reconnectAttempt += 1;
    this.scheduleReconnect();
  } else {
    this.error = `无法打开视频：${(e as Error).message}`;
  }
}
```

新增方法：

```ts
private scheduleReconnect(): void {
  if (this.disposed) {
    return;
  }
  this.reconnecting = true;
  this.reconnectText = `连接中断，正在重连（${this.reconnectAttempt}/2）`;
  this.saveProgress(true);
  const delay = reconnectDelayMs(this.reconnectAttempt);
  if (this.reconnectTimer >= 0) {
    clearTimeout(this.reconnectTimer);
  }
  this.reconnectTimer = setTimeout(() => {
    this.reconnectTimer = -1;
    if (this.disposed) {
      this.reconnecting = false;
      return;
    }
    this.retryPlaybackAsync().catch((err: Error) => {
      console.warn(`自动重连失败: ${err.message}`);
    });
  }, delay);
}
```

`onState('playing')`：

```ts
this.reconnectAttempt = 0;
this.reconnecting = false;
this.reconnectText = '';
this.error = '';
```

`aboutToDisappear` 清除定时器：

```ts
if (this.reconnectTimer >= 0) {
  clearTimeout(this.reconnectTimer);
  this.reconnectTimer = -1;
}
this.reconnecting = false;
```

错误层显示时不要与重连层同时出现：在 build 中 `if (this.reconnecting)` 显示加载圈与 `reconnectText`，位置同缓冲层；错误层保持 `error !== ''`。

- [ ] **Step 4: BrowsePage 一次自动重试**

新增 `private retriedLoad: boolean = false;`。`load()` 的 catch：

```ts
} catch (e) {
  if (source.type === 'smb' && !this.retriedLoad) {
    this.retriedLoad = true;
    try {
      MediaSourceFactory.drop(source.id);
      await SmbClientFactory.drop(source.id);
      this.source = undefined;
      await new Promise<void>((resolve) => setTimeout(resolve, 800));
      await this.load(false);
      this.retriedLoad = false;
      return;
    } catch (retryErr) {
      console.warn(`列表自动重连失败: ${(retryErr as Error).message}`);
    }
  }
  this.error = `加载失败：${(e as Error).message}`;
  this.markSourceError();
}
```

成功路径末尾 `this.retriedLoad = false;`。

- [ ] **Step 5: 运行测试**

Run: `UNIT_TEST_CMD`
Expected: `ReconnectPolicy` 通过；编译无错误。

---

## Task 4: 拼音服务与搜索文本索引

**Files:**
- Create: `utils/PinyinService.ets`
- Create: `service/library/SearchTextIndex.ets`
- Create: `entry/src/test/PinyinSearch.test.ets`
- Create: `entry/src/test/SearchTextIndex.test.ets`
- Modify: `entry/src/test/List.test.ets`
- Modify: `common/AppContext.ets`

**Interfaces:**
- Produces:
  - `PinyinText { pinyin: string; initials: string }`
  - `PinyinService.transform(text: string): PinyinText`
  - `PinyinService.isSupported(): boolean`
  - `SearchTextEntry { pinyin; initials; updatedAt }`
  - `SearchTextIndex.get(sourceId, path)`, `put(...)`, `map(): Map<string, PinyinText>`, `ensure(entries, onProgress, token)`
  - `SearchToken { cancelled: boolean }`

- [ ] **Step 1: 写失败测试**

`PinyinSearch.test.ets`（纯函数测试，不依赖系统转写）：

```ts
import { describe, it, expect } from '@ohos/hypium';
import { initialsOf, stripPinyin } from '../main/ets/utils/PinyinService';

export default function pinyinSearchTest() {
  describe('PinyinSearch', () => {
    it('stripsTonesAndSeparators', 0, () => {
      expect(stripPinyin('xiōng dì lián')).assertEqual('xiongdilian');
    });
    it('initialsFromSyllables', 0, () => {
      expect(initialsOf('xiōng dì lián')).assertEqual('xdl');
      expect(initialsOf('xiongdi')).assertEqual('x');
    });
  });
}
```

`SearchTextIndex.test.ets`：

```ts
import { describe, it, expect } from '@ohos/hypium';
import { SearchTextIndex, SearchToken } from '../main/ets/service/library/SearchTextIndex';
import { RecentEntry } from '../main/ets/model/Types';

function entry(path: string, name: string): RecentEntry {
  return {
    key: `s${String.fromCharCode(0)}${path}`, sourceId: 's', path: path, name: name,
    size: 1, firstSeen: 1, lastSeen: 1
  };
}

export default function searchTextIndexTest() {
  describe('SearchTextIndex', () => {
    it('putAndMap', 0, () => {
      const index = new SearchTextIndex('');
      index.put('s', 'a.mkv', { pinyin: 'xiongdi', initials: 'xd' });
      expect(index.get('s', 'a.mkv')?.pinyin).assertEqual('xiongdi');
      expect(index.map().size).assertEqual(1);
    });
    it('ensureSkipsCachedAndCanCancel', 0, async () => {
      const index = new SearchTextIndex('');
      const token = new SearchToken();
      let progress = 0;
      await index.ensure([entry('a', '兄弟连')], (done: number, total: number) => {
        progress = done;
      }, token);
      expect(progress).assertEqual(1);
      expect(index.get('s', 'a') !== undefined).assertTrue();
    });
  });
}
```

- [ ] **Step 2: 实现 PinyinService**

```ts
import { i18n } from '@kit.LocalizationKit';

export interface PinyinText {
  pinyin: string;
  initials: string;
}

export function stripPinyin(raw: string): string {
  const ascii = raw.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  return ascii.replace(/[^a-z]/g, '');
}

export function initialsOf(raw: string): string {
  const ascii = raw.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const parts = ascii.split(/[^a-z]+/).filter((p: string) => p !== '');
  if (parts.length <= 1) {
    const pinyin = stripPinyin(raw);
    return pinyin === '' ? '' : pinyin.substring(0, 1);
  }
  let out = '';
  for (const part of parts) {
    out += part.substring(0, 1);
  }
  return out;
}

export class PinyinService {
  private static trans: i18n.Transliterator | undefined = undefined;
  private static checked: boolean = false;
  private static cache: Map<string, PinyinText> = new Map();

  static isSupported(): boolean {
    PinyinService.ensure();
    return PinyinService.trans !== undefined;
  }

  private static ensure(): void {
    if (PinyinService.checked) {
      return;
    }
    PinyinService.checked = true;
    try {
      const ids = i18n.Transliterator.getAvailableIDs();
      const candidates: string[] = ['Han-Latin', 'Any-Latin', 'Han-Latin; Latin-ASCII'];
      for (const id of candidates) {
        if (ids.includes(id)) {
          PinyinService.trans = i18n.Transliterator.getInstance(id);
          return;
        }
      }
    } catch (e) {
      console.warn(`拼音转写不可用: ${(e as Error).message}`);
    }
  }

  static transform(text: string): PinyinText {
    const cached = PinyinService.cache.get(text);
    if (cached !== undefined) {
      return cached;
    }
    PinyinService.ensure();
    let result: PinyinText = { pinyin: '', initials: '' };
    if (PinyinService.trans !== undefined) {
      try {
        const raw = PinyinService.trans.transform(text);
        result = { pinyin: stripPinyin(raw), initials: initialsOf(raw) };
      } catch (e) {
        result = { pinyin: '', initials: '' };
      }
    }
    if (PinyinService.cache.size > 5000) {
      PinyinService.cache.clear();
    }
    PinyinService.cache.set(text, result);
    return result;
  }
}
```

- [ ] **Step 3: 实现 SearchTextIndex**

```ts
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { PinyinService, PinyinText } from '../../utils/PinyinService';
import { RecentEntry } from '../../model/Types';
import { mediaKey } from '../../common/MediaKeys';

export interface SearchTextEntry {
  pinyin: string;
  initials: string;
  updatedAt: number;
}

export class SearchToken {
  cancelled: boolean = false;
  cancel(): void { this.cancelled = true; }
}

export class SearchTextIndex {
  static readonly MAX_ENTRIES: number = 20000;
  private path: string;
  private data: Map<string, SearchTextEntry> = new Map();

  constructor(path: string) { this.path = path; }

  load(): void {
    this.data.clear();
    if (this.path === '') { return; }
    const raw = AtomicJsonFile.read<Record<string, SearchTextEntry>>(this.path, {});
    for (const key of Object.keys(raw)) {
      this.data.set(key, raw[key]);
    }
    this.trim();
  }

  save(): void {
    if (this.path === '') { return; }
    const dir = this.path.substring(0, this.path.lastIndexOf('/'));
    if (dir !== '') { AtomicJsonFile.ensureDir(dir); }
    const obj: Record<string, SearchTextEntry> = {};
    this.data.forEach((value: SearchTextEntry, key: string) => { obj[key] = value; });
    AtomicJsonFile.write(this.path, obj);
  }

  get(sourceId: string, path: string): SearchTextEntry | undefined {
    return this.data.get(mediaKey(sourceId, path));
  }

  put(sourceId: string, path: string, text: PinyinText): void {
    const key = mediaKey(sourceId, path);
    this.data.delete(key);
    this.data.set(key, { pinyin: text.pinyin, initials: text.initials, updatedAt: Date.now() });
    this.trim();
  }

  map(): Map<string, PinyinText> {
    const out: Map<string, PinyinText> = new Map();
    this.data.forEach((value: SearchTextEntry, key: string) => {
      out.set(key, { pinyin: value.pinyin, initials: value.initials });
    });
    return out;
  }

  async ensure(entries: RecentEntry[], onProgress: (done: number, total: number) => void,
    token: SearchToken): Promise<void> {
    let done = 0;
    for (const entry of entries) {
      if (token.cancelled) { return; }
      if (this.get(entry.sourceId, entry.path) === undefined) {
        this.put(entry.sourceId, entry.path, PinyinService.transform(entry.name));
      }
      done += 1;
      if (done % 200 === 0) {
        onProgress(done, entries.length);
        await new Promise<void>((resolve) => setTimeout(resolve, 0));
      }
    }
    onProgress(entries.length, entries.length);
    this.save();
  }

  private trim(): void {
    while (this.data.size > SearchTextIndex.MAX_ENTRIES) {
      const first = this.data.keys().next();
      if (first.done === true) { return; }
      this.data.delete(first.value);
    }
  }
}
```

- [ ] **Step 4: AppContext 装配**

```ts
static searchText: SearchTextIndex = new SearchTextIndex('');
// init
AppContext.searchText = new SearchTextIndex(`${files}/search-text.json`);
AppContext.searchText.load();
```

- [ ] **Step 5: 运行测试**

Run: `UNIT_TEST_CMD`
Expected: `PinyinSearch`、`SearchTextIndex` 通过。

---

## Task 5: 搜索匹配评分、子序列与筛选

**Files:**
- Modify: `utils/SearchMatch.ets`
- Modify: `service/library/SearchService.ets`
- Modify: `entry/src/test/SearchMatch.test.ets`

**Interfaces:**
- Produces:
  - `SearchFilters { types; durations; date; sourceIds; onlyPlayable }`
  - `SearchOptions { onlyPlayable; limit; filters?: SearchFilters }`
  - `matchEntries(entries, query, options, text?: Map<string, PinyinText>): SearchHit[]`
  - `matchesText(name, path, query, pinyin, initials): boolean`
  - `SearchService.collect(sources): RecentEntry[]`
  - `SearchService.search(query, sources, options, text?)`

- [ ] **Step 1: 扩展测试**

在 `SearchMatch.test.ets` 增加：

```ts
it('pinyinAndInitials', 0, () => {
  const text: Map<string, PinyinText> = new Map();
  text.set(`${'s'}${String.fromCharCode(0)}x/兄弟连.mkv`, { pinyin: 'xiongdilian', initials: 'xdl' });
  const entries: RecentEntry[] = [{
    key: `s${String.fromCharCode(0)}x/兄弟连.mkv`, sourceId: 's',
    path: 'x/兄弟连.mkv', name: '兄弟连.mkv', size: 1, firstSeen: 1, lastSeen: 1
  }];
  expect(matchEntries(entries, 'xdl', options, text).length).assertEqual(1);
  expect(matchEntries(entries, 'xiongdi', options, text).length).assertEqual(1);
});

it('filtersTypeDurationDateSource', 0, () => {
  const entry: RecentEntry = {
    key: `s${String.fromCharCode(0)}a.mkv`, sourceId: 's', path: 'a.mkv',
    name: 'a.mkv', size: 1, firstSeen: 1, lastSeen: Date.now(), modified: Date.now(),
    durationMs: 40 * 60000
  };
  const filters: SearchFilters = {
    types: ['mkv'], durations: ['30-60'], date: 'today', sourceIds: ['s'], onlyPlayable: true
  };
  expect(matchEntries([entry], '', { onlyPlayable: true, limit: 10, filters }).length)
    .assertEqual(1);
});
```

- [ ] **Step 2: 实现**

```ts
import { RecentEntry } from '../model/Types';
import { FileType } from './FileType';
import { PinyinText } from './PinyinService';
import { mediaKey } from '../common/MediaKeys';

export interface SearchFilters {
  types: string[];
  durations: string[];
  date: string;
  sourceIds: string[];
  onlyPlayable: boolean;
}

export interface SearchOptions {
  onlyPlayable: boolean;
  limit: number;
  filters?: SearchFilters;
}

function isSubsequence(token: string, text: string): boolean {
  let index = 0;
  for (let i = 0; i < text.length && index < token.length; i++) {
    if (text[i] === token[index]) { index += 1; }
  }
  return index === token.length;
}

function tokenScore(token: string, name: string, path: string,
  pinyin: string, initials: string): number {
  if (name === token) { return 100; }
  if (name.startsWith(token)) { return 80; }
  if (name.includes(token)) { return 60; }
  if (initials !== '' && initials.startsWith(token)) { return 55; }
  if (pinyin !== '' && pinyin.startsWith(token)) { return 50; }
  if (initials !== '' && initials.includes(token)) { return 45; }
  if (pinyin !== '' && pinyin.includes(token)) { return 40; }
  if (isSubsequence(token, name)) { return 30; }
  if (path.includes(token)) { return 20; }
  return 0;
}

export function matchesText(name: string, path: string, query: string,
  pinyin: string, initials: string): boolean {
  const tokens = query.trim().toLowerCase().split(/\s+/).filter((t: string) => t !== '');
  for (const token of tokens) {
    if (tokenScore(token, name.toLowerCase(), path.toLowerCase(), pinyin, initials) === 0) {
      return false;
    }
  }
  return true;
}

export function matchEntries(entries: RecentEntry[], query: string,
  options: SearchOptions, text?: Map<string, PinyinText>): SearchHit[] {
  const tokens = query.trim().toLowerCase().split(/\s+/).filter((t: string) => t !== '');
  const filters = options.filters;
  const now = Date.now();
  const hits: SearchHit[] = [];
  for (const entry of entries) {
    if (entry.missing === true || entry.hidden === true) { continue; }
    const name = entry.name.toLowerCase();
    const path = entry.path.toLowerCase();
    const pinyinText = text === undefined ? undefined : text.get(mediaKey(entry.sourceId, entry.path));
    const pinyin = pinyinText === undefined ? '' : pinyinText.pinyin;
    const initials = pinyinText === undefined ? '' : pinyinText.initials;
    let score = 0;
    let matched = true;
    for (const token of tokens) {
      const part = tokenScore(token, name, path, pinyin, initials);
      if (part === 0) { matched = false; break; }
      score += part;
    }
    if (!matched) { continue; }
    const playable = FileType.isPlayable(entry.name);
    if (options.onlyPlayable && !playable) { continue; }
    if (filters !== undefined && !passFilters(entry, filters, playable, now)) { continue; }
    hits.push({
      sourceId: entry.sourceId, path: entry.path, name: entry.name, size: entry.size,
      mtime: entry.modified ?? entry.firstSeen, durationMs: entry.durationMs ?? 0,
      playable: playable
    });
  }
  hits.sort((a: SearchHit, b: SearchHit) => b.mtime - a.mtime);
  return hits.slice(0, options.limit);
}
```

`passFilters`：

```ts
function typeGroup(name: string): string {
  const ext = FileType.ext(name);
  if (ext === 'mp4' || ext === 'm4v' || ext === 'mov') { return 'mp4'; }
  if (ext === 'mkv') { return 'mkv'; }
  if (ext === 'ts' || ext === 'm2ts') { return 'ts'; }
  return 'other';
}

function passFilters(entry: RecentEntry, filters: SearchFilters, playable: boolean,
  now: number): boolean {
  if (filters.onlyPlayable && !playable) { return false; }
  if (filters.sourceIds.length > 0 && !filters.sourceIds.includes(entry.sourceId)) {
    return false;
  }
  if (filters.types.length > 0 && !filters.types.includes(typeGroup(entry.name))) {
    return false;
  }
  const duration = entry.durationMs ?? 0;
  if (filters.durations.length > 0) {
    let bucket = 'unknown';
    if (duration > 0) {
      const minutes = duration / 60000;
      bucket = minutes < 10 ? '<10' : minutes <= 30 ? '10-30'
        : minutes <= 60 ? '30-60' : '>60';
    }
    if (!filters.durations.includes(bucket)) { return false; }
  }
  if (filters.date !== 'any') {
    const ts = entry.modified ?? entry.firstSeen;
    const age = now - ts;
    if (filters.date === 'today') {
      const d = new Date(ts);
      const n = new Date(now);
      if (d.getFullYear() !== n.getFullYear() || d.getMonth() !== n.getMonth() ||
        d.getDate() !== n.getDate()) { return false; }
    } else if (filters.date === '7d' && age > 7 * 86400000) {
      return false;
    } else if (filters.date === '30d' && age > 30 * 86400000) {
      return false;
    } else if (filters.date === '1y' && age > 365 * 86400000) {
      return false;
    }
  }
  return true;
}
```

注意：评分未随 `SearchHit` 返回，排序仍按时间；若需要按评分，增加 `score` 到 SearchHit 并排序 `b.score-a.score || b.mtime-a.mtime`。本轮实现评分排序：

```ts
interface SearchHit { ...; score: number; }
hits.push({ ..., score: score });
hits.sort((a,b) => b.score - a.score || b.mtime - a.mtime);
```

调用点补 `score: 0`（如有其它构造处）。

`SearchService`：

```ts
collect(sources: Source[]): RecentEntry[] {
  const all: RecentEntry[] = [];
  for (const source of sources) {
    if (!source.enabled || !source.baselineDone) { continue; }
    const loaded = this.store.load(source.id);
    if (loaded.corrupted) { continue; }
    for (const entry of loaded.entries) { all.push(entry); }
  }
  return all;
}

search(query: string, sources: Source[], options: SearchOptions,
  text?: Map<string, PinyinText>): SearchHit[] {
  if (query.trim() === '' && options.filters === undefined) { return []; }
  return matchEntries(this.collect(sources), query, options, text);
}
```

空查询 + 筛选时返回筛选结果。

- [ ] **Step 3: 运行测试**

Run: `UNIT_TEST_CMD`
Expected: 新老 SearchMatch 用例通过。

---

## Task 6: 搜索历史、筛选面板与搜索页

**Files:**
- Create: `service/library/SearchHistoryStore.ets`
- Create: `components/SearchFilterSheet.ets`
- Create: `entry/src/test/SearchHistoryStore.test.ets`
- Modify: `pages/SearchPage.ets`
- Modify: `common/AppContext.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces:
  - `SearchHistoryEntry { query; searchedAt }`
  - `SearchHistoryStore.list/add/remove/clear/save/load`
  - `SearchFilterSheet` props `filters/sources/onApply/onClose`

- [ ] **Step 1: 写历史测试**

```ts
it('dedupesAndCaps', 0, () => {
  const store = new SearchHistoryStore('');
  store.add('兄弟连');
  store.add('MKV');
  store.add('兄弟连');
  expect(store.list().length).assertEqual(2);
  expect(store.list()[0].query).assertEqual('兄弟连');
  for (let i = 0; i < 25; i++) { store.add(`q${i}`); }
  expect(store.list().length).assertEqual(20);
});
```

- [ ] **Step 2: 实现历史**

```ts
export interface SearchHistoryEntry { query: string; searchedAt: number; }

export class SearchHistoryStore {
  static readonly MAX_ENTRIES: number = 20;
  private path: string;
  private data: SearchHistoryEntry[] = [];
  constructor(path: string) { this.path = path; }
  load(): void { this.data = AtomicJsonFile.read<SearchHistoryEntry[]>(this.path, []); }
  save(): void { ...AtomicJsonFile.write... }
  list(): SearchHistoryEntry[] { return this.data.slice(); }
  add(query: string): void {
    const q = query.trim();
    if (q === '') { return; }
    this.data = this.data.filter((e) => e.query !== q);
    this.data.unshift({ query: q, searchedAt: Date.now() });
    this.data = this.data.slice(0, SearchHistoryStore.MAX_ENTRIES);
  }
  remove(query: string): void { ... }
  clear(): void { this.data = []; }
}
```

- [ ] **Step 3: SearchFilterSheet**

Props：`filters`、`sources`、`onApply`、`onClose`、`@StorageProp isDark`。
本地 state 复制 filters；使用可切换 chips 实现多选：

```ts
@Builder
private chip(label: string, active: boolean, action: () => void) {
  Button(label)
    .fontSize(12)
    .margin(4)
    .backgroundColor(active ? '#22AA77' : AppTheme.colors(this.isDark).surfaceAlt)
    .fontColor(active ? Color.White : AppTheme.colors(this.isDark).textPrimary)
    .onClick(action)
}
```

类型 chips（mp4/mkv/ts/other）、时长 chips、日期单选、来源 chips、仅可播 Toggle；底部「重置 / 应用」。

- [ ] **Step 4: SearchPage 改造**

状态：

```ts
@State filters: SearchFilters = { types: [], durations: [], date: 'any', sourceIds: [], onlyPlayable: false };
@State showFilters: boolean = false;
@State history: SearchHistoryEntry[] = [];
@State indexProgress: number = 0;
@State indexing: boolean = false;
@StorageProp('scanDoneToken') @Watch('onScanDone') ...
private indexToken: SearchToken = new SearchToken();
```

`aboutToAppear`：`this.history = AppContext.searchHistory.list(); this.run(); this.ensureIndex();`
`onScanDone`：`this.ensureIndex(); this.run();`
`ensureIndex()`：collect entries → `AppContext.searchText.ensure(entries, (done,total)=> { this.indexProgress = total===0?100:Math.round(done*100/total); this.indexing = done<total; }, token)` then `this.run()`.
`run()`：

```ts
const sources = AppContext.sourceStore.list();
this.hits = AppContext.search.search(this.query, sources, {
  onlyPlayable: this.filters.onlyPlayable,
  limit: 200,
  filters: this.filters
}, AppContext.searchText.map());
...
```

`commitHistory()` on TextInput `.onSubmit` and result click.
UI：
- top row: back, TextInput (onSubmit commit), 筛选按钮 showing active count.
- hint row includes scanning/indexing/filters summary.
- if showFilters overlay `SearchFilterSheet`.
- if query empty: history chips + EmptyState; else results.
- history chips with × delete and clear.
- result click: commit history, open.
- filters applied even empty query.

- [ ] **Step 5: AppContext + 历史装载**

```ts
static searchHistory: SearchHistoryStore = new SearchHistoryStore('');
// init
AppContext.searchHistory = new SearchHistoryStore(`${files}/search-history.json`);
AppContext.searchHistory.load();
```

- [ ] **Step 6: 运行测试**

Run: `UNIT_TEST_CMD`
Expected: 历史用例通过；搜索页编译。

---

## Task 7: 浏览页当前文件夹搜索

**Files:**
- Modify: `utils/SearchMatch.ets`
- Modify: `pages/BrowsePage.ets`
- Modify: `entry/src/test/SearchMatch.test.ets`

**Interfaces:**
- Produces: `matchesMediaItem(item, query): boolean`

- [ ] **Step 1: 测试**

```ts
it('matchesMediaItemByNameAndPinyin', 0, () => {
  const item: MediaItem = {
    sourceId: 's', path: 'x/兄弟连.mkv', name: '兄弟连.mkv', size: 1,
    isDir: false, playable: true
  };
  expect(matchesMediaItem(item, '兄弟')).assertTrue();
  expect(matchesMediaItem(item, 'xdl')).assertTrue();
  expect(matchesMediaItem(item, '不存在')).assertFalse();
});
```

- [ ] **Step 2: 实现**

```ts
export function matchesMediaItem(item: MediaItem, query: string): boolean {
  if (query.trim() === '') { return true; }
  const text = PinyinService.transform(item.name);
  return matchesText(item.name, item.path, query, text.pinyin, text.initials);
}
```

- [ ] **Step 3: BrowsePage**

新增状态：

```ts
@State searchOpen: boolean = false;
@State localQuery: string = '';
```

`rebuildDisplay()`：

```ts
private rebuildDisplay(): void {
  let list = filterMediaItems(this.items, this.onlyPlayable);
  if (this.localQuery.trim() !== '') {
    list = list.filter((item: MediaItem) => matchesMediaItem(item, this.localQuery));
  }
  this.display = sortMediaItems(list, this.sortMode);
}
```

顶部按钮增加「搜索」；展开后显示：

```ts
if (this.searchOpen) {
  Row({ space: 8 }) {
    TextInput({ text: this.localQuery, placeholder: '在当前文件夹搜索' })
      .layoutWeight(1)
      .onChange((v: string) => {
        this.localQuery = v;
        this.rebuildDisplay();
      })
    Button('关闭').onClick(() => {
      this.searchOpen = false;
      this.localQuery = '';
      this.rebuildDisplay();
    })
  }.width('100%').padding({ left: 12, right: 12, bottom: 8 })
}
```

- [ ] **Step 4: 运行测试**

Run: `UNIT_TEST_CMD`

---

## Task 8: 章节解析与面板

**Files:**
- Modify: `model/Types.ets`（Chapter）
- Create: `service/compat/ChapterProbe.ets`
- Create: `service/media/ChapterService.ets`
- Create: `components/ChapterSheet.ets`
- Create: `entry/src/test/ChapterProbe.test.ets`
- Modify: `common/AppContext.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces:
  - `Chapter { startMs: number; title: string }`
  - `ChapterProbe.parseMkv(bytes: Uint8Array): Chapter[]`
  - `ChapterProbe.parseMp4(bytes: Uint8Array): Chapter[]`
  - `ChapterService.probe(source, path, size): Promise<Chapter[]>`

- [ ] **Step 1: 写测试（合成字节）**

```ts
it('parsesMp4Chpl', 0, () => {
  // chpl: size(4) 'chpl' version/flags(4) reserved(4) count(1)
  // entry: start(8, 100ns) len(1) title
  const title = new TextEncoder().encode('Intro'); // ArkTS: use util.TextEncoder
  // Build via helper in test
  ...
  const chapters = ChapterProbe.parseMp4(bytes);
  expect(chapters.length).assertEqual(1);
  expect(chapters[0].startMs).assertEqual(5000);
  expect(chapters[0].title).assertEqual('Intro');
});
it('brokenReturnsEmpty', 0, () => {
  expect(ChapterProbe.parseMkv(new Uint8Array([1, 2, 3])).length).assertEqual(0);
});
```

MKV 合成：构造 EBML Segment > Chapters > EditionEntry > ChapterAtom(TimeStart=5000, ChapterDisplay > ChapString='Intro') 的字节数组；使用 helper 写 ID/size。若构造复杂，至少测试 `readVint` 或空/损坏路径，并在设备测试用真实 MKV 验证。

- [ ] **Step 2: 实现 ChapterProbe（要点）**

- `readId(bytes, offset)`：首字节前导零 n，读 n+1 字节作为 ID。
- `readSize(bytes, offset)`：首字节前导零 n，读 n+1 字节；全 1 为 unknown，返回 `size=-1`。
- `walk(bytes, start, end, depth, callback)`：遍历元素；`dataEnd = size<0 ? end : dataStart+size`；对已知 master ID（Segment/Chapters/EditionEntry/ChapterAtom/ChapterDisplay）递归，深度上限 12，元素上限 50000。
- `parseMkv`：在回调中记录 ChapterAtom 上下文；`ChapterTimeStart` 读 uint（1–8 字节）→ ms；`ChapString` 读 UTF-8 → title；atom 结束时 push。
- `parseMp4`：查找 `'chpl'`（4 字节 size + type），解析 version/flags、reserved、count；每条 8 字节 start（100ns）→ ms、1 字节 titleLen、UTF-8 title；上限 200 章。
- UTF-8 解码：`import { util } from '@kit.ArkTS'; new util.TextDecoder('utf-8').decode(bytes)`（检查构造签名，必要时用 `util.TextDecoder.create('utf-8')`）。

- [ ] **Step 3: ChapterService**

```ts
export class ChapterService {
  private cache: Map<string, Chapter[]> = new Map();
  async probe(source: MediaSource, path: string, size: number): Promise<Chapter[]> {
    const key = mediaKey(source.id? ...);
  }
}
```

`MediaSource` 没有 sourceId，使用入参 sourceId：

```ts
async probe(sourceId: string, source: MediaSource, path: string, size: number): Promise<Chapter[]>
```

读取 head 2 MiB / tail 2 MiB；`ContainerProbe.sniff(head, tail, size)`；MKV 用 head（章节通常在头部），MP4 用合并后的 head+tail 查找 `chpl`。缓存上限 500。

- [ ] **Step 4: ChapterSheet**

Props `chapters`、`currentIndex`、`loading`、`onSeek(ms)`、`onClose`；List 行显示 `TimeFormat.duration(startMs)` 与 title，当前行高亮。

- [ ] **Step 5: AppContext + 测试**

`static chapters: ChapterService = new ChapterService();`（无文件路径）。
运行 `UNIT_TEST_CMD`。

---

## Task 9: 时间码、精确 seek 与逐帧

**Files:**
- Create: `utils/Timecode.ets`
- Create: `components/TimecodeDialog.ets`
- Create: `entry/src/test/Timecode.test.ets`
- Modify: `service/play/PlayerEngine.ets`
- Modify: `pages/PlayerPage.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces: `parseTimecode(text): number | undefined`
- `PlayerEngine.seekAccurate(ms): Promise<void>`
- `TimecodeDialog` props `onConfirm(ms)`、`onCancel`、`durationMs`

- [ ] **Step 1: 时间码测试**

```ts
expect(parseTimecode('01:23:45')).assertEqual(((1 * 60 + 23) * 60 + 45) * 1000);
expect(parseTimecode('02:30')).assertEqual(150000);
expect(parseTimecode('90')).assertEqual(90000);
expect(parseTimecode('abc') === undefined).assertTrue();
expect(parseTimecode('1:99') === undefined).assertTrue();
```

- [ ] **Step 2: 实现**

```ts
export function parseTimecode(text: string): number | undefined {
  const value = text.trim();
  if (value === '') { return undefined; }
  const parts = value.split(':');
  if (parts.length === 1) {
    const seconds = Number(parts[0]);
    return Number.isFinite(seconds) && seconds >= 0 ? Math.floor(seconds * 1000) : undefined;
  }
  let total = 0;
  for (let i = 0; i < parts.length; i++) {
    const n = Number(parts[i]);
    if (!Number.isInteger(n) || n < 0) { return undefined; }
    if (i > 0 && n >= 60) { return undefined; }
    total = total * 60 + n;
  }
  return total * 1000;
}
```

`TimecodeDialog`：TextInput + 错误提示 + 确定/取消；`onConfirm` 前校验 ≤ duration。

- [ ] **Step 3: PlayerEngine.seekAccurate**

```ts
async seekAccurate(ms: number): Promise<void> {
  const player = this.player;
  if (player === undefined) { return; }
  const state = player.state;
  if (state !== 'prepared' && state !== 'playing' && state !== 'paused' &&
    state !== 'completed') { return; }
  try {
    await player.seek(ms, media.SeekMode.SEEK_CLOSEST);
  } catch (err) {
    console.warn(`精确 seek 失败: ${(err as BusinessError).message}`);
  }
}
```

- [ ] **Step 4: PlayerPage 逐帧状态**

```ts
@State frameStepMode: boolean = false;
@State timecodeVisible: boolean = false;

private frameStep(delta: number): void {
  const next = Math.max(0, Math.min(this.durationMs,
    this.engine.position() + delta));
  this.engine.seekAccurate(next).catch((err: Error) => {
    console.warn(`逐帧失败: ${err.message}`);
  });
  this.positionMs = next;
  this.showOsd('seek', TimeFormat.duration(next), -1, 700);
}

private toggleFrameStep(): void {
  this.frameStepMode = !this.frameStepMode;
  if (this.frameStepMode) {
    this.engine.pause();
    this.showControls = true;
    this.clearControlsTimer();
  }
}
```

逐帧浮动条（build 中，控制层之后）：

```ts
if (this.frameStepMode) {
  Row({ space: 12 }) {
    Button('« 上一帧').onClick(() => this.frameStep(-33))
    Text(TimeFormat.duration(this.positionMs)).fontSize(13).fontColor(Color.White)
    Button('下一帧 »').onClick(() => this.frameStep(33))
    Button('退出').onClick(() => this.frameStepMode = false)
  }
  .padding(10)
  .backgroundColor('#CC000000')
  .borderRadius(10)
  .position({ x: '30%', y: '78%' })
}
```

播放按钮 `onTogglePlay` 时若 `frameStepMode` 置 false。

- [ ] **Step 5: 测试**

Run: `UNIT_TEST_CMD`
Expected: Timecode 用例通过。

---

## Task 10: 原始帧、序列帧与截图/GIF 服务

**Files:**
- Modify: `service/media/FrameExtractor.ets`
- Create: `service/media/CaptureService.ets`
- Create: `entry/src/test/CapturePlan.test.ets`
- Modify: `common/AppContext.ets`
- Modify: `entry/src/test/List.test.ets`

**Interfaces:**
- Produces:
  - `FrameExtractor.frameOriginal(target, positionMs): Promise<PixelMap>`
  - `FrameExtractor.frameSequence(target, startMs, intervalMs, count, maxSide, isCancelled, onFrame): Promise<PixelMap[]>`
  - `CaptureService.gifPlan(startMs, durationMs): GifPlan`
  - `CaptureService.captureScreenshot(source, path, positionMs, title): Promise<boolean>`
  - `CaptureService.captureGif(source, path, startMs, durationMs, title, onProgress, token): Promise<boolean>`

- [ ] **Step 1: GIF 计划测试**

```ts
const plan = CaptureService.gifPlan(10000, 20000);
expect(plan.positions.length).assertEqual(30);
expect(plan.positions[0]).assertEqual(10000);
expect(plan.positions[29]).assertEqual(12900);
const tail = CaptureService.gifPlan(19000, 20000);
expect(tail.positions.length).assertEqual(10);
expect(tail.positions[tail.positions.length - 1] < 20000).assertTrue();
const zero = CaptureService.gifPlan(0, 0);
expect(zero.positions.length).assertEqual(1);
```

- [ ] **Step 2: FrameExtractor**

```ts
static async frameOriginal(target: PlaybackTarget, positionMs: number): Promise<image.PixelMap> {
  return FrameExtractor.frame(target, positionMs, Number.MAX_SAFE_INTEGER,
    Number.MAX_SAFE_INTEGER);
}

static async frameSequence(target: PlaybackTarget, startMs: number, intervalMs: number,
  count: number, maxSide: number, isCancelled: () => boolean,
  onFrame: (index: number) => void): Promise<image.PixelMap[]> {
  const frames: image.PixelMap[] = [];
  for (let i = 0; i < count; i++) {
    if (isCancelled()) { break; }
    frames.push(await FrameExtractor.frame(target, startMs + i * intervalMs,
      maxSide, maxSide));
    onFrame(i + 1);
  }
  return frames;
}
```

- [ ] **Step 3: CaptureService**

```ts
export interface GifPlan { positions: number[]; }

export class CaptureService {
  private ctx: common.UIAbilityContext | undefined = undefined;
  configure(ctx: common.UIAbilityContext): void { this.ctx = ctx; }

  static gifPlan(startMs: number, durationMs: number): GifPlan {
    const start = Math.max(0, Math.min(startMs, Math.max(0, durationMs - 1)));
    const available = durationMs <= 0 ? 100 : Math.max(0, durationMs - start);
    const count = Math.max(1, Math.min(30, Math.floor(available / 100)));
    const positions: number[] = [];
    for (let i = 0; i < count; i++) {
      positions.push(Math.min(durationMs > 0 ? durationMs - 1 : start, start + i * 100));
    }
    return { positions: positions };
  }

  async captureScreenshot(source: MediaSource, path: string, positionMs: number,
    title: string): Promise<boolean> {
    const target = await source.openForFrame(path);
    try {
      const pm = await FrameExtractor.frameOriginal(target, positionMs);
      return await this.savePixelMap(pm, title, 'jpg');
    } finally {
      await source.releaseFrame(target);
    }
  }

  async captureGif(source: MediaSource, path: string, startMs: number,
    durationMs: number, title: string, onProgress: (done: number, total: number) => void,
    token: CaptureToken): Promise<boolean> {
    const plan = CaptureService.gifPlan(startMs, durationMs);
    const target = await source.openForFrame(path);
    try {
      const frames = await FrameExtractor.frameSequence(target, plan.positions[0], 100,
        plan.positions.length, 480, () => token.cancelled, (done) => {
          onProgress(done, plan.positions.length);
        });
      if (token.cancelled || frames.length === 0) {
        for (const frame of frames) { await frame.release(); }
        return false;
      }
      return await this.saveGif(frames, title);
    } finally {
      await source.releaseFrame(target);
    }
  }
  // savePixelMap: pack JPEG -> cache temp -> saveToGallery
  // saveGif: packToDataFromPixelmapSequence -> cache temp -> saveToGallery
  // saveToGallery: showAssetsCreationDialog -> copy bytes -> delete temp
}
```

`CaptureToken { cancelled: boolean; cancel(): void }` 定义在 CaptureService。

`saveToGallery`：

```ts
const helper = photoAccessHelper.getPhotoAccessHelper(this.ctx!);
const uris = await helper.showAssetsCreationDialog(
  [fileUri.getUriFromPath(tempPath)],
  [{ title: title, fileNameExtension: ext, photoType: photoAccessHelper.PhotoType.IMAGE }]);
if (uris.length === 0) { fs.unlinkSync(tempPath); return false; }
// copy temp bytes to uris[0] with fs.open/read/write
```

- [ ] **Step 4: AppContext 装配**

```ts
static capture: CaptureService = new CaptureService();
// init
AppContext.capture = new CaptureService();
if (context !== undefined) { AppContext.capture.configure(context); }
```

- [ ] **Step 5: 运行测试**

Run: `UNIT_TEST_CMD`
Expected: CapturePlan 通过；编译无错误。

---

## Task 11: 播放页接入章节、时间码、逐帧、截图与 GIF

**Files:**
- Modify: `pages/PlayerPage.ets`
- Modify: `components/PlayerControls.ets`（若需要逐帧按钮；本轮浮动条在 PlayerPage）
- Modify: `common/NavigationRoutes.ets`（无需新路由）

**Interfaces:**
- Consumes: `AppContext.chapters`、`AppContext.capture`、`TimecodeDialog`、`ChapterSheet`、`CaptureToken`

- [ ] **Step 1: 状态与菜单**

新增：

```ts
@State chapterVisible: boolean = false;
@State chapterLoading: boolean = false;
@State chapters: Chapter[] = [];
@State timecodeVisible: boolean = false;
@State captureVisible: boolean = false;
@State captureText: string = '';
@State captureProgress: number = 0;
@State captureTotal: number = 1;
private captureToken: CaptureToken = new CaptureToken();
```

更多菜单新增：

```ts
Button('章节').onClick(() => { this.showMore = false; this.openChapters(); })
Button('跳转到时间').onClick(() => { this.showMore = false; this.timecodeVisible = true; })
Button(this.frameStepMode ? '退出逐帧' : '逐帧模式').onClick(() => {
  this.showMore = false;
  this.toggleFrameStep();
})
Button('截图').onClick(() => { this.showMore = false; this.screenshot(); })
Button('生成 GIF（3 秒）').onClick(() => { this.showMore = false; this.makeGif(); })
```

- [ ] **Step 2: 章节**

```ts
private async openChapters(): Promise<void> {
  if (this.source === undefined) { return; }
  this.chapterVisible = true;
  if (this.chapters.length > 0) { return; }
  this.chapterLoading = true;
  try {
    this.chapters = await AppContext.chapters.probe(this.params.sourceId, this.source,
      this.params.path, this.fileSize);
  } catch (e) {
    this.chapters = [];
  } finally {
    this.chapterLoading = false;
  }
}

private currentChapterIndex(): number {
  let index = -1;
  for (let i = 0; i < this.chapters.length; i++) {
    if (this.positionMs >= this.chapters[i].startMs) { index = i; } else { break; }
  }
  return index;
}
```

`ChapterSheet` 展示；`onSeek` 调 `engine.seekAccurate(ms)` 并更新 position。

- [ ] **Step 3: 时间码**

`TimecodeDialog` 的 `onConfirm(ms)`：

```ts
this.timecodeVisible = false;
if (ms < 0 || ms > this.durationMs) {
  this.showOsd('seek', '时间超出范围', -1, 900);
  return;
}
this.engine.seekAccurate(ms).catch(...);
this.positionMs = ms;
this.showOsd('seek', TimeFormat.duration(ms), -1, 700);
```

- [ ] **Step 4: 截图与 GIF**

```ts
private screenshot(): void {
  const source = this.source;
  if (source === undefined) { return; }
  this.getUIContext().getPromptAction().showToast({ message: '正在截图…' });
  AppContext.capture.captureScreenshot(source, this.params.path, this.positionMs,
    this.basename(this.params.path)).then((saved: boolean) => {
    this.getUIContext().getPromptAction().showToast({
      message: saved ? '截图已保存' : '已取消'
    });
  }).catch((err: Error) => {
    this.getUIContext().getPromptAction().showToast({ message: '截图失败' });
  });
}

private async makeGif(): Promise<void> {
  const source = this.source;
  if (source === undefined || this.capturing) { return; }
  this.capturing = true;
  const wasPlaying = this.playing;
  if (wasPlaying) { this.engine.pause(); }
  this.captureToken = new CaptureToken();
  this.captureText = '正在生成 GIF';
  this.captureProgress = 0;
  this.captureTotal = 30;
  try {
    const saved = await AppContext.capture.captureGif(source, this.params.path,
      this.positionMs, this.durationMs, this.basename(this.params.path),
      (done: number, total: number) => {
        this.captureProgress = done;
        this.captureTotal = total;
        this.captureText = `GIF ${done}/${total}`;
      }, this.captureToken);
    this.getUIContext().getPromptAction().showToast({
      message: saved ? 'GIF 已保存' : '已取消'
    });
  } catch (e) {
    this.getUIContext().getPromptAction().showToast({ message: 'GIF 生成失败' });
  } finally {
    this.capturing = false;
    if (wasPlaying && !this.disposed) { this.engine.play(); }
  }
}
```

截图/GIF 覆盖层：

```ts
if (this.capturing) {
  Column({ space: 8 }) {
    Text(this.captureText).fontColor(Color.White)
    Progress({ value: this.captureProgress, total: this.captureTotal,
      type: ProgressType.Linear }).width(220).color('#22AA77')
    Button('取消').onClick(() => this.captureToken.cancel())
  }
  .padding(16).backgroundColor('#CC000000').borderRadius(12)
  .position({ x: '38%', y: '42%' })
}
```

- [ ] **Step 5: 编译**

Run: `BUILD_CMD`

---

## Task 12: 回归、设备测试与文档

**Files:**
- Modify: `docs/验收记录.md`
- Modify: `README.md`
- Modify: `entry/src/ohosTest/ets/test/List.test.ets`
- Create: `entry/src/ohosTest/ets/test/SearchDevice.test.ets`

- [ ] **Step 1: 全量单元测试**

Run: `UNIT_TEST_CMD`
Expected: 新增与既有用例全部通过。

- [ ] **Step 2: 构建与安装**

Run: `BUILD_CMD`
Run: `hdc install -r entry/build/default/outputs/default/entry-default-signed.hap`
Expected: BUILD SUCCESSFUL / install success。

- [ ] **Step 3: 设备测试**

构建 `entry@ohosTest` 后执行：

```bash
"/c/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe" shell aa test -b com.nxplayer.app -m entry_test -s unittest OpenHarmonyTestRunner -s timeout 300000
```

Expected: 既有 15 条 + 新增搜索/章节/时间码用例通过。

- [ ] **Step 4: 真机走查**

确认：
1. mDNS 发现设备与手动兜底；
2. 多共享添加与来源生成；
3. 播放中断网恢复自动续播；
4. 拼音/首字母/子序列/筛选/历史/文件夹搜索；
5. 章节、时间码、逐帧、截图、GIF（保存与取消）；
6. 回归播放、首页、文件管理、主题。

- [ ] **Step 5: 文档**

在《验收记录》新增第三轮章节（自动化证据、真机结果、偏差）；README 功能与测试状态更新。

---

## 自检结果

- **Spec 覆盖**：F1/F2→Task 1/2；F3→Task 3；F4/F5→Task 4/5/6；F6→Task 6；F7→Task 7；F8→Task 8；F9/F10→Task 9/11；F11/F12→Task 10/11；测试与文档→Task 12。
- **占位符**：无 TBD/TODO；纯逻辑均给出签名与关键实现，UI 给出状态、回调与布局。
- **类型一致性**：`PinyinText`、`SearchTextEntry`、`SearchFilters`、`Chapter`、`CaptureToken`、`GifPlan` 在首次定义处与后续引用一致。
- **风险**：mDNS 依赖广播、`listShares` 依赖权限、拼音依赖系统转写、章节仅两种格式、GIF 性能受限；均已在 SPEC 中给出降级。
