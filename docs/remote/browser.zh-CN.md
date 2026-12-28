# 在浏览器中控制 Mac

从同一 Release 下载 `Wickwatch-0.4.0-Browser.zip` 和对应校验文件。在控制电脑校验并解压后，从**含 Tools/ 子目录的解压目录**打开终端。「连接」页可以复制带有目标主机的完整命令。首次运行会安装控制端，后续运行会打开原安装。

```sh
python3 Tools/Browser/install.py --connect studio.local
```


[English](browser.md) · [桌面应用指南](https://github.com/spongege/wickwatch/blob/v0.4.0/docs/guide.zh-CN.md)

可选控制端运行在**你面前的那台电脑**上。它在浏览器中显示另一台 Mac 的桌面，并发送键鼠输入。目标 Mac 继续使用已有的 macOS「屏幕共享」。控制端经局域网或现有私有 VPN 连接到一个指定的主机名或 IP。Wickwatch 桌面应用和守候会话可以独立运行。

## 手机或另一台设备直接打开私有 HTTPS 链接

在**被控 Mac 上**运行浏览器配套工具，可让具有私有网络访问权限的浏览器直接通过 HTTPS 打开桌面。Python 与查看器只装在这台 Mac 上。手机或电脑须已有到该 Mac 的授权网络路径，例如已接入允许访问的同一受管 tailnet。

1. 在 Mac 上为目标账户启用「屏幕共享」。在解压的配套工具目录运行 `python3 Tools/Browser/install.py`。支持 Apple 芯片及 Intel Mac，需要 Python 3.10+、venv 与 pip。
2. 准备 Mac 的实际 DNS 名、受信证书和独用的 HTTPS 端口。以下示例假设 Mac 已获授权使用 Tailscale、已配置 HTTPS 域名、ACL 允许指定设备访问，并且 TCP 8443 尚未被占用。先用 `tailscale serve status` 查看已有服务。替换示例名称为本机真实的 HTTPS 完整域名。

   ```sh
   companion="$HOME/.local/share/wickwatch-browser/1.6.0-0.13.0/bin/wickwatch-browser"
   "$companion" --host-origin https://studio.example-tailnet.ts.net:8443 --listen-port 6080
   ```

3. 在**同一台 Mac 的另一个终端**运行程序打印的前台 Serve 命令。按示例端口，命令为：

   ```sh
   tailscale serve --https=8443 http://127.0.0.1:6080
   ```

   命令按 Tailscale Serve **v1.90.4** 的前台语法编写。保留这两个终端。现有 Tailscale CLI 与 HTTPS 入口需要符合所在网络的管理策略。若端口被占用，请挑选一个未占用的专用端口，同时更新两条命令。[Tailscale Serve 官方说明](https://tailscale.com/kb/1242/tailscale-serve) · [前台 Serve 会话实现](https://github.com/tailscale/tailscale/blob/v1.90.4/cmd/tailscale/cli/serve_v2.go#L425-L454)
4. 在有权访问的手机或电脑打开 **`https://studio.example-tailnet.ts.net:8443/vnc.html`**，将域名替换为自己的。点 **Connect / 连接**，按 macOS 提示登录。手机浏览器可直接打开该 HTTPS 链接；`vnc://` 地址则交给 VNC 客户端。
5. 用完后先在 Serve 终端按 **Ctrl-C**，再在配套工具终端按 **Ctrl-C**。前台 Serve 退出会撤销此次会话的路由，保留其他服务已有的配置。使用上述私有 Serve 入口，不为桌面启用面向公网的 Funnel。

也可使用 Mac 上受管的私有 HTTPS/WSS 反向代理。准备独立 DNS 来源和受信证书，用现有 VPN/ACL 限定访问设备；将**完整根路径**和 WebSocket Upgrade 转发到回环地址（例如 `http://127.0.0.1:6080`），保留原 HTTP Host（含非默认端口）及浏览器 Origin。`--host-origin` 仅接受一个 HTTPS DNS 名和可选端口，不能同时传入远端主机；屏幕共享的目标固定为本机 `127.0.0.1:5900`（或 `--port` 指定的本机端口）。客户端无法通过转发头选择其他桌面。配套工具结束后会释放本次桥接监听。[Serve 对 Host 的处理](https://github.com/tailscale/tailscale/blob/v1.90.4/ipn/ipnlocal/serve.go#L788-L805)

## 本机控制端安装与连接

1. 在被控 Mac 上打开 **系统设置 → 通用 → 共享 → 屏幕共享**，允许需要使用的 macOS 账户访问。在 Wickwatch 的「连接」页选择控制端能到达的地址，例如 `vnc://studio.local` 对应主机名 `studio.local`。[Apple 屏幕共享指南](https://support.apple.com/zh-cn/guide/mac-help/mh11848/mac)
2. 在控制电脑（macOS 或 Linux）下载 Wickwatch 仓库源码，在仓库根目录打开终端。首次安装需要支持 `venv`、pip 和 HTTPS 的 Python 3.10 或更新版本。

   ```sh
   python3 Tools/Browser/install.py
   ```

3. 用目标 Mac 的主机名或可达 IP 替换下面的示例，启动控制端并保持终端打开。

   ```sh
   controller="$HOME/.local/share/wickwatch-browser/1.6.0-0.13.0/bin/wickwatch-browser"
   "$controller" studio.local
   ```

4. 在浏览器中点 **Connect / 连接**。按目标 Mac 的提示输入凭据；若共享策略要求同意，在 Mac 上批准连接。目标端提供兼容的 RFB 认证类型时，noVNC 支持 Apple Remote Desktop 认证。访问权限由 Mac 的账户、屏幕共享及设备管理配置决定。[noVNC 支持的功能](https://github.com/novnc/noVNC/tree/v1.6.0#features)
5. 使用查看器工具栏发送特殊按键、调整显示比例或断开。用完后在终端按 **Ctrl-C**，即可关闭监听端口和活动连接，再关闭浏览器标签页。

## 本机模式地址与隐私

命令会先检查目标屏幕共享 TCP 端口是否可达，再打开浏览器。终端会打印类似 `http://127.0.0.1:49172/vnc.html` 的 URL，端口由系统分配。请**在运行控制端的同一台电脑**上打开。加入 `--no-open` 可只打印 URL；`--port 5901` 指定不同的远端端口，`--listen-port 6080` 指定本机监听端口。支持 IPv4、IPv6 和带方括号的 IPv6 地址。

HTTP 与 WebSocket 仅监听 IPv4 回环地址。接收 `/websockify` 上的 WebSocket 连接前会校验 HTTP Host 和与本机页面完全一致的 Origin。目标在第一条浏览器连接前已由启动命令确定。桥接进程以当前用户身份前台运行，不添加登录项或常驻服务。命令行无需凭据，查看器在活动会话内存中处理登录信息。会话记录和自动重连关闭。请在可信的控制电脑上运行，本机其他进程也可以访问回环接口。

浏览器到桥接进程的通信留在本机。桥接到目标 Mac 使用屏幕共享协议和 TCP，应经可信局域网或私有 VPN 连接。Wickwatch 复制的 VNC 地址供兼容客户端使用。手机和其他电脑无法访问控制电脑的回环 URL；手机可使用上文的私有 HTTPS 主机模式，也可使用所在环境允许的 VNC 客户端。

## 兼容性与排查

- **Cannot reach Screen Sharing** 表示所选主机和端口未接受 TCP 连接。检查 Mac 上的局域网/VPN 地址和共享设置。若 Bonjour 名在其他子网无法解析，可使用 VPN 分配的可路由地址。
- **认证类型不支持或拒绝登录** 来自 RFB 协商结果或目标访问策略。若所需协议不在 noVNC 支持范围内，请使用 macOS 原生「屏幕共享」客户端，并保持已有认证和加密策略启用。
- 若 Mac 配置为按账户登录，浏览器却只询问单个密码，请先断开并核对目标服务。仅在查看器登录提示中输入凭据，避免将密码加入链接、终端命令或连接参数。
- 当前控制端使用 websockify 自带的纯 Python 传输路径。启动时上游库可能提示可选的 NumPy 加速未安装。Wickwatch.app 不需要新增依赖或监听端口。
- Linux 集成验证使用 Chromium 和回环模拟桌面，未使用 Mac 凭据。已验证浏览器实际显示像素、发送键鼠事件、来源与目标限制、正常退出和不可达提示。主机模式还使用独立 TLS 反向代理，在额外信任临时测试 CA 的隔离浏览器环境中验证 HTTPS/WSS 的像素显示和键鼠传输，以及拒绝不匹配的 Host、Origin、协议或端口。Tailscale 实际身份、手机浏览器、真实 Mac 账户登录与交互延迟仍需在使用设备上验证。

反向代理返回 **403** 时，核对浏览器地址、`--host-origin`、代理转发的 Host 与非默认端口，以及 WebSocket Origin。浏览器不信任该域名证书时，应先为私有 HTTPS 入口配置受信且与域名匹配的证书。

## 安装内容与测试

安装目录归当前用户所有，目标目录须尚不存在。安装程序校验 noVNC v1.6.0 对应提交 `a8dfd6a3ea3c74244f5ebdaa5a7f1023007a7820` 的源码归档 SHA-256，复制查看器资源和上游许可证，再由 pip 校验并安装来自 PyPI 的固定 websockify 0.13.0 wheel。固定 TCP 目标使用基础传输实现，无需可选插件或 NumPy 加速。安装后查看器资源全部从本机读取。可通过 `--destination 路径` 指定其他目录。先结束进程，再移除本次选择的专用安装目录即可卸载。[noVNC 源码及许可证](https://github.com/novnc/noVNC/tree/a8dfd6a3ea3c74244f5ebdaa5a7f1023007a7820) · [websockify 发行版](https://pypi.org/project/websockify/0.13.0/)

可在源码目录创建独立测试环境，安装 Python Playwright 和 Chromium，复跑模拟桌面集成测试。测试过程中仅使用回环套接字。

```sh
python3 -m venv .build/browser-tests
.build/browser-tests/bin/python -m pip install 'playwright==1.56.0'
.build/browser-tests/bin/python -m playwright install chromium
.build/browser-tests/bin/python Tools/Browser/tests/smoke.py "$controller"
```

可选的 HTTPS 测试还需要 Linux 上的 nginx、OpenSSL 与 NSS `certutil`。测试启动隔离代理，并仅将一天有效的测试 CA 导入临时浏览器目录。运行测试无需 tailnet、真实账户或在线 Mac。

```sh
.build/browser-tests/bin/python -B Tools/Browser/tests/host_https.py "$controller"
```
