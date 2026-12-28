# Performance and runtime behavior · 性能与运行机制

The comparison uses the previous `main` revision (`acd96ab`, bundle version 0.2.0) as its baseline. Measurements are from an Apple M3 Pro running macOS 27.3 arm64, built with Swift 6.4.4 and release optimization. These are measurements on one desktop, with its normal background processes and a logged-in graphical session.

对照基线为改造前的 `main`（`acd96ab`，应用版本 0.2.0），两版均在同一台 Apple M3 Pro、macOS 27.3 arm64、Swift 6.4.4 上以 Release 模式构建。结果反映这台已登录桌面且存在正常后台进程的机器。

## Desktop measurements · 桌面实测

Both apps ran with the lantern visible and the panel closed. Each 60-second scenario starts after a five-second warm-up. The harness samples macOS `proc_pid_rusage` every five seconds, distinguishes RSS from physical footprint, and includes exited child processes such as `ps` in the one-core CPU percentage. It excludes the synthetic agent’s own CPU. The agent scenarios enable the fixture by exact name and disable the optional battery/thermal guard for a repeatable input. Each scenario checks the app’s power assertion at the start and end of sampling and after process exit.

两版均保持提灯可见、面板关闭。每个场景预热五秒，再采样 60 秒。脚本每五秒从 macOS `proc_pid_rusage` 取样，区分 RSS 与物理内存占用。CPU 按单核百分比计算，包含已退出的 `ps` 等子进程，排除模拟 Agent 自身的 CPU。Agent 场景按名称加入专用测试进程并关闭可选的电量与温度保护。每组均在采样前后及退出后核对系统唤醒请求。

| Scenario / 场景 | One-core CPU / 单核占用 (baseline → new) | Median RSS / 驻留内存中位数 (MiB) | Median footprint / 物理内存中位数 (MiB) |
| --- | ---: | ---: | ---: |
| Idle / 空闲 | 0.182% → 0.083% | 79.22 → 49.33 | 31.41 → 17.14 |
| Agent presence / 进程存在 | 2.977% → 1.893% | 80.02 → 50.06 | 31.52 → 17.89 |
| Agent activity / CPU 活动 | 2.446% → 1.870% | 67.11 → 50.28 | 31.39 → 18.14 |

The idle pair was fixed before the final sample was read. Of 66 baseline window observations, 65 showed only the lantern and one returned no visible window. All 65 observations of the release build showed only the lantern. CPU time over the minute fell from 0.1093 to 0.0499 s. Interrupt wakeups rose from 28 to 41 in this pair. Two preliminary baseline trials had 49/55 and 0/66 lantern-only observations, with RSS medians of 62.95 and 79.59 MiB. The probe reports process-level interrupt wakeups separately from the presence or absence of a session timer.

在读取最终样本之前已固定空闲对照组。旧版 66 次窗口观察中，65 次只看到提灯，1 次未见窗口；最终版 65 次均只看到提灯。一分钟内 CPU 用时从 0.1093 秒降至 0.0499 秒，进程中断唤醒计数从 28 升至 41。另两轮旧版预试仅见提灯的次数分别为 49/55 和 0/66，相应 RSS 中位数为 62.95 和 79.59 MiB。中断唤醒是进程级指标，会话定时器是否运行由独立测试验证。

Before the click-away change, an idle trial without window-geometry samples produced 107.33 MiB median RSS, 46.24 MiB median footprint and 1.357% CPU. The footprint fell by 112.84 MiB during that minute. We could not establish which windows were visible at every sample or the cause of the transient. The paired rerun recorded lantern-only, no-window and other-window observations.

点外关闭修复前，一轮未持续记录窗口状态的空闲测试录得 RSS 中位数 107.33 MiB、物理内存中位数 46.24 MiB、CPU 1.357%，当分钟内物理内存下降 112.84 MiB。该轮无法还原各采样点的窗口状态，也无法确定瞬时开销的来源。配对复测逐次统计仅有提灯、无可见窗口及有其他窗口三种结果。

The separate closed-panel integration test first opens and closes the real controls, then starts a uniquely named fixture. After that process exited, the extracted release app released its assertion after 90.4 s in presence mode and 90.5 s in activity mode. Both app processes remained alive.

另一个端到端测试先打开并关闭实际面板，再启动独立命名的测试进程。进程退出后，从 ZIP 解包的应用分别在 90.4 秒（存在模式）和 90.5 秒（活动模式）释放系统唤醒请求，应用自身继续运行。

### Startup and sustained activity · 启动与持续运行

From launch to the first visible 83 × 83 lantern, the median of five alternating launches was 273.57 ms for the baseline and 178.21 ms for the candidate. The first run of each copy took 1,067 and 719 ms respectively. System caches were left intact.

从启动到首个 83 × 83 提灯窗口可见，两版交替启动五次的中位数分别为 273.57 ms 和 178.21 ms。两份应用的首次启动分别为 1,067 ms 和 719 ms，未清空系统缓存。

A 600.02-second activity run collected 121 samples. The app and its children used 1.675% of one core. Median RSS was 64.25 MiB, median physical footprint 37.22 MiB and sampled peak footprint 158.61 MiB. Every one-minute footprint sample from minute four through minute ten was 37.22 MiB. The assertion was present at both endpoints and gone after exit. This run overlapped the later UI build and tests. Activity, presence and soak measurements used the final scheduler before the click-away change to `Desktop.swift`. The final ZIP received its own panel, lifecycle, startup and idle checks. Longer-term growth and wake behavior on other hardware remain unmeasured.

600.02 秒活动模式测试共采样 121 次，应用及子进程占用单核 CPU 的 1.675%。RSS 中位数为 64.25 MiB，物理内存中位数 37.22 MiB，采样峰值 158.61 MiB。第 4 至第 10 分钟的逐分钟物理内存均为 37.22 MiB。采样首尾均有唤醒请求，进程退出后已释放。其间另有 UI 构建和测试。活动模式、存在模式与持续运行采用最终调度器，测量时尚未加入 `Desktop.swift` 的点外关闭改动。最终 ZIP 另行通过了面板、守候生命周期、启动及空闲测量。更长周期的内存趋势及其他硬件上的唤醒行为仍有待测量。

## Process scanner · 进程扫描

Each fixture processes 2,048 rows × 128 snapshots. The table gives the median of three alternating trials per version. The parser produced 262,144 rows in every trial. Presence and activity produced 256 and 128 matches respectively in both versions. These timings isolate CPU work on synthetic input and exclude spawning `ps`.

每轮基准处理 2,048 行 × 128 份快照，表中给出两版交替运行三轮的中位耗时。两版每轮均解析出 262,144 行，存在检测和活动检测的命中总数分别为 256 和 128。该基准测量固定输入上的处理开销，不包含启动 `ps` 的时间。

| Workload / 负载 | Baseline / 基线 (ms) | v0.3.0 (ms) |
| --- | ---: | ---: |
| Parse process rows / 解析进程行 | 818.88 | 473.84 |
| Match executable names / 匹配进程名 | 12.24 | 4.92 |
| Attribute CPU to agent trees / 归属进程树 CPU | 101.18 | 24.03 |

## Architecture and product choices · 架构与功能取舍

- SwiftUI, AppKit and IOKit already provide system windows, accessibility, power assertions and notifications on macOS 14. The old desktop performed a periodic state refresh even at rest and constructed its controls at launch. Addressing those costs preserves the existing binary entry points and preferences without adding a runtime. 原有技术栈可直接使用 macOS 14 的窗口、辅助功能、电源请求和系统通知。本次直接减少空闲刷新和启动时的控件创建，沿用原有入口及偏好格式。
- The session model schedules the next real deadline. An idle or indefinitely lit lantern with agent watch off has no recurring session timer. A visible countdown updates once per minute. Closing its window releases the view tree. Hot-corner mouse monitoring remains opt-in. 守候模型按下一次需要处理的事件调度；Agent 关闭时，空闲和不限时手动守候都没有周期会话定时器。可见倒计时每分钟刷新，关闭窗口会释放视图树，触发角仍需主动启用。
- Presence asks `ps` only for executable names. Activity compares CPU deltas on a utility task, caches shared ancestor lookups within a snapshot, and keeps the preceding snapshot for the next comparison. A generation check discards stale results when the configuration changes. Power protection pauses scanning while it rechecks the system condition. 存在模式只查询可执行文件名。活动模式在后台比较 CPU 增量、复用同一快照内的祖先进程查找，并保留上一份快照供下一轮比较。配置切换会丢弃过期结果，电量或温度保护期间仅复查保护状态。
- KeepingYouAwake demonstrates the usefulness of predefined durations and reopening preferences when the menu item is hidden. PowerToys Awake supports a standalone time limit and optional display-on. Wickwatch now exposes bounded terminal sessions and a Finder reopen path using the existing macOS power and window APIs. KeepingYouAwake 的定时守候和隐藏菜单项后的找回入口，以及 PowerToys Awake 的限时与屏幕常亮选项，对应了演示、离席构建和找回控制面板的实际场景。[KeepingYouAwake](https://github.com/newmarcel/KeepingYouAwake) · [KeepingYouAwake release notes](https://github.com/newmarcel/KeepingYouAwake/blob/main/CHANGELOG.md#v167-2025-07-18) · [PowerToys Awake CLI](https://github.com/microsoft/PowerToys/tree/main/src/modules/awake#command-line-usage)

## v0.4.0 idle comparison · 新版空闲内存回归验证

Both versions were launched normally on the same M3 Pro with an isolated preferences domain, a 52 × 52-point lantern at the same coordinates, agent detection disabled and the controls closed. Runs alternated in A–B–B–A order (A = 0.3.2, B = 0.4.0). Each run included a five-second warm-up, 60 seconds of sampling and 13 readings. No builds ran during sampling.

两版在同一台 M3 Pro 上从正常入口启动，使用隔离偏好域。桌面上仅显示一盏位置相同、52 × 52 点的提灯，Agent 关闭，面板收起。按 A–B–B–A 顺序运行（A 为 0.3.2，B 为 0.4.0），每轮预热 5 秒、采样约 60 秒，取得 13 个读数。采样时未同时编译。

| Version / 版本 | Median RSS / RSS 中位数 (MiB) | Median physical footprint / 物理内存中位数 (MiB) | Peak sampled footprint / 物理内存采样峰值 (MiB) | CPU % of one core / 单核 CPU |
| --- | ---: | ---: | ---: | ---: |
| 0.3.2 trial 1 | 48.906 | 17.204 | 17.844 | 0.0048% |
| 0.4.0 trial 1 | 40.922 | 17.110 | 18.110 | 0.0077% |
| 0.4.0 trial 2 | 39.344 | 17.235 | 17.969 | 0.0095% |
| 0.3.2 trial 2 | 40.594 | 17.204 | 17.969 | 0.0811% |

The idle physical footprint remained near 17.2 MiB. The highest 0.4.0 sample exceeded the highest 0.3.2 sample by 0.141 MiB. No app-owned listener or child process was observed during the four idle runs. The optional browser helper was off. These measurements describe the desktop app on this Mac. They do not measure an active remote session, other software, or multi-day growth.

空闲物理内存占用均在 17.2 MiB 附近，新版的最高采样值比旧版高 0.141 MiB。四轮均未观测到应用自有的 TCP 监听或子进程，浏览器桥接没有启动。这组数据只覆盖该 Mac 上的桌面应用，不覆盖正在串流的远程会话、其他产品或数天运行趋势。

## v0.5.0 measurements · v0.5.0 性能与实机验证

Measured on the same Apple M3 Pro (macOS 27.3 arm64, Swift 6.4.4, Release build) after adding physical display disconnection (`CGVirtualDisplay` + session-scoped soft disconnect), zero-polling Smart Triggers (`NSWorkspace` + IOKit power notifications), live duration switching, on-demand wake assertion inspection (`IOPMCopyAssertionsByProcess`), and the five-tab UI.

在同一台 Apple M3 Pro（macOS 27.3 arm64、Swift 6.4.4、Release 构建）上完成测量。本版新增了断开物理屏（虚拟 HiDPI 显示器与会话级软断开）、事件驱动零轮询智能触发器、点灯状态实时切换时长、按需系统唤醒审计及五页签界面。

| Scenario / 场景 | Duration / 时长 | Median RSS (MiB) | Median physical footprint (MiB) | Peak sampled footprint (MiB) | One-core CPU / 单核占用 | Live children / TCP listeners |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| Idle / 空闲 (exact v0.5.0 build 8) | 60.03 s (13 samples) | 50.25 | 17.49 | 18.47 | 0.008% | 0 / 0 (114 checks) |
| Agent presence / 进程存在 | 30.02 s (7 samples) | 51.67 | 18.67 | 19.59 | 1.304% | 0 / 0 |
| Agent activity / CPU 活动 | 30.01 s (7 samples) | 51.05 | 18.36 | 18.91 | 1.379% | 1 (`ps`) / 0 |

Real-hardware physical display soft-disconnection was verified on the M3 Pro: before blackout active displays were `[1]` (brightness `0.24684268`); during privacy blackout active displays switched to `[6]` (virtual HiDPI display only, physical panel off); after `restoreAllPhysicalDisplays()` display `1` reconnected with identical brightness `0.24684268` and the virtual display disappeared cleanly. All **76 Swift tests across 12 suites** passed on two consecutive `make check` runs with zero Swift compiler warnings; both `arm64` and `x86_64` archives passed checksum, strict signature, version, and architecture verification, and both 90-second closed-panel agent lifecycle checks released their power assertions at `90.4 s`.

物理屏软断开在 M3 Pro 实机验证通过：断开前活跃显示列表为 `[1]`（亮度 `0.24684268`）；开启虚拟隐私屏后切换为 `[6]`（仅虚拟屏活跃、物理屏断开待机）；恢复后物理屏 `1` 重新上线且亮度精确还原为 `0.24684268`，虚拟屏随即卸载。连续两轮 `make check` 均以 **12 组 76/76 项全过、零 Swift 编译告警**通过；`arm64` 与 `x86_64` 双架构归档均通过校验、签名、版本和架构核验，两轮 90 秒收尾生命周期测试均在 `90.4 s` 释放系统唤醒请求。

### v0.5.1 end-to-end hardware & dropdown menu verification · v0.5.1 端到端真机与下拉菜单实测

On Apple M3 Pro (macOS 27.3.1), v0.5.1 fixed Objective-C `CGVirtualDisplay` ARC ownership (`Unmanaged<AnyObject>`), switched readiness polling to non-blocking async `Task.sleep` on a dedicated descriptor queue, and switched instant display sleep to `/usr/bin/pmset displaysleepnow` with a 300 ms click-settle delay. Verification results:

- Three consecutive `make check` runs: **76/76 tests across 12 suites passed** each run, zero Swift compiler warnings, zero flakes.
- Consecutive physical display blackout/restore cycles (`Match Main` `1728×1117` and `1080p HiDPI` `1920×1080`) in the same live AppKit process: physical display `1` went offline (`CGDisplayIsOnline(1) == 0`), virtual displays took over, and on restore display `1` returned at identical brightness (`0.8125`) while virtual displays disappeared from `CGGetOnlineDisplayList` immediately with the process still running (zero leak).
- Standalone virtual display ON → OFF verified immediate creation and teardown while running.
- Right-click `SessionMenu` live hardware tests: `Switch duration` (`30m → 60m → ∞ → 30m`), `Disconnect / Restore physical display`, and `Sleep displays now` (verified `CGDisplayIsAsleep(1) == 1` within ~800 ms while holding `PreventUserIdleDisplaySleep`) all passed.

在 Apple M3 Pro（macOS 27.3.1）上，v0.5.1 修复了 `CGVirtualDisplay` Objective-C 跨接引用计数泄漏与主线程同步等待阻塞，并将「立即熄屏」切换为带 300 ms 松手防误唤醒延迟的 `/usr/bin/pmset displaysleepnow`。实机验证结果：

- 连续三轮 `make check` 均 **12 组 76/76 全过**、零 Swift 编译告警、零偶发失败。
- 同一 AppKit 进程内连续执行两轮不同预设（`匹配主屏 1728×1117` 与 `1080p HiDPI`）物理屏断开与恢复：物理屏 `1` 真实下线（`CGDisplayIsOnline(1) == 0`），恢复后亮度精确还原（`0.8125`），且虚拟屏在进程仍在运行时即从系统在线列表彻底消失（零泄漏）。
- 独立虚拟屏开关实机验证创建与运行中即时释放。
- 右键 `SessionMenu` 下拉菜单实机全链路验证通过：切换守候时长（`30m → 60m → ∞ → 30m`）、断开/恢复物理屏，以及持有防熄屏请求时的「立即熄屏」（约 `787–819 ms` 实测 `CGDisplayIsAsleep(1) == 1`）。

### v0.6.0 built-in browser remote & borderless UI · v0.6.0 内置浏览器直连与无边框面板

With built-in direct browser remote (`Network.framework` single-port HTTP/WebSocket + lazy `ScreenCaptureKit` + `CGEvent`), borderless floating panel, and custom lantern size/opacity (28–120 pt, 20%–100%), idle measurements on Apple M3 Pro (macOS 27.3.1, Web Remote off, 30.03 s, 7 samples) recorded:

- **Median RSS**: `41.39 MiB` · **Median physical footprint**: `17.97 MiB` (peak `18.99 MiB`) · **One-core CPU**: `0.013%` · **Child processes / TCP listeners**: `0 / 0`.
- **Tests**: `81/81` across 13 suites (including live loopback HTTP + RFC 6455 WebSocket auth/codec tests), zero Swift compiler warnings.

内置手机/浏览器直连（`Network.framework` 单端口 HTTP/WebSocket + 惰性 `ScreenCaptureKit` + `CGEvent`）、无边框悬浮面板与自定义提灯尺寸/透明度（28–120 pt、20%–100%）上线后，在 Apple M3 Pro（macOS 27.3.1，关闭浏览器直连，30.03 s / 7 次采样）测得：

- **RSS 中位数**：`41.39 MiB` · **物理内存中位数**：`17.97 MiB`（峰值 `18.99 MiB`）· **单核 CPU**：`0.013%` · **子进程 / TCP 监听**：`0 / 0`。
- **测试**：13 组 `81/81` 全过（含真实回环 HTTP 与 RFC 6455 WebSocket 鉴权/编解码测试），零 Swift 编译告警。

### v0.7.0 themes · 三种主题实测

On the M3 Pro running macOS 27.3.1, each theme ran in a fresh process with the desktop companion visible, the panel closed and browser sharing off. After a five-second warm-up we sampled seven times over 30.02 seconds per theme. Footprint is physical memory charged to the process. CPU is a percentage of one core.

在 M3 Pro、macOS 27.3.1 上，三个主题各自启动独立进程，保留桌面提灯、关闭面板和浏览器直连。每次预热 5 秒，在 30.02 秒内采样 7 次。物理内存与 RSS 分列，CPU 以单核为 100%。

| Theme / 主题 | Median footprint / 物理内存中位数 | Median RSS / RSS 中位数 | CPU |
| --- | ---: | ---: | ---: |
| Classic / 经典 | 17.66 MiB | 41.19 MiB | 0.020% |
| One Piece / 海贼王 | 17.34 MiB | 40.67 MiB | 0.042% |
| Naruto / 火影忍者 | 17.33 MiB | 40.69 MiB | 0.030% |

Separate process and socket samples counted zero children, TCP listeners and UDP endpoints for every theme. Both runs of `make check` passed all 84 tests. The extracted app rendered the five tabs under each theme in both light and dark appearance. Changing the theme from either native context menu preserved the running session’s deadline.

各主题另行抽查均为 0 子进程、0 TCP 监听、0 UDP 端点。两轮 `make check` 各通过 84 项测试。解包后的应用逐一渲染了三个主题的五个页签及深浅两种外观。从两个右键菜单入口切换主题均保留了当前守候的截止时间。

```sh
python3 Tests/Performance/desktop.py dist/Wickwatch.app --scenario idle --seconds 30 --theme classic --theme onePiece --theme naruto
```

### v0.8.0 on the same Mac · 同机升级对照

The installed 0.7.0 and the 0.8.0 release candidate were measured on the same M3 Pro on the same day. Each cold-idle run used isolated preferences, a visible desktop companion, a closed panel and browser sharing off. The probe sampled seven times over 30 seconds after a five-second warm-up. Values below are physical footprint medians and CPU as a percentage of one core.

同日使用一台 M3 Pro 对照现有 0.7.0 和 0.8.0 发布候选。冷启动时使用隔离偏好，显示桌面提灯，关闭控制面板和浏览器直连。预热 5 秒后，在 30 秒内采样 7 次。下表内存为进程物理占用中位数，CPU 以单核为 100%。

| Theme / 主题 | 0.7.0 footprint | 0.8.0 footprint | 0.7.0 CPU | 0.8.0 CPU |
| --- | ---: | ---: | ---: | ---: |
| Classic / 经典 | 18.09 MiB | 17.55 MiB | 0.009% | 0.346% |
| One Piece / 海贼王 | 18.41 MiB | 17.31 MiB | 0.014% | 0.013% |
| Naruto / 火影忍者 | 18.39 MiB | 17.56 MiB | 0.013% | 0.021% |
| Attack on Titan / 进击的巨人 | — | 17.55 MiB | — | 0.029% |

Classic had intermittent CPU spikes on both versions (additional 30-second runs: 0.610% on 0.7.0, 0.066% on 0.8.0). In a separate 60-second alternating comparison on battery, with one display and the pointer away from the 40-point lantern, the four readings in order were **0.009%** (0.7.0), **0.009%, 0.010%** (0.8.0) and **0.272%** (0.7.0). The pointer moved during the final run. Each of these four runs had zero child processes and TCP listeners. The quiet matched runs support a similar idle CPU cost; they do not establish a speedup.

经典主题在两个版本都出现过瞬时 CPU 波动，另一次 30 秒测试旧版为 0.610%、新版为 0.066%。另以电池供电、单屏、40 pt 提灯、光标在提灯之外进行四轮各 60 秒交替对照，依次为旧版 **0.009%**、新版 **0.009%**、新版 **0.010%**、旧版 **0.272%**。最后一轮光标有移动。四轮均为零子进程、零 TCP 监听。安静条件下空闲 CPU 相近。

First opening the Classic panel produced a different working set from cold idle. Seven seconds after closing the panel, the next 30-second sample measured **34.41 MiB** in 0.7.0 and **37.91 MiB** in 0.8.0, a **3.50 MiB** increase. With identical arm64 archive options, the local ZIP grew from **2,181,221** to **2,363,943 bytes**, an increase of **178.4 KiB (8.38%)**.

首次打开经典面板再关闭，进程占用与从未打开面板的冷态有差异。关闭后等待 7 秒，再采样 30 秒，旧版为 **34.41 MiB**、新版为 **37.91 MiB**，同路径增加 **3.50 MiB**。本机用相同参数打包的 arm64 ZIP 从 **2,181,221 字节**增至 **2,363,943 字节**，增加 **178.4 KiB（8.38%）**。

The fifth-second disconnect and macOS lock recovery were checked on the physical built-in display. The virtual display became active, then the system locked once. Before sign-in, the physical display was active again at its original brightness and the virtual display was gone. No emergency recovery was needed. A single countdown window also kept its frame and static pixels stable through all five seconds.

真机完成五秒倒计时后，内建屏离线并由虚拟屏接管。触发一次真正的 macOS 锁屏后，在认证前就观察到内建屏重新在线、亮度还原、虚拟屏移除；未调用应急恢复。独立倒计时窗口的尺寸、位置和静态图像区域在这五秒内保持稳定。

## Interaction and compatibility · 交互与兼容性

The final release candidate passed 44 Swift tests in seven suites on the M3 Pro. The extracted app exercised all four pages, the three toolbar placements, system and display assertions, command/PID/timed sessions, invalid input and cancellation. Opening a second native app closed the panel and left the 83-point lantern visible. Reopening via Launch Services restored the controls. A separate native host exercised the status button, a tracked menu, a popover and Escape. The outside-click callback was exercised in process. The Mac did not grant global input automation, so that run did not inject a real desktop click. Power guard thresholds and wall-clock transitions were covered in tests, without changing the Mac’s clock or battery level.

最终候选包在 M3 Pro 上通过七组共 44 项 Swift 测试。解包后验证了四个页面、三种工具栏位置、系统与屏幕唤醒请求、命令/PID/限时守候、异常输入和取消。切换到另一款原生应用后，控制面板收起，仅保留 83 点宽的桌面提灯；通过 Launch Services 再次打开可恢复面板。独立原生测试验证了菜单栏按钮、菜单跟踪、弹层和 Esc。点外关闭回调在进程内验证，这台 Mac 未授予全局输入自动化权限，未注入真实桌面点击。电量、热保护及系统时间变化通过测试覆盖，未修改设备时钟或电池状态。

GitHub’s hosted Intel macOS 15 VM aborted in the Metal loader when SwiftUI tried to render a window. Its CI job exercises CPU-only tests, code signing, ZIP extraction, architecture/version checks and the real command-line power assertions. `make verify-archive` on a graphical Mac includes the full UI and agent lifecycle tests by default. Both arm64 and x86_64 packages were exercised on the M3 Pro, the latter under Rosetta.

GitHub 托管的 macOS 15 Intel 虚拟机在 SwiftUI 绘制窗口时触发 Metal 驱动断言。该 CI 任务执行非窗口测试、签名、ZIP 解包、架构和版本检查，以及真实命令行唤醒请求验证。在图形桌面上运行 `make verify-archive` 默认包含完整 UI 和 Agent 生命周期测试。两种架构的安装包均在 M3 Pro 上验证，x86_64 包通过 Rosetta 执行。

## Reproduce · 复现方法

On a logged-in Mac, run the following commands from the repository root. The desktop probe copies and re-signs the app under a unique temporary bundle ID, controls its own test process, checks its power assertion and removes the test preferences on exit. It leaves your installed app and saved settings in place.

在已登录的 Mac 桌面中，从仓库根目录运行以下命令。脚本复制应用、更换临时 bundle ID 并重新签名，创建专用测试进程，核对唤醒请求，在退出时删除测试偏好。已安装的应用和现有设置继续保留。

```sh
make check
make archive verify-archive
make benchmark
python3 Tests/Performance/desktop.py dist/Wickwatch.app --scenario activity --seconds 600

# Compile the very same fixture against the baseline.
git show acd96ab:Sources/Wickwatch/Policy.swift > .build/Policy-baseline.swift
swiftc -O .build/Policy-baseline.swift Tests/Performance/ScannerBenchmark.swift -o .build/scan-baseline
.build/scan-baseline
```

The harness emits one JSON object per desktop scenario. Sampled peak and median values depend on the host, process count, warm caches and window server. Monitor `footprint_change_mib` over longer sessions and repeat runs before drawing conclusions about growth.

桌面脚本按场景输出 JSON。峰值和中位数会受机器、进程数、缓存及窗口服务器影响。可延长采样并重复运行，结合 `footprint_change_mib` 分析长期增长。
