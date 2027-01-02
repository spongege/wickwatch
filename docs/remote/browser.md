# Control a Mac in a browser

Download `Wickwatch-0.9.0-Browser.zip` and its checksum from the same release. After verifying and unzipping on the controlling computer, open a terminal **in the extracted directory that contains Tools/**. Wickwatch’s Connect page can copy a command with the selected host already filled in. The command installs the viewer on first use and starts the existing installation on later runs.

```sh
python3 Tools/Browser/install.py --connect studio.local
```


[简体中文](browser.zh-CN.md) · [Desktop app guide](https://github.com/spongege/wickwatch/blob/v0.9.0/docs/guide.md)

Run the optional controller on the computer **you will sit at**. Its browser displays the remote Mac and sends mouse and keyboard input. The remote Mac uses its existing macOS Screen Sharing service. The controller connects to one fixed hostname or IP on your LAN or an existing private VPN. The desktop app and its wake sessions can run independently of this tool.

## Open a private HTTPS link from a phone or another browser

Run the browser companion **on the Mac being shared** to give a browser on an authorized private network a directly usable HTTPS URL. Python and the viewer install only on that Mac. The phone or computer must already have a permitted private route to it, such as membership in the same managed tailnet.

1. Enable Screen Sharing for the intended macOS user. Install the companion from the extracted release on this Mac with `python3 Tools/Browser/install.py` (Apple silicon and Intel macOS, Python 3.10+ with venv/pip).
2. Use your own Mac’s DNS name, trusted certificate and a dedicated HTTPS port. The following example assumes an already-authorized Tailscale installation, an enabled HTTPS name, an ACL permitting the intended devices, and an unused TCP port 8443. Run `tailscale serve status` to check existing routes. Replace the example name with the Mac’s fully qualified HTTPS name.

   ```sh
   companion="$HOME/.local/share/wickwatch-browser/1.6.0-0.13.0/bin/wickwatch-browser"
   "$companion" --host-origin https://studio.example-tailnet.ts.net:8443 --listen-port 6080
   ```

3. In a second terminal **on the Mac**, run the foreground Serve command printed by the companion. With the example ports it is:

   ```sh
   tailscale serve --https=8443 http://127.0.0.1:6080
   ```

   These foreground commands match Tailscale Serve **v1.90.4** syntax. Keep both terminals open. The Tailscale CLI and the HTTPS endpoint must already be permitted by your administrator. If the port is in use, select a dedicated unused port and change it in both commands. [Tailscale Serve documentation](https://tailscale.com/kb/1242/tailscale-serve) · [Foreground Serve session handling](https://github.com/tailscale/tailscale/blob/v1.90.4/cmd/tailscale/cli/serve_v2.go#L425-L454)
4. On the authorized phone or computer, open **`https://studio.example-tailnet.ts.net:8443/vnc.html`** with your Mac’s actual name. Press **Connect**, then provide the credentials requested by macOS. A phone browser can open this URL directly. A `vnc://` address opens a native VNC client instead.
5. To stop, press **Ctrl-C** in the Serve terminal, then in the companion terminal. Foreground Serve removes its session-specific route on exit. Keep unrelated Serve configurations in place. Use the private Serve command above; do not enable public Funnel for this desktop.

An existing internally managed HTTPS/WSS reverse proxy on the Mac can replace Serve. Configure a dedicated private DNS origin with a trusted certificate, require the intended VPN/ACL access, and forward **the entire root path** and WebSocket Upgrade to the loopback listener (e.g. `http://127.0.0.1:6080`). Preserve the original HTTP Host including nondefault ports and the browser’s Origin. `--host-origin` accepts exactly one HTTPS DNS name and optional port; the command rejects an accompanying remote target and always connects to this Mac’s `127.0.0.1:5900` (or `--port` on loopback). Forwarded Host and Origin headers cannot select the desktop. With the companion stopped, no new standalone listener remains. [How Serve preserves Host](https://github.com/tailscale/tailscale/blob/v1.90.4/ipn/ipnlocal/serve.go#L788-L805)

## Local controller setup

1. On the Mac you control, open **System Settings → General → Sharing → Screen Sharing**. Enable access for the intended macOS user. In Wickwatch’s **Connect** page, pick an address that the controller computer can reach. For example, `vnc://studio.local` corresponds to the host `studio.local`. [Apple’s Screen Sharing guide](https://support.apple.com/guide/mac-help/mh11848/mac)
2. On the controller computer (macOS or Linux), download the Wickwatch repository source and open a terminal in its root directory. Use a supported Python 3.10+ installation with `venv`, pip and HTTPS access for the one-time installation.

   ```sh
   python3 Tools/Browser/install.py
   ```

3. Launch the installed command, replacing the hostname with your Mac’s name or reachable address. Keep this terminal open.

   ```sh
   controller="$HOME/.local/share/wickwatch-browser/1.6.0-0.13.0/bin/wickwatch-browser"
   "$controller" studio.local
   ```

4. Click **Connect** in the browser. Enter the credentials requested by the remote Mac and approve the connection there if its sharing policy requires it. noVNC supports Apple Remote Desktop authentication when the Mac offers a compatible RFB security type. Access remains subject to the Mac’s account, Screen Sharing and management settings. [noVNC features](https://github.com/novnc/noVNC/tree/v1.6.0#features)
5. Use the viewer’s controls to send special keys, resize the desktop view, or disconnect. Press **Ctrl-C** in the controller’s terminal to close the listener and active sessions. Close the browser tab when finished.

## Local addresses and privacy

The command checks that the Screen Sharing TCP port is reachable before opening a browser. It prints a URL such as `http://127.0.0.1:49172/vnc.html` with a port chosen by the operating system. Open that URL **on the same controller computer**. To print the URL without launching the default browser, add `--no-open`. To set a different remote service port, use `--port 5901`. To request a specific local port, use `--listen-port 6080`. Ordinary IPv4 and IPv6 addresses, including bracketed IPv6 literals, are accepted.

The HTTP and WebSocket listener binds only to IPv4 loopback. It checks the HTTP Host and the browser’s exact local Origin before accepting a WebSocket on `/websockify`. The command line fixes the target before the first viewer connection. The bridge runs as your user, without a login item or background service, and receives no credentials from the command line. The upstream viewer holds credentials in memory for the live session. Session recording and automatic reconnect are off. A trusted controller computer is required. Its other local processes share access to its loopback interface.

The browser-to-bridge hop is local. The Mac connection uses the Screen Sharing protocol over TCP; use a trusted LAN or your private VPN for this hop. The link copied from Wickwatch is a VNC address for compatible clients. Phones and other computers cannot visit the controller’s loopback URL. For a phone, use the separate private HTTPS host mode above, or a VNC client approved for your environment.

## Compatibility and troubleshooting

- **Cannot reach Screen Sharing** means the selected host/port did not accept a TCP connection. On the Mac, check its current LAN/VPN address and Sharing settings. If a Bonjour name fails outside the local subnet, try its routable VPN address.
- **Unsupported security types or login rejected** comes from the RFB negotiation or the target’s access policy. Use macOS’s native Screen Sharing client if the required protocol is unavailable in noVNC. Keep the Mac’s existing authentication and encryption policy enabled.
- If the browser shows a password-only prompt on a Mac configured for named user access, disconnect and check that you selected the correct service. Enter credentials only in the viewer’s prompt. Avoid placing passwords in links, shell commands or connection parameters.
- The controller currently uses websockify’s built-in pure-Python transport. Its upstream startup notice about optional NumPy acceleration is expected. No dependency or listener is added to Wickwatch.app.
- The Linux integration check used Chromium, an isolated synthetic framebuffer and no Mac credentials. It verified actual rendered pixels, mouse/keyboard delivery, origin and target restrictions, graceful shutdown and an unreachable target. The host-mode test also used a private TLS-terminating reverse proxy and an isolated Chromium profile which trusted its temporary CA. It verified actual HTTPS/WSS framebuffer display, pointer/keyboard transport and rejection of the wrong Host, Origin, scheme and port. Tailscale authentication, phone browsers, real Mac login and interactive latency need validation on your devices.

A proxy returning **403** usually indicates that the original Host/port or WebSocket Origin did not match the configured origin. Compare the browser address, `--host-origin` and reverse proxy configuration. If the browser does not trust the endpoint certificate, configure a properly trusted certificate on the private HTTPS endpoint before connecting.

## Installation contents and verification

The installation is private to the chosen directory and accepts no pre-existing destination. The installer checks the SHA-256 of the noVNC v1.6.0 source archive at commit `a8dfd6a3ea3c74244f5ebdaa5a7f1023007a7820`, copies the public viewer and upstream license notices, and installs the pinned websockify 0.13.0 wheel from PyPI with pip hash verification. It uses the fixed TCP target transport without optional plugins or NumPy acceleration. All viewer assets load locally after installation. To use a different directory, pass `--destination PATH` to the installer. After stopping the command, removing that specific directory uninstalls the controller. [noVNC source and licenses](https://github.com/novnc/noVNC/tree/a8dfd6a3ea3c74244f5ebdaa5a7f1023007a7820) · [websockify release](https://pypi.org/project/websockify/0.13.0/)

To repeat the synthetic integration check, use a separate test environment in the source checkout with Python Playwright and its Chromium installation. Only loopback sockets are used by the test.

```sh
python3 -m venv .build/browser-tests
.build/browser-tests/bin/python -m pip install 'playwright==1.56.0'
.build/browser-tests/bin/python -m playwright install chromium
.build/browser-tests/bin/python Tools/Browser/tests/smoke.py "$controller"
```

The optional HTTPS fixture also needs nginx, OpenSSL and NSS `certutil` on Linux. It runs an isolated proxy and imports a one-day test CA into a temporary browser home only. A private tailnet, an account or a running Mac is not required for this test.

```sh
.build/browser-tests/bin/python -B Tools/Browser/tests/host_https.py "$controller"
```
