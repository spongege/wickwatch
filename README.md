# Wickwatch · 守芯

![Wickwatch 的铜色提灯](lantern.png)

Wickwatch 是一盏住在 macOS 桌面的守候灯。离开座位跑构建、等 Agent 改完代码，或需要一小时内保持屏幕常亮时，可以把这段时间交给它。灯亮表示 Wickwatch 正在为当前桌面会话申请保持唤醒。点灯打开控制面板，拖动可以换个位置。

A small macOS lantern for keeping your Mac awake during a coding session. Click the lantern or its menu bar icon to start a timer, watch a coding agent, or reconnect using Screen Sharing. The interface follows your system language (English or Chinese).

## 下载和运行

[GitHub Releases](https://github.com/spongege/wickwatch/releases/latest) 提供 Apple Silicon 版。下载 ZIP、解压后打开 Wickwatch。应用出现在菜单栏，首次运行时手动守候和 Agent 检测均关闭。

系统要求为 macOS 14 或更新版本。发布包采用本地 ad-hoc 签名，未经 Apple 公证，Gatekeeper 可能要求额外确认。也可以使用下方命令从源码构建。

![守候面板实机预览](panel.png)

## 三种用法

| 什么时候用 | 怎么操作 |
| --- | --- |
| 离席跑一项任务 | 在「守候」选择 25 分钟、60 分钟、自定 1–720 分钟或不限时。按需勾选屏幕常亮。也可以等键鼠空闲 5 分钟再开始计时。 |
| 后台开着几个 Agent | 在「Agent」选 CPU 活动或进程存在。前者比较 Agent 及其子进程各自的 CPU 增量，后者适合长时间等待网络响应的 CLI。最后一次信号后再守候 90 秒。 |
| 从另一台设备回到 Mac | 在「连接」打开 macOS 共享设置，启用屏幕共享并配置允许访问的用户。复制地址或出示二维码给局域网中的兼容客户端。也可直接输入另一台 Mac 的主机名或 IP 打开系统屏幕共享客户端。 |

### 守到一条命令结束

用内置命令行入口包住一次构建或测试。命令仍在当前终端运行，参数和退出码原样传递，命令结束时系统自动释放这次唤醒。这个入口可独立于桌面提灯使用。

```sh
/Applications/Wickwatch.app/Contents/MacOS/Wickwatch --run swift test
```

### 自动守候的判断依据

- 内置可执行文件名为 `claude`、`codex`、`gemini`、`cursor-agent`、`copilot`、`aider`、`opencode`，支持添加其他精确名称。采样仅读取当前用户的进程名、PID、父 PID 和 CPU 时间。
- 活动模式每 3 秒比较一次样本。某个进程累计消耗至少 0.05 秒 CPU 即视为活动。网络等待、极短的子进程和只显示为通用解释器的脚本可能无法识别，可改用命令行入口。
- 自动守候默认在电池供电且剩余电量不高于 20%，或系统报告严重热压力时暂停。手动会话独立计时。休眠、重启和关闭笔记本盖仍由 macOS 管理。
- 面板显示守候原因，结束后保留最近一次守候时长。桌面提灯可以隐藏。外观、Agent 检测偏好和灯的位置会保存在本机。

### 远程连接

二维码仅含 `vnc://` 地址。连接认证、屏幕内容、键鼠输入和远端显示选项由系统「屏幕共享」处理。手机需要支持 VNC 的客户端；跨网络连接需要可路由的 VPN 地址。局域网的 `.local` 名称依赖 Bonjour，无法解析时可在客户端填写 IP。Wickwatch 不启动监听端口，也不代为打开系统共享权限。

## 从源码构建

安装支持 Swift 6 的 Xcode 或 Command Line Tools，在仓库目录执行：

```sh
make check
make app
open dist/Wickwatch.app
```

`make archive` 生成当前架构的 ZIP 和 SHA-256 校验文件。应用图标、菜单栏图形与桌面提灯均由项目内 Swift 绘图代码生成，无外部包依赖。
