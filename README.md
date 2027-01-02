# Wickwatch · 守芯

[简体中文](README.zh-CN.md) · [Download for macOS](https://github.com/spongege/wickwatch/releases/latest) · [Performance measurements](docs/performance.md) · [Detailed guide](docs/guide.md) · [0.9.1 release notes](docs/releases/v0.9.1.md)

Wickwatch is a native macOS app that keeps your Mac awake while a build, a coding agent or a remote session is running. Start a timed session from the desktop lantern or menu bar, or let an app or AC power keep watch. For remote work, Wickwatch can move the desktop to a virtual HiDPI display and disconnect the physical screens.

<p align="center"><img src="https://github.com/spongege/wickwatch/releases/download/v0.9.1/panel-en.png" width="436" alt="Wickwatch 0.9.1 Session panel on macOS in English with the Bleach theme"></p>

## Themes

Choose **Settings → Interface theme** (⌘5), or right-click either icon and open **Interface theme**. The six choices, in order, are **Default**, **SpongeBob**, **Attack on Titan**, **One Piece**, **Naruto** and **Bleach**.

SpongeBob pairs a yellow face and red tie with a turquoise undersea backdrop. Bleach features a bone-white Hollow mask with ink-black and vermilion accents. The other emblems are the copper lantern, the Survey Corps’ Wings of Freedom, the red-banded straw hat and the Leaf emblem. Your choice applies to the panel, desktop lantern, menu bar, disconnect countdown and built-in browser viewer in light and dark appearance.

## Features

- **Copy your watch to Terminal.** Beside the duration controls, the panel shows a short command such as `Wickwatch --for 30m --display` for the selected or running manual watch. **Copy command** includes the executable path of the installed app. The **…** menu holds the fixed examples. In **Set end time…**, you can copy the previewed local deadline before starting the watch.
- **7-day watch history.** Open **Session → 7-day watch history** for start and end times, durations and the watch in progress. Overnight watches split at local midnight. Time asleep is excluded. This Mac records desktop watches from the upgrade onward. Standalone terminal runs create no entries.
- **Built-in Direct Browser Remote (`Connect` tab — iPhone Safari ready)**: Toggle **Direct browser remote** ON and scan the inline QR code with your iPhone Camera (or open `http://<LAN-IP>:8765` and enter the 6-digit PIN) — no app install, no TLS certificate setup, no Python bridge. Features mobile Touchpad & Direct-tap modes, English/IME typing, modifier bar, display switcher, quality presets, and remote Privacy Blackout toggle. Zero background listeners when off; lazy screen capture starts only when a client connects.
- **Borderless floating panel & custom lantern appearance**: Removed standard macOS traffic-light title bar chrome for a sleek floating rounded panel; shrunk **Compact** lantern preset to **40 pt** with a continuous **28–120 pt** custom size slider and **20%–100%** live opacity slider.
- **Live duration switching while lit**: Default presets are **30m · 60m · 120m · ∞ · Custom (1–720 min)**. Re-select any preset or adjust custom minutes **while the lantern is already lit** — the deadline updates immediately without extinguishing the lamp or dropping the macOS power assertion. Extend finite sessions by **+15m** or **+30m**.
- **Physical display privacy.** Wickwatch shows a five-second countdown before disconnecting one or all physical displays. Press any key on the Mac or click **Cancel** to keep the screens connected. For a private remote desktop, the app brings a HiDPI virtual display online before disconnecting physical screens. To restore them with the default settings, lock macOS with **Control–Command–Q** or **Apple menu → Lock Screen**. A Touch ID key that locks the Mac works too. macOS stays locked until you authenticate. For remote work you can choose Match main, 1080p, 1440p or 1440 × 900. Wickwatch also offers a standalone virtual desktop and optional recovery on wake or when the watch ends.
- **Zero-polling smart triggers (`Smart` tab)**: Automatically stay awake while selected macOS apps run (Xcode, Docker, OBS, Cursor, etc. via `NSWorkspace` events) or while plugged into AC power (via IOKit power-source callbacks), and optionally end manual sessions on unplug — **zero background polling timers**.
- **Live telemetry & system sleep-blocker audit**: See battery %, AC/battery state, thermal status, active display count, live Screen Sharing `:5900` readiness, and an on-demand **System sleep blockers** inspector (`IOPMCopyAssertionsByProcess`) showing every process currently preventing macOS sleep.
- **Option-click either icon** to start or end the manual session using your selected preset. Click the panel’s status heading to see every current reason Wickwatch is holding a power assertion and which automatic rules would still apply after you end the manual session.

## Install

1. Download a macOS app ZIP and its matching `.sha256` file from the same release. Choose `arm64` for Apple silicon or `x86_64` for an Intel Mac. Requires macOS 14 or later.
2. In your download directory, verify the archive with `shasum -a 256 -c Wickwatch-0.9.1-macOS-arm64.zip.sha256`.
3. Unzip, move **Wickwatch.app** to **Applications**, and open it. The desktop lantern and menu bar icon appear. Manual sessions and automatic detection start off on first launch.

Release builds use an ad-hoc signature and do not have Apple notarization. macOS may ask you to authorize opening the downloaded app. [Apple’s guidance for downloaded apps](https://support.apple.com/en-us/102445)

## Choose a workflow

| When | Controls | What happens |
| --- | --- | --- |
| Stepping away from a build | **Session** → 30m, 60m, 120m, ∞, or Custom (1–720 min) | Start immediately or after 1–15 minutes without input. **Tap any duration while lit to switch live without stopping.** Extend by **+15m** or **+30m**. |
| Working to a deadline | **Session → Set end time…** | Preview the local date and time. A time that has passed today rolls forward to tomorrow. Copy the dated command or start the watch here. |
| Presenting or running a background job | **Session → Present for 1 hour** or **Background task for 2 hours** | Presentation keeps the display on and hides the lantern. The background scene allows display sleep. Your usual preferences return when the scene ends. |
| Taking a break from automatic watch | **Session → Automatic watch → Pause for…** | Pause for 15 minutes, 1 hour or 2 hours. Manual sessions continue. Select **Resume now** to end the pause early. |
| Following an app just once | **Session → Follow an app this time…** | Pick a running app. Its watch ends when that instance quits or when you choose **Stop following**. |
| Extending a session from a notification | **Session → Remind me 5 minutes before the end** | Allow macOS notifications. Wickwatch can schedule a reminder when a finite manual session has more than five minutes left. Choose **Extend 15 minutes** in the notification. |
| Hiding the screen during remote work | **Display → Disconnect physical display** | After the countdown, the virtual desktop stays available remotely. Lock macOS, choose **Restore physical display**, or run `--restore-displays` to reconnect. |
| Working on an external monitor with lid open | **Display** → Per-display switch | Soft-disconnect the built-in display while keeping the external monitor, keyboard, and trackpad active. |
| Waiting for a coding agent or app | **Smart** → Agent detection & Smart triggers | Follow built-in/custom CLI agents (`CPU activity` or `Presence`), auto-wake while chosen macOS apps run, or stay awake on AC power. |
| Connecting from another device | **Connect** → Live `:5900` status & sharing addresses | Check Screen Sharing readiness immediately, copy a `vnc://` address or QR code, or copy the optional browser controller setup command. |
| Working in a terminal | `--for`, `--until`, `--run`, `--wait-pid`, `--restore-displays` | Stay awake for a duration, until a deadline, or while a command or PID runs. You can also restore displays over SSH. |

Click either icon to toggle the panel. Right-click or Control-click for a countdown, duration presets, extensions and display controls. In **Set end time…**, type a local time such as `1537` or `15:37` and press Return. **Watch options** contains the scenes, a one-hour pause or immediate resume, the one-time app picker and **Why is my Mac awake?** Press **Esc** or click outside to dismiss the panel.

### Quick actions & customization

- **Hover toolbar**: Hover over the lantern for 4 instant actions — toggle manual session, toggle physical display disconnect, toggle agent watch, or open controls. Place it below, left, or right under **Settings**.
- **Lantern sizing and edge tucking.** Choose 40 (default), 64, 83 or 104 points. Enable **Tuck the lantern at screen edges** to dock it against an outer left or right edge. Hover over the tab to reveal it.
- **Menu bar indicators**: Active unlimited manual sessions always display **♾️** on both icons. Enable **Settings → Show remaining time in menu bar** for a compact minute-aligned countdown (e.g. `29m`, `1h58`) with zero 1-second background polling. Active display blackout displays **◐** in the menu bar and an indigo crescent on the lantern.
- **Keyboard and hot corners.** Use **⌘1–⌘5** inside the panel to switch tabs. The default global shortcut for a manual session is **⌃⌥⌘K**. Physical display disconnect has no default binding. Assign one in **Settings → Global shortcuts** if desired. Previously saved shortcuts are preserved. All four actions can also use a hot corner.
- **General settings**: Choose system/light/dark appearance (instant), system/English/Simplified Chinese (on relaunch), native macOS Login Items integration, and manual or opt-in daily GitHub release checks.

### Screen sharing & optional browser controller

Select a Bonjour name, LAN IP, or routable VPN address in **Connect**. The header badge probes loopback port `5900` on demand so you know immediately whether macOS Screen Sharing is listening. Copy the `vnc://` URL or show its QR code for native macOS Screen Sharing or compatible VNC clients.

For browser control, download **Wickwatch-0.9.1-Browser.zip** and its `.sha256` on the **controlling Mac or Linux computer**, verify and unzip it, then run the command copied from **Connect → Copy browser setup command**.

```sh
python3 Tools/Browser/install.py --connect 'studio.local'
```

For phone browsers behind an owner-configured private HTTPS endpoint, see [Browser controller instructions and tested scope](docs/remote/browser.md).

## Terminal

Terminal watches run independently of the desktop app and its saved session settings, even when the app is closed. A command copied from **Set end time…** normally uses `--until HH:MM --on YYYY-MM-DD` to keep the date you previewed. When typing your own command, use `--tomorrow` to choose tomorrow relative to when you run it.

```sh
wick=/Applications/Wickwatch.app/Contents/MacOS/Wickwatch
"$wick" --for 30                  # bare numbers are minutes
"$wick" --for 90s                 # s, m and h suffixes; 1 second to 12 hours
"$wick" --for 2h --display        # also prevent idle display sleep
"$wick" --for unlimited           # stay awake until you press Control-C
"$wick" --until 15:37             # next local occurrence of 15:37
"$wick" --until 09:30 --tomorrow  # 09:30 tomorrow in local time
"$wick" --run swift test          # pass arguments, streams and the command's exit status
"$wick" --wait-pid 12345          # stay awake until an existing PID exits
"$wick" --restore-displays        # reconnect soft-disconnected displays (e.g. over SSH)
"$wick" --help
```

## Build and verify

Requires macOS 14+, Xcode or Command Line Tools with Swift 6, and Python 3. Zero external Swift package dependencies.

```sh
make check                   # Swift tests, real power assertions and CLI integration
make archive verify-archive  # package, extract, verify signature, run CLI and GUI checks
open dist/Wickwatch.app
make benchmark               # release scanner workload and live desktop samples
```

[Detailed user guide](docs/guide.md) · [Performance measurements](docs/performance.md) · [Interaction design study](docs/design/README.md)
