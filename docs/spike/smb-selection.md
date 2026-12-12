# SMB 选型验证记录（M0）

> 状态：**选型待真机实测（selection pending on-device measurement）**。
> 本仓库当前未配置签名，无法安装到真机，Task 4 Step 5 的 NAS 实测推迟到 controller
> 在真机上执行。`SmbClientFactory.create()` 目前默认返回 `Libsmb2Adapter`，仅为占位，
> 不代表选型结论。

日期：2026-12-12
基线提交：6631902

## 1. 候选与版本

| 候选 | 版本 | 来源 | 集成方式 | 许可 |
|---|---|---|---|---|
| `@isaced/libsmb2-ohos` | 0.2.0 | GitHub Release v0.2.0（`libsmb2-ohos.har`，bytecode HAR，compatibleSdkVersion 20） | 本地 HAR：`entry/libs/libsmb2-ohos.har` | LGPL-2.1-or-later |
| `@ohos/libsmbclient` | ^1.0.0（实际解析 1.0.0） | ohpm 仓库 | `ohpm install @ohos/libsmbclient` | Apache-2.0（内含 Samba `libsmbclient`，`COPYING.GPLv3`） |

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
  readFile(path: string, maxBytes?: number): Promise<ArrayBuffer> // 整文件读，上限 1 GiB
  writeFile(path: string, data: ArrayBuffer): Promise<void>
  mkdir(path: string): Promise<void>
  unlink(path: string): Promise<void>
  rmdir(path: string): Promise<void>
  rename(fromPath: string, toPath: string): Promise<void>
}
```

关键差异：**v0.2.0 没有 handle / offset 随机读 API**，只有整文件 `readFile(path, maxBytes)`。

### 3.2 `@ohos/libsmbclient` 1.0.0

来源：`oh_modules/@ohos/libsmbclient/Index.ets` 及 `src/main/ets/smb/*`。

```ts
setSmbCacheDir(cacheDir: string): void        // UIAbility.onCreate 调用（Task 8）
connect(workgroup: string, username: string, password: string): Promise<void>
disconnect(): Promise<void>
openDir(uri: string): Promise<SmbEntry[]>     // SmbEntry { name, type, comment }
stat(uri: string): Promise<SmbFileInfo>       // { size, mtime, isDir, ... }
openFile(uri: string, mode?: string): Promise<number> // 异步版只返回 size，不返回 handle

// 同步层（文件随机读必须用它；官方建议放在 Task 中执行）
smbClient.openFile(uri: string, mode: string): SmbFile // .seek()/.read()/.close()
smbClient.listDir(uri: string): SmbEntry[]
smbClient.stat(uri: string): SmbFileInfo
// SmbFile.seek(offset): number; SmbFile.read(buffer: ArrayBuffer, maxLen: number): number
```

URI 形式：`smb://host/share/path`（认证由 `connect()` 设置，不写入 URI）。
`SmbEntryType`: DIR = 7, FILE = 8, LINK = 9。

## 4. 适配器与 API 适配记录

对外统一接口 `SmbClient`（`entry/src/main/ets/service/smb/SmbClient.ets`）保持不变；
差异全部收敛在两个 adapter 内：

| 项目 | 适配要点 |
|---|---|
| libsmb2 `modifiedTime` | 已是 epoch 毫秒，直接使用（Task 4 brief 假设为秒并 ×1000，此处按实际 API 修正） |
| libsmb2 随机读 | v0.2.0 无 handle API；`open()` 用 `readFile(path, 1GiB)` 整体缓冲，`read()` 对缓冲切片。**仅适用于验证；大视频会占用整文件内存，是选型的重大风险点** |
| libsmb2 断开 | 无 `disconnect()`，使用 `disconnectShare()`（每次操作独立连接，本身无长连接） |
| libsmbclient 随机读 | 异步 `openFile` 只返回 size；adapter 用同步 `smbClient.openFile()` 保存 `SmbFile` 句柄并按 offset `seek`+`read`。同步调用在主线程有阻塞风险，后续如选此库需移入 Task/taskpool 并重新设计句柄生命周期 |
| libsmbclient 列目录 | `openDir()` 的条目不含 size/mtime；list 返回 `size: 0`，需要元数据时单独 `stat()`（调试页已改为先 stat 再读） |
| libsmbclient mtime | 假设 native `mtime` 为 epoch 秒，×1000 转毫秒；实测时需确认 |
| libsmbclient 缓存目录 | `setSmbCacheDir` 当前在调试页 `aboutToAppear` 调用；正式入口应在 `EntryAbility.onCreate`（Task 8） |

## 5. 实测结果

在同局域网真机上分别运行 `Libsmb2Adapter` 与 `LibsmbclientAdapter`，从 `pages/DebugSmbPage`
输入 host/share/user/password（凭据不落盘、不写日志），结果通过 hilog tag `SmbSpike` 采集：
`hdc shell hilog | grep SmbSpike`。

| 候选 | SMB2/3 协商 | 列目录 | mtime | 随机读 1MB | 吞吐 ≥15MB/s | 30 分钟稳定 |
|---|---|---|---|---|---|---|
| @isaced/libsmb2-ohos | 待实测 | 待实测 | 待实测 | 待实测 | 待实测 | 待实测 |
| @ohos/libsmbclient | 待实测 | 待实测 | 待实测 | 待实测 | 待实测 | 待实测 |

## 6. 结论

**选型待真机实测（selection pending on-device measurement）。** 本任务仅完成候选接入、接口与
适配器、临时验证页。`SmbClientFactory.create()` 默认 `Libsmb2Adapter` 是占位实现，不是结论。

判定规则（SPEC 3.3）：若两者均不满足五项门槛（SMB2/3 协商、列目录、mtime、随机读、吞吐
≥15MB/s、30 分钟稳定），停止 M1 之后的实施并向用户报告，等待是否改走自编 libsmb2 的决定。

已识别的选型风险（供实测时重点确认）：

1. `@isaced/libsmb2-ohos` 0.2.0 缺少随机读接口，当前适配器只能整文件缓冲，无法支撑大文件流式播放；
   即使吞吐达标也可能因内存与首字节延迟不满足要求。
2. `@ohos/libsmbclient` 的文件 I/O 只有同步句柄层，直接在主线程调用会阻塞；实测吞吐时应评估将
   I/O 放入 taskpool 后的可行性与句柄生命周期。
3. `@ohos/libsmbclient` 内含 Samba 组件（GPLv3 许可文件随包分发），发布前需确认许可合规。
