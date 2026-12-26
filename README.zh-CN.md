# Wickwatch · 守芯

[English](README.md) · [下载 macOS 版](https://github.com/spongege/wickwatch/releases/latest) · [性能实测](docs/performance.md)

Wickwatch 是一盏 macOS 桌面提灯。离开座位跑构建、等编程 Agent 完成任务，或准备从另一台设备连接时，都可以用它让 Mac 保持唤醒。灯亮表示桌面应用正在持有系统唤醒请求。单击提灯打开面板，悬停显示快捷操作，拖动可将它移到另一台显示器。

<p align="center"><img src="panel.png" width="412" alt="限时守候中的 Wickwatch 面板，显示剩余时间和会话控件"></p>

## 安装

1. 从同一版 Release 下载 ZIP 和对应的 `.sha256` 校验文件。Apple 芯片选择 `arm64`，Intel 芯片选择 `x86_64`。系统要求为 macOS 14 或更新版本。
2. 在下载目录校验 ZIP。以 Apple 芯片版为例，运行 `shasum -a 256 -c Wickwatch-0.3.0-macOS-arm64.zip.sha256`。
3. 解压，将 **Wickwatch.app** 移到「应用程序」并打开。桌面提灯和菜单栏图标即会出现。首次启动时，手动守候和 Agent 检测均关闭。

发布包采用 ad-hoc 签名，未经 Apple 公证。首次打开下载的应用时，macOS 可能要求你确认。[Apple 关于打开下载应用的说明](https://support.apple.com/zh-cn/102445)

## 选择守候方式

| 使用场景 | 操作 | 效果 |
| --- | --- | --- |
| 离席等待构建 | **守候** → 25 分钟、60 分钟、自定（1–720 分钟）或不限时 | 可立即开始，也可等键鼠空闲五分钟后开始。支持屏幕常亮，限时会话中可点「+15 分钟」延后结束。 |
| 等待编程 Agent | **Agent** → CPU 活动或进程存在 | 守候指定进程，活动模式还会追踪其子进程。最后一次信号后继续守候 90 秒。 |
| 从其他设备连接 | **连接** → 打开共享设置 | 在 macOS 启用「屏幕共享」并选择允许访问的用户，再复制可达地址或出示二维码。 |
| 在终端工作 | `--for`、`--run` 或 `--wait-pid` | 单独按时长、命令运行周期或已有进程建立守候。 |

「守候」页的「复制命令行示例」菜单可复制上述三种终端模式的用法。面板会显示保持唤醒的原因、限时手动守候的剩余时间，以及最近一次已完成的守候时长。点击桌面、切换应用或按 Esc 都可收起面板。守候继续运行；再打开时会恢复刚才的页面和输入草稿。

### 快捷操作

- 在提灯上悬停，可以开始或结束当前选定的手动守候、切换上次启用的 Agent 检测模式，或打开面板。在「快捷」页可将工具栏放在提灯下方、左侧或右侧，靠近屏幕边缘时会自动避让。
- 可为各个可用的屏幕角指定动作。指针停留半秒触发一次，移出后可再次触发。每台显示器均生效；拖动时跳过，macOS 已占用的角保留给系统。四角默认全部关闭。
- 面板内用 **⌘1–⌘4** 切换守候、Agent、连接和快捷页，按 **Esc** 关闭。隐藏桌面提灯后，也可在访达中再次打开 Wickwatch 找回控制面板。界面支持中英文，跟随系统语言和「减弱动态效果」设置。

### Agent 检测和配置

- 内置可执行文件名为 `claude`、`codex`、`gemini`、`cursor-agent`、`copilot`、`aider`、`opencode`。在 Agent 页输入其他精确名称，用英文逗号分隔，点「保存」生效。同名图形应用与 CLI 分开识别。
- 存在模式检查可执行文件名。活动模式约每三秒读取当前用户进程的 PID、父 PID、可执行文件名和累计 CPU 时间。进程自身或某个后代进程增加至少 0.05 秒 CPU 时间即视为活动。短命子进程、网络等待和以通用解释器运行的脚本可能无法识别，这些场景可以选存在模式或命令行守候。
- 默认开启电量与温度保护。使用电池且剩余电量不高于 20%，或系统报告严重热压力时，自动守候暂停。手动会话独立计时。合盖、主动休眠和重启仍由 macOS 管理。
- 偏好保存在本机 `io.github.spongege.wickwatch` 域，包括时长预设、屏幕和空闲选项、Agent 模式与名称、提灯位置、触发角和首选共享地址。升级后沿用已有设置；退出应用会结束当前手动会话。

### 屏幕共享

在「连接」选择 Bonjour 名、局域网 IP 或对端可达的 VPN 地址。二维码与复制的 `vnc://` URL 内容一致。切换网络后点「刷新」，原地址仍可用时会继续选中。若 Bonjour 名无法解析，可选列表中的 IP。输入另一台 Mac 的主机名或 IP 即可打开系统「屏幕共享」客户端。手机需要支持 VNC 的客户端。认证、键鼠输入和屏幕内容由 macOS 管理。

## 命令行

以下三种命令均可在桌面应用关闭时独立运行。它们在当前终端前台执行，桌面应用的会话设置保持原值。

```sh
wick=/Applications/Wickwatch.app/Contents/MacOS/Wickwatch
"$wick" --for 25                  # 不带单位时按分钟计
"$wick" --for 90s                 # 支持 s、m、h，范围 1 秒至 12 小时
"$wick" --for 2h --display        # 同时防止屏幕因空闲休眠
"$wick" --run swift test          # 透传参数、输入输出和命令退出码
"$wick" --wait-pid 12345          # 替换为已启动任务的 PID
"$wick" --help
```

限时守候到期自动释放，也可按 Ctrl-C 提前结束。PID 守候会在目标进程退出时释放；按 Ctrl-C 只会结束守候，目标进程继续运行。其退出码表示守候结果，需要任务本身的退出码时请使用 `--run`。

## 构建与验证

在 macOS 安装支持 Swift 6 的 Xcode 或 Command Line Tools，以及 Python 3。应用无外部包依赖。SwiftUI 和 AppKit 绘制提灯、菜单栏图形和图标，打包使用由 Swift 绘图导出的 1,024 像素图标；修改图标后可在已登录的 Mac 上运行 `make refresh-artwork` 更新。IOKit 管理唤醒请求，PID 守候通过内核退出事件结束。

```sh
make check                   # Swift 测试、真实唤醒请求、CLI 集成测试
make archive verify-archive  # 打包、解包、签名验证、CLI 和 GUI 检查
open dist/Wickwatch.app
make benchmark               # Release 模式扫描基准和真实桌面采样
```

`make ui-check` 在已登录的 Mac 桌面验证面板，并将实机截图保存到 `.build/panel.png`。`PERF_SECONDS=600 make benchmark` 可将每个场景的采样时间延长至十分钟。CI 对两种 Mac 架构分别构建和验证。[测量方法及结果](docs/performance.md)

[交互研究：离线体验提灯与页签转场原型](docs/design/README.md)
