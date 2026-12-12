# SMB 选型验证记录（M0）

> 状态：**设计已定为混合方案（HybridSmbAdapter），真机吞吐实测待执行**。
> 本仓库未配置签名，无法安装到真机，Task 4 Step 5 的 NAS 实测推迟到 controller
> 在真机上执行。`SmbClientFactory.create()` 返回 `HybridSmbAdapter`（libsmb2 取
> 元数据 + libsmbclient 随机读），这是设计结论；吞吐/稳定性门槛需真机实测后填表。

日期：2026-12-12
基线提交：6631902
修复提交：fix: use hybrid SMB metadata and off-thread random reads

## 1. 候选与版本

| 候选 | 版本 | 来源 | 集成方式 | 许可 |
|---|---|---|---|---|
| `@isaced/libsmb2-ohos` | 0.2.0 | GitHub Release v0.2.0（`libsmb2-ohos.har`，bytecode HAR，compatibleSdkVersion 20） | 本地 HAR：`entry/libs/libsmb2-ohos.har` | LGPL-2.1-or-later |
| `@ohos/libsmbclient` | ^1.0.0（实际解析 1.0.0） | ohpm 仓库 | `ohpm install @ohos/libsmbclient` | Apache-2.0（封装层），内含 Samba `libsmbclient` 二进制，`COPYING.GPLv3`（Samba 组件 GPLv3） |

`entry/oh-package.json5` 依赖：

```json5
"dependencies": {
  "@isaced/libsmb2-ohos": "file:libs/libsmb2-ohos.har",
  "@ohos/libsmbclient": "^1.0.0"
}
```

仓库 `.gitignore` 忽略 `*.har`，本地 HAR 二进制不提交；按下面步骤可复现同一文件。

## 2. HAR 下载与 SHA256 校验

```bash
mkdir -p entry/libs && cd entry/libs
curl -L --fail -o libsmb2-ohos.har \
  https://github.com/isaced/libsmb2-ohos/releases/download/v0.2.0/libsmb2-ohos.har
curl -L --fail -o SHA256SUMS \
  https://github.com/isaced/libsmb2-ohos/releases/download/v0.2.0/SHA256SUMS

# 校验（-c 读取 SHA256SUMS 中的期望值）
sha256sum -c SHA256SUMS --ignore-missing
# 或只校验 HAR：
echo "cf8a36ec323867e39cff0968b48d45917ca98a507506dad2f067b206a0ee5d83  libsmb2-ohos.har" \
  | sha256sum -c -

cd ../.. && ohpm install
```

2026-12-12 实测（Windows Git Bash）结果：

- `libsmb2-ohos.har` 大小 1,165,539 字节，SHA256 =
  `cf8a36ec323867e39cff0968b48d45917ca98a507506dad2f067b206a0ee5d83`
  （与 `SHA256SUMS` 条目、GitHub Release API 的 asset digest 三者一致；`gzip -t` / `tar tzf` 均通过）。
- `SHA256SUMS` 文件本身 SHA256 =
  `85c22a57367d35d6a82c15eecd1369802529fbe0e8ab5787602b4b17678c6eca`（与 Release API asset digest 一致）。

## 3. 实际 API（以安装后的类型声明为准）

### 3.1 `@isaced/libsmb2-ohos` 0.2.0

来源：`oh_modules/@isaced/libsmb2-ohos/Index.d.ets` 与 v0.2.0 源码 `libsmb2/src/main/ets/SmbClient.ets`。

```ts
interface SmbClientOptions {
  server: string            // host / IP，可带 smb:// 前缀
  share?: string
  username?: string
  password?: string
  domain?: string
  timeoutSeconds?: number   // 1..3600，默认 10
}
enum SmbFileType { File = 0, Directory = 1, Link = 2, Unknown = 99 }
interface SmbDirEntry {
  name: string; path: string; type: SmbFileType
  isDirectory: boolean; size: number; modifiedTime: number  // 毫秒
}
interface SmbStat {
  type: SmbFileType; isDirectory: boolean; size: number; modifiedTime: number
}
class SmbClient {
  constructor(options: SmbClientOptions)
  connectShare(share: string): Promise<void>
  disconnectShare(): void
  listShares(): Promise<SmbShare[]>
  listDirectory(path?: string): Promise<SmbDirEntry[]>
  stat(path: string): Promise<SmbStat>
  readFile(path: string, maxBytes?: number): Promise<ArrayBuffer> // 整文件读，默认 64 MiB 上限，最大 1 GiB
  writeFile(path: string, data: ArrayBuffer): Promise<void>
  mkdir(path: string): Promise<void>
  unlink(path: string): Promise<void>
  rmdir(path: string): Promise<void>
  rename(fromPath: string, toPath: string): Promise<void>
}
```

关键点：
- `listDirectory()` / `stat()` 返回 **size** 与 **modifiedTime（毫秒）**，正好用于目录列表与 mtime。
- v0.2.0 **没有 handle / offset 随机读 API**，只有整文件 `readFile(path, maxBytes)`
  （默认 64 MiB，最大 1 GiB）→ 对大视频不可用，**不作为读路径**。

### 3.2 `@ohos/libsmbclient` 1.0.0

来源：`oh_modules/@ohos/libsmbclient/Index.ets` 及 `src/main/ets/smb/*`。

```ts
setSmbCacheDir(cacheDir: string): void        // UIAbility.onCreate 调用（Task 8）
connect(workgroup: string, username: string, password: string): Promise<void>
disconnect(): Promise<void>
openDir(uri: string): Promise<SmbEntry[]>     // SmbEntry { name, type, comment }（无 size/mtime）
stat(uri: string): Promise<SmbFileInfo>       // { size, mtime, isDir, ... }
openFile(uri: string, mode?: string): Promise<number> // 异步版只返回 size，不返回 handle
runSmbExclusive<T>(op: () => Promise<T>): Promise<T>  // 串行化所有同步 libsmbclient 操作

// 同步层（文件随机读必须用它；README 要求放在 @Concurrent TaskPool 任务内执行）
smbClient.openFile(uri: string, mode: string): SmbFile // .seek()/.read()/.close()
class SmbFile {
  readonly size: number
  seek(offset: number): number
  read(buffer: ArrayBuffer, maxLen: number): number  // 单次 <= 4 MiB
  close(): void
}
```

关键约束（来自库源码与 README）：
- 异步 `openFile` 只返回 size，**不跨调用保留句柄**；随机读必须用同步 `SmbFile`。
- `SmbFile` / `SmbDir` 句柄**不能跨 Task 传递**；同步文件 I/O 必须在 `@Concurrent`
  TaskPool 任务内、由 `runSmbExclusive` 包裹执行，且需在主线程 `connect()` 之后。
- 任务内先 `new SmbClient()` → `attachToNativeContext()` 再打开文件。
- `openDir()` 条目只含 name/type/comment，不含 size/mtime。

URI 形式：`smb://host/share/path`（认证由 `connect()` 设置，不写入 URI）。
`SmbEntryType`: DIR = 7, FILE = 8, LINK = 9。

## 4. 混合方案 HybridSmbAdapter

统一接口 `SmbClient`（`entry/src/main/ets/service/smb/SmbClient.ets`）保持不变，
`SmbClientFactory.create()` 返回 `HybridSmbAdapter`（`service/smb/HybridSmbAdapter.ets`）。

组合：
- 内部持有一个 `Libsmb2Adapter` 负责 `list()` 与 `stat()`（提供 size + 毫秒 mtime）；
- 文件随机读用 `@ohos/libsmbclient` 的同步 `SmbFile`，放入 TaskPool 执行。

| 方法 | 实现 |
|---|---|
| `connect(source)` | 先 `Libsmb2Adapter.connect`（libsmb2 `connectShare`），再调用 libsmbclient 异步 `connect(workgroup,user,password)`；workgroup = `credential.domain` 或 `WORKGROUP` |
| `list(path)` | 委托 libsmb2 → `SmbEntry{ size, mtime }` |
| `stat(path)` | 委托 libsmb2 |
| `open(path)` | 先用 libsmb2 `stat` 校验存在（并记录 size），存 `token -> { path }`，返回整数 token；**不跨调用保留原生句柄** |
| `read(handle, offset, length)` | 校验 offset≥0、0<length≤8 MiB；按 token 解析路径；`runSmbExclusive(() => taskpool.execute(new TaskPool.Task(readRangeTask, uri, offset, length)))` |
| `close(handle)` | 移除 token，无原生调用 |
| `disconnect()` | 断开两个客户端 |

`readRangeTask` 是顶层 `@Concurrent` 函数：`new SmbClient()` → `attachToNativeContext()`
→ `openFile(uri,'r')` → `seek(offset)` → 循环按 ≤4 MiB 读入同一个 ArrayBuffer →
`finally` 中 `close()` → 返回 ArrayBuffer（满 `length`，EOF 则更短）。

**读上限**：单次 `read()` ≤ **8 MiB**（`HybridSmbAdapter.MAX_READ_BYTES`），限制跨线程
拷贝的 ArrayBuffer 与 worker 暂存内存；更大范围由多次 `read()` 组合。
offset/length 违规直接抛错。

TaskPool 返回类型：本 SDK（API 26）下 `@Concurrent` 任务可直接返回 `ArrayBuffer`
（编译通过，build 见第 6 节），因此**未启用** worker 回退方案。若未来 SDK 改变该约束，
回退到专用 `@ohos.worker`（worker 持有打开的 `SmbFile`，按 `{id,offset,length}` 消息
以 ArrayBuffer transfer 返回）。

`Libsmb2Adapter` 现为**元数据专用**：`open/read` 抛 `unsupported`，已删除整文件 1 GiB
读取路径。`LibsmbclientAdapter` 已删除（读路径由 Hybrid 的 `readRangeTask` 取代，无其他用途）。

工厂隔离：`SmbClient.ets` 只含接口（不引入任何 HAR）；`SmbClientFactory.ets` 才引入
`HybridSmbAdapter`。这样仅引用接口类型的单测/消费方不会传递加载 `libsmb2-ohos.har` 的 .so。

## 5. 实测流程与结果

真机执行（需先配置签名、连同一局域网 NAS）：

1. 安装 debug HAP，进入 `pages/DebugSmbPage`。
2. 输入 host / share / user / password（**不在页面与日志中记录凭据**）。
3. 点击 “Run Spike”。页面依次测量并经 hilog tag `SmbSpike` 输出：
   - `connect` 耗时；
   - `list('')`（配置根/share 根）耗时与条目数；
   - `read(token, 0, min(8MiB, size))` 头读的真实网络耗时与 **MiB/s**；
   - `read(token, floor(size/2), min(8MiB, size-floor(size/2)))` 50% 偏移随机读的真实网络耗时与 **MiB/s**。
   所有计时均围绕真实网络 I/O（list / read），不再对内存切片计时。
4. 采集：`hdc shell hilog | grep SmbSpike`。

| 候选 | SMB2/3 协商 | 列目录 | mtime | 随机读 | 吞吐 ≥15 MB/s | 30 分钟稳定 |
|---|---|---|---|---|---|---|
| HybridSmbAdapter（libsmb2 元数据 + libsmbclient 读） | 待实测 | 待实测 | 待实测 | 待实测（建议测头读与 50% 偏移） | 待实测 | 待实测 |

## 6. M0 判定（pass/fail gates）与许可

SPEC 3.3 的五项门槛（全部满足才算 M0 通过）：

1. **SMB2/3 协商**：与 NAS 正常协商并可连接。
2. **列目录**：`list()` 返回条目。
3. **mtime**：`stat()/list()` 返回合理 mtime（毫秒）。
4. **随机读**：可对指定 offset/length 读取（头读 + 50% 偏移均成功，返回字节正确）。
5. **吞吐 ≥ 15 MB/s**：头读与随机读实测 MiB/s 均达标。
6. **30 分钟稳定**：连续播放/读取 30 分钟无断连或错误。

若上述门槛不满足，应停止 M1 之后的实施并向用户报告，等待是否改走自编 libsmb2 的决定。

**许可说明**：
- `@isaced/libsmb2-ohos`：LGPL-2.1-or-later（动态链接/独立 .so，注意 LGPL 合规：随附许可与可替换性）。
- `@ohos/libsmbclient`：封装层 Apache-2.0，但内含 Samba 组件二进制（`COPYING.GPLv3`，GPLv3）。
  分发含该 HAR 的应用时需满足 GPLv3 的对应源码提供等义务；发布前必须完成许可合规确认，
  必要时考虑替换或取得法务意见。

## 7. 结论

设计结论：采用 **HybridSmbAdapter**（libsmb2 元数据 + libsmbclient 离线程随机读），
规避了两个候选单独使用的致命缺陷（libsmb2 无随机读；libsmbclient 无 size/mtime 且
文件 I/O 仅同步）。真机吞吐与 30 分钟稳定仍待 controller 执行并填表；在门槛确认前，
M1 之后的实施按规则暂缓。
