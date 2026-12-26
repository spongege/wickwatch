# Wickwatch · 守芯

![Wickwatch 的铜色提灯](lantern.png)

Wickwatch 是一盏住在 macOS 桌面的守候灯。离开座位跑构建、等 Agent 改完代码，或需要一小时内保持屏幕常亮时，可以把这段时间交给它。灯亮表示 Wickwatch 正在为当前桌面会话申请保持唤醒。点灯打开控制面板，拖动可以换个位置。

A small macOS lantern for keeping your Mac awake during a coding session. Hover for quick controls, assign a hot corner, or keep an existing process awake with `--wait-pid`. Use the Connect tab to share a LAN or VPN address. The interface follows your system language (English or Chinese).

## 下载和运行

[GitHub Releases](https://github.com/spongege/wickwatch/releases/latest) 提供 Apple Silicon 版。下载 ZIP、解压后打开 Wickwatch。应用出现在菜单栏，首次运行时手动守候和 Agent 检测均关闭。

系统要求为 macOS 14 或更新版本。发布包采用本地 ad-hoc 签名，未经 Apple 公证，Gatekeeper 可能要求额外确认。也可以使用下方命令从源码构建。

下文介绍 `main` 分支的 0.2.0 功能。使用已发布的 ZIP 时，请以对应 Release 标注的版本为准。

![守候面板实机预览](panel.png)

## 三种用法

| 什么时候用 | 怎么操作 |
| --- | --- |
| 离席跑一项任务 | 在「守候」选择 25 分钟、60 分钟、自定 1–720 分钟或不限时。可以选择屏幕常亮，也可以等键鼠空闲 5 分钟再开始计时。有限时长的守候开始后，点「+15 分钟」即可延后结束时间。 |
| 后台开着几个 Agent | 在「Agent」选 CPU 活动或进程存在。前者比较 Agent 及其子进程各自的 CPU 增量，后者适合长时间等待网络响应的 CLI。最后一次信号后再守候 90 秒。 |
| 从另一台设备回到 Mac | 在「连接」打开 macOS 共享设置并启用屏幕共享。选择对端可达的 Bonjour、局域网或 VPN 地址，再复制或出示二维码。输入另一台 Mac 的主机名或 IP 可打开系统屏幕共享客户端。 |

### 提灯快捷栏与屏幕触发角

将指针移到提灯上，即可开始或结束手动守候、切换 Agent 检测、打开面板。手动按钮沿用面板里选好的时长和空闲条件，Agent 按钮恢复上次使用的检测模式。在「快捷」页可把工具栏放在提灯下方、左侧或右侧，靠近屏幕边缘时它会自动避让。

同一页可以为四个屏幕角分别指定动作，默认全部关闭。设置对每台显示器都生效。停留半秒触发一次，移出再移入可以再次触发。拖动时跳过，macOS 已使用的角会标为「macOS 已占用」。

### 守到一条命令结束

用内置命令行入口包住一次构建或测试。命令仍在当前终端运行，参数和退出码原样传递，命令结束时系统自动释放这次唤醒。这个入口可独立于桌面提灯使用。

```sh
/Applications/Wickwatch.app/Contents/MacOS/Wickwatch --run swift test
```

任务已经启动时，用它的进程号接上守候。例如，任务的 PID 是 12345 时运行以下命令。

```sh
/Applications/Wickwatch.app/Contents/MacOS/Wickwatch --wait-pid 12345
```

该进程结束时，这次守候自动释放。也可以在守候命令的终端按 Ctrl-C 提前结束守候，目标进程继续运行。`--wait-pid` 的退出状态表示守候结果；需要取得任务本身的退出码时请使用 `--run`。

### 自动守候的判断依据

- 内置可执行文件名为 `claude`、`codex`、`gemini`、`cursor-agent`、`copilot`、`aider`、`opencode`，支持添加其他精确名称。采样仅读取当前用户的进程名、PID、父 PID 和 CPU 时间。
- 活动模式每 3 秒比较一次样本。某个进程累计消耗至少 0.05 秒 CPU 即视为活动。网络等待、极短的子进程和只显示为通用解释器的脚本可能无法识别，可改用命令行入口。
- 自动守候默认在电池供电且剩余电量不高于 20%，或系统报告严重热压力时暂停。手动会话独立计时。休眠、重启和关闭笔记本盖仍由 macOS 管理。
- 面板显示守候原因，结束后保留最近一次守候时长。桌面提灯可以隐藏。外观、Agent 检测偏好和灯的位置会保存在本机。

### 远程连接

二维码仅含选中的 `vnc://` 地址，与「复制地址」的内容一致。切换 Wi-Fi 或 VPN 后可以点「刷新地址」。原地址仍可用时继续选中，消失时自动选择当前可用项。局域网的 `.local` 名称依赖 Bonjour，无法解析时可从列表选 IP。连接认证、屏幕内容和键鼠输入由系统「屏幕共享」处理。手机需要支持 VNC 的客户端，跨网络连接需要可路由的 VPN 地址。

## 从源码构建

安装支持 Swift 6 的 Xcode 或 Command Line Tools，在仓库目录执行：

```sh
make check
make app
open dist/Wickwatch.app
```

`make archive` 生成当前架构的 ZIP 和 SHA-256 校验文件。应用图标、菜单栏图形与桌面提灯均由项目内 Swift 绘图代码生成，无外部包依赖。
