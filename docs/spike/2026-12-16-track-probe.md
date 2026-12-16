# 2026-12-16 轨道与内封字幕真机探测（P0/P1）

**状态：PCE-W30 (API 24) 已实测（2026-12-16，见文末结果）；HOP-AL10 (API 26) 尚未探测。** 早先 `hdc list targets` 返回 `[Empty]`；2026-12-16 接入 PCE-W30 平板 API 24 完成 P0/P1，结果见文末。

## 目标

- **P0**：确认内封字幕轨在 AVPlayer 上的行为，判定 SPEC B3 路径 1（`subtitleUpdate` 回调自绘）/ 路径 2（系统渲染）/ 路径 3（不支持）。
- **P1**：确认音轨 `selectTrack` 在 `prepared` / `playing` / `paused` 三态下的可用性与是否保持播放进度，以及切换后是否需要重新 `play()`、`getSelectedTracks()` 是否更新。

## 样本生成（本机 ffmpeg，scratch 目录不入库）

工具：`D:\01.Tools\ffmpeg\ffmpeg.exe`。建议 scratch 目录 `D:\Temp\nxplayer-track-probe`（不入库、不放入设备公共目录以外的位置）。

先准备两个字幕源文件（UTF-8，带时间轴，覆盖前 60 秒）：

`sub.srt`
```srt
1
00:00:01,000 --> 00:00:05,000
SRT 第一句 Hello

2
00:00:10,000 --> 00:00:14,000
SRT 第二句 World
```

`sub.ass`
```ass
[Script Info]
ScriptType: v4.00+
PlayResX: 640
PlayResY: 360

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Default,Arial,28,&H00FFFFFF,&H000000FF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,2,0,2,10,10,20,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:02.00,0:00:06.00,Default,,0,0,0,,ASS 第一句 Hello
Dialogue: 0,0:00:12.00,0:00:16.00,Default,,0,0,0,,ASS 第二句 World
```

生成 MKV（2 条 AAC 音轨 + SRT + ASS）：

```bat
mkdir D:\Temp\nxplayer-track-probe
cd /d D:\Temp\nxplayer-track-probe
D:\01.Tools\ffmpeg\ffmpeg.exe -y ^
  -f lavfi -i "testsrc=size=640x360:rate=30:duration=60" ^
  -f lavfi -i "sine=frequency=440:duration=60" ^
  -f lavfi -i "sine=frequency=880:duration=60" ^
  -i sub.srt -i sub.ass ^
  -map 0:v -map 1:a -map 2:a -map 3 -map 4 ^
  -c:v libx264 -pix_fmt yuv420p -c:a aac -c:s copy ^
  -metadata:s:a:0 language=eng -metadata:s:a:1 language=chi ^
  -metadata:s:s:0 language=chi -metadata:s:s:1 language=eng ^
  tracks_probe.mkv
```

生成 MP4（2 条 AAC 音轨 + mov_text 字幕）：

```bat
D:\01.Tools\ffmpeg\ffmpeg.exe -y ^
  -f lavfi -i "testsrc=size=640x360:rate=30:duration=60" ^
  -f lavfi -i "sine=frequency=440:duration=60" ^
  -f lavfi -i "sine=frequency=880:duration=60" ^
  -i sub.srt ^
  -map 0:v -map 1:a -map 2:a -map 3 ^
  -c:v libx264 -pix_fmt yuv420p -c:a aac -c:s mov_text ^
  -metadata:s:a:0 language=eng -metadata:s:a:1 language=chi ^
  -metadata:s:s:0 language=chi ^
  tracks_probe.mp4
```

可选对照：带内封 PGS 的 MKV（不可解析格式对照），可用 ffmpeg 将图片序列封装为 `dvd_subtitle`/`hdmv_pgs_subtitle`，若难以生成可跳过。

自查（非真机）：`ffprobe` 确认 MKV 含 v1 + a2 + s2（srt/ass），MP4 含 v1 + a2 + s1（mov_text）。

## 探测步骤

1. 在 `PlayerEngine.getTracks` / `selectTrack` / `deselectTrack` 与 `onSubtitleUpdate` 回调中临时加入 `console.info('[TRACKPROBE] ...')` 日志（记录 `getTrackDescription` 原始字段、`getSelectedTracks`、`selectTrack` resolve/reject 错误码、`subtitleUpdate` 的 `startTime/duration/text`、`position()`）。
2. 临时在播放页暴露调用入口（或使用现有调试方式），构建 debug HAP 并安装到设备：
   ```bash
   hdc install entry/build/default/outputs/default/entry-default-signed.hap
   hdc file send tracks_probe.mkv /storage/media/100/local/files/Docs/Download/tracks_probe.mkv
   hdc file send tracks_probe.mp4 /storage/media/100/local/files/Docs/Download/tracks_probe.mp4
   hdc shell hilog -r
   hdc shell hilog | findstr TRACKPROBE
   ```
   将样本放到应用可添加为本地源的目录（如上 `Docs/Download`，或通过应用内目录选择器可达的路径）。
3. 分别播放 `tracks_probe.mkv` 与 `tracks_probe.mp4`，在 `prepared` 后调用 `getTracks()`，记录轨道字段。
4. 对每条字幕轨调用 `selectTrack(subtitleIndex)`，从 `00:00:00` 播放至 20 秒，观察日志与画面。
5. 测试 `deselectTrack(subtitleIndex)` 是否成功并能关闭字幕。
6. 音轨切换：分别在 `prepared`（起播前）、`playing`（播放到 ~15s）、`paused`（暂停在 ~15s）调用 `selectTrack(audioIndex)`，记录 resolve/reject、`getSelectedTracks()` 变化、`position()` 是否保持、是否自动继续播放（是否需要手动 `play()`）。
7. 若 `getTrackDescription` 未列出字幕轨，换用另一容器样本复测，避免将样本问题误判为设备不支持。
8. 记录完成后移除全部临时 `console.info` 日志，重新构建并跑本地测试。

## 观测检查清单（待回填）

| 项目 | HOP-AL10 (API 26) | PCE-W30 (API 24) |
|---|---|---|
| MKV 字幕轨列出（index/language/track_name/codec_mime） | 待测 | 待测 |
| MKV ASS 字幕轨列出 | 待测 | 待测 |
| MP4 mov_text 字幕轨列出 | 待测 | 待测 |
| 音轨列表（2 条 AAC，index/language/name/codec_mime/channel_count/sample_rate） | 待测 | 待测 |
| `getSelectedTracks()` 初始返回 | 待测 | 待测 |
| `selectTrack(subtitleIndex)` 是否成功 | 待测 | 待测 |
| `subtitleUpdate` 是否回调，`startTime/duration/text` 正确 | 待测 | 待测 |
| 系统渲染字幕是否出现在画面 | 待测 | 待测 |
| `deselectTrack(subtitleIndex)` 是否成功/关闭字幕 | 待测 | 待测 |
| `selectTrack(audioIndex)` @ prepared | 待测 | 待测 |
| `selectTrack(audioIndex)` @ playing（进度保持？需 re-play？） | 待测 | 待测 |
| `selectTrack(audioIndex)` @ paused（进度保持？需 re-play？） | 待测 | 待测 |
| 切换后 `getSelectedTracks()` 是否更新 | 待测 | 待测 |
| 切换后 `position()` 是否保持 | 待测 | 待测 |

## 结论（待回填）

- **B3 路径判定**：待测（路径 1 自绘 / 路径 2 系统渲染 / 路径 3 不支持）。
- **音轨切换与恢复可行性**：待测（`prepared` 是否可用、是否保持进度与播放状态，对应 SPEC B4 时序）。
Task 16 复检（2026-12-16）：`hdc list targets` 仍返回 `[Empty]`，状态保持 pending。

## 2026-12-16 PCE-W30 (API 24) 实测结果

设备：PCE-W30（平板），API 24（2BD0223B21007953）。未检测到 HOP-AL10 / API 26 手机。探测通过临时 `TrackProbe` ohosTest（2/2 通过）执行；结果记录后临时测试与样本资源已从工作树删除，样本仅保留在 `.superpowers/sdd/2026-12-16-subtitles-tracks-gesture-guide/probe-assets/`（git-ignored scratch）。

样本：12s 320x180 H.264 + 2 条 AAC 音轨（chi/eng，`codec_mime` 为 `audio/mp4a-latm`）+ 内封 SRT 与 ASS 字幕轨的 MKV。

### P0（内封字幕）

- `getTrackDescription` 列出：video `track_index 0` `type 1`；audio `track_index 1`（language `chi`、name `audio`）与 `track_index 2`（language `eng`、name `audio`）均为 `type 0`；subtitle `track_index 3` `type 2`、`codec_mime` `application/x-subrip`、name `subtitle`。
- 初始 `getSelectedTracks` 返回 `[0, 1, 3]`。
- `prepared` 阶段调用 `selectTrack(3)` 成功。
- 播放过程中 `subtitleUpdate` 回调触发，收到 `{"text":"第一句中文测试字幕","startTime":500,"duration":3499}` 与 `{"text":"第二句中文字幕","startTime":5000,"duration":3999}`。
- 结论：内封字幕轨可选择且 `subtitleUpdate` 正常投递文本与时间轴，**路径 1（自绘）在本设备/容器上可用**；系统是否同时在画面绘制字幕未单独目视确认。

### P1（音轨切换）

- `prepared` 阶段 `selectTrack(audio 2)` 成功。
- `playing` 阶段切换 `selectTrack(audio 1)` 成功（播放进度 485→1232ms 持续推进）。
- `paused` 阶段切换 `selectTrack(audio 2)` 成功（进度保持 1232→1232ms）。
- `getSelectedTracks` 更新滞后于 `selectTrack`：`prepared` 选择后立即读取仍为 `[0, 1, 3]`，暂停态切换后读取为 `[0, 2, 3]`。
- 结论：`SELECT_TRACK_IN_PREPARED = true` 在 PCE-W30 API 24 上有效；`prepared` / `playing` / `paused` 三态均可切换音轨。

### 回填判定

- `entry/src/main/ets/service/play/TrackSupport.ets`：`TRACK_SUPPORT = 'selfRender'`、`SELECT_TRACK_IN_PREPARED = true`。
- 未验证项：HOP-AL10 (API 26) 未复测；系统渲染画面是否出现未目视确认；应用 UI 多音轨/内封字幕切换走查待用多轨样本完成。
