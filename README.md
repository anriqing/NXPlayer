# NXplayer

> 鸿蒙 7（HarmonyOS 7 / API 26）上的本地与 NAS 视频播放器项目。
> 目标：补齐 MXPlayer 式的「跨目录最近添加」与「指定第 x 秒画面做封面」。

## 结论速览

| 问题 | 结论 |
|---|---|
| 现成 App 有没有同时满足两项的 | 没有。VidHub 只有「最近添加」且依赖 TMDB 刮削；流心两项都缺但底子最好 |
| 能否开发 | 能。功能 B 约 1 人日，功能 A 约 5 到 6 人日，含联调约 8 人日 |
| 最大障碍 | 流心的 `libmpvnative` 子模块私有（公开访问 404），没有它编不出完整 HAP |
| 首选路线 | 把改动做成可合并补丁交给流心作者；备选是独立「片库伴侣」App |

## 文档

| 文档 | 内容 |
|---|---|
| [流心播放器改造方案](docs/流心播放器改造方案.md) | 验收标准、数据模型、扫描器、UI 线框、19 个文件的改动清单、工期、风险、验收用例 |
| [鸿蒙开发环境搭建](docs/鸿蒙开发环境搭建.md) | DevEco Studio 26 安装、SDK API 26、自动签名、真机调试、8 类常见报错 |

## 关键代码事实（已核对）

- 抽帧能力已存在：`FFmpegThumbnailUtil.extractScreenshot(uri, positionMs, requestId)`、`extractCover`、拖动条帧预览 `framePreviewSession`。
- 封面落盘已存在：`ImageFileUtil.savePickedCover(uri, date)`，入口在 `VideoItemComponent.changeVideoCover`（长按「修改封面」）。
- 现有「最近」只有两种：文件夹内「按添加时间排序」，以及「最近播放」（上限 30 条）。
- WebDAV 的 PROPFIND 目前只要 `resourcetype` 和 `getcontentlength`，加 `getlastmodified` 即可拿到真实修改时间。
- SMB 的 `SmbEntry` 只有 `{name, size, directory}`，没有 mtime，先用「首次发现时间」做索引。

## 环境

| 项 | 要求 |
|---|---|
| IDE | DevEco Studio 26.0.x（配套 HarmonyOS SDK 26 / API 26） |
| 设备 | 鸿蒙 7 手机/平板，仅在 arm64 真机可调试 |
| 签名 | 华为账号实名 + 自动签名（调试证书约 1 年有效） |
| 系统设置 | 开发者模式 + USB 调试 + 关闭纯净模式「增强防护」 |

## 下一步

1. 完成华为开发者账号实名认证。
2. 装 DevEco Studio 26 与 SDK，先跑通一个空白工程的真机安装。
3. 向流心作者申请 `libmpvnative` 只读权限，或准备提 PR。
4. 拿到权限后先做功能 B（一天可验证），再做功能 A。

## 会话迁移说明

本项目的规划会话已从 `D:\03.Docs\MyNotes` 工作区迁到本项目工作区：

- 会话记录：`~/.dsh/sessions/--D-04.Work-NXplayer--/session-dadf9a52-a2d9-41cf-b895-c4dcb888bff8/`
- 会话内 `cwd` 已改写为 `D:\04.Work\NXplayer`，工作区登记已更新。
- 原文件未删除，作为安全副本保留在旧工作区目录；改动前的完整备份在 `~/.dsh/.backups/move-session-2026-12-12T06-11-31-778Z/`。
- **需要重启 DSH 才能在新工作区看到这条会话**；迁移那一刻之后的对话仍写在旧文件里，不会回填。

回滚方式：把备份目录里的 `session/` 与 `workspace.json` 覆盖回原位置，再重启。
