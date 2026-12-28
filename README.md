# Wickwatch · 守芯

[简体中文](README.zh-CN.md) · [Download for macOS](https://github.com/spongege/wickwatch/releases/latest) · [Performance measurements](docs/performance.md) · [Detailed guide](docs/guide.md)

Wickwatch is a lightweight native macOS desktop lantern for staying awake during builds, AI coding agent sessions, and remote screen sharing — now with **physical display disconnection (virtual HiDPI privacy screen)**, **live duration switching while lit**, **zero-polling smart triggers**, and **live system sleep-blocker inspection**. A lit lantern means the app holds a macOS power assertion; an indigo crescent means physical displays are soft-disconnected behind a virtual screen.

<p align="center"><img src="docs/panel-en.png" width="436" alt="Wickwatch showing the One Piece theme on a Mac"></p>

## Themes in v0.7.0

Open **Settings → Interface theme** (⌘5) to change the panel, desktop lantern, menu bar icon and built-in browser remote together. You can also right-click the desktop lantern or menu bar icon and choose **Interface theme**; a checkmark identifies the current theme. **Classic** keeps the copper lantern. **One Piece** pairs a straw hat and red ribbon with sea charts and brass. **Naruto** uses a Leaf emblem, charcoal ink and vermilion. Themes remember your selection across launches and work with Light, Dark or Follow System.

## Features

- **Built-in Direct Browser Remote (`Connect` tab — iPhone Safari ready)**: Toggle **Direct browser remote** ON and scan the inline QR code with your iPhone Camera (or open `http://<LAN-IP>:8765` and enter the 6-digit PIN) — no app install, no TLS certificate setup, no Python bridge. Features mobile Touchpad & Direct-tap modes, English/IME typing, modifier bar, display switcher, quality presets, and remote Privacy Blackout toggle. Zero background listeners when off; lazy screen capture starts only when a client connects.
- **Borderless floating panel & custom lantern appearance**: Removed standard macOS traffic-light title bar chrome for a sleek floating rounded panel; shrunk **Compact** lantern preset to **40 pt** with a continuous **28–120 pt** custom size slider and **20%–100%** live opacity slider.
- **Live duration switching while lit**: Default presets are **30m · 60m · 120m · ∞ · Custom (1–720 min)**. Re-select any preset or adjust custom minutes **while the lantern is already lit** — the deadline updates immediately without extinguishing the lamp or dropping the macOS power assertion. Extend finite sessions by **+15m** or **+30m**.
- **Physical display disconnect & virtual HiDPI privacy screen (`Display` tab)**: Spawns a GPU-rendered HiDPI virtual desktop (`Match Main`, `1080p HiDPI`, `1440p HiDPI`, or `1440×900`) and soft-disconnects physical display(s) into genuine standby so remote Screen Sharing and GUI tasks keep rendering privately while nobody near your Mac can peek. Includes multi-monitor per-display disconnect (e.g. turn off MacBook built-in display while using an external monitor with lid open), standalone virtual display, instant display sleep, and multi-layer recovery (**press the Touch ID / power key**, `⌃⌥⌘D` global hotkey, automatic restore on session end / wake / quit / `SIGTERM`, crash recovery on next launch, and `Wickwatch --restore-displays` over SSH).
- **Zero-polling smart triggers (`Smart` tab)**: Automatically stay awake while selected macOS apps run (Xcode, Docker, OBS, Cursor, etc. via `NSWorkspace` events) or while plugged into AC power (via IOKit power-source callbacks), and optionally end manual sessions on unplug — **zero background polling timers**.
- **Live telemetry & system sleep-blocker audit**: See battery %, AC/battery state, thermal status, active display count, today’s watch summary, live Screen Sharing `:5900` readiness, and an on-demand **System sleep blockers** inspector (`IOPMCopyAssertionsByProcess`) showing every process currently preventing macOS sleep.
- **Ultra-lightweight footprint**: ~17.4 MiB idle physical memory and <0.03% of one CPU core with zero idle child processes or listeners.

## Install

1. Download a macOS app ZIP and its matching `.sha256` file from the same release. Choose `arm64` for Apple silicon or `x86_64` for an Intel Mac. Requires macOS 14 or later.
2. Verify the archive in your download directory: `shasum -a 256 -c Wickwatch-0.7.0-macOS-arm64.zip.sha256`.
3. Unzip, move **Wickwatch.app** to **Applications**, and open it. The desktop lantern and menu bar icon appear. Manual sessions and automatic detection start off on first launch.

Release builds use an ad-hoc signature and do not have Apple notarization. macOS may ask you to authorize opening the downloaded app. [Apple’s guidance for downloaded apps](https://support.apple.com/en-us/102445)

## Choose a workflow

| When | Controls | What happens |
| --- | --- | --- |
| Stepping away from a build | **Session** → 30m, 60m, 120m, ∞, or Custom (1–720 min) | Start immediately or after 1–15 minutes without input. **Tap any duration while lit to switch live without stopping.** Extend by **+15m** or **+30m**. |
| Hiding your screen during remote work | **Display** → Disconnect physical display | Creates a HiDPI virtual display and soft-disconnects physical panel(s). Press **⌃⌥⌘D**, end the session, quit Wickwatch, or run `--restore-displays` to reconnect. |
| Working on an external monitor with lid open | **Display** → Per-display switch | Soft-disconnect the built-in display while keeping the external monitor, keyboard, and trackpad active. |
| Waiting for a coding agent or app | **Smart** → Agent detection & Smart triggers | Follow built-in/custom CLI agents (`CPU activity` or `Presence`), auto-wake while chosen macOS apps run, or stay awake on AC power. |
| Connecting from another device | **Connect** → Live `:5900` status & sharing addresses | Check Screen Sharing readiness immediately, copy a `vnc://` address or QR code, or copy the optional browser controller setup command. |
| Working in a terminal | `--for`, `--run`, `--wait-pid`, `--restore-displays` | Create standalone assertions for a duration, command, or PID, or restore displays over SSH. |

Left-click either the desktop lantern or menu bar icon to toggle the same control panel. Right-click (or Control-click) either icon for the native context menu with live per-second countdown, **Switch duration** quick submenu, **+15m / +30m** extend, **Disconnect / Restore physical display**, and **Sleep displays now**. Click the desktop, switch apps, or press **Esc** to dismiss the panel while keeping sessions active.

### Quick actions & customization

- **Hover toolbar**: Hover over the lantern for 4 instant actions — toggle manual session, toggle physical display disconnect, toggle agent watch, or open controls. Place it below, left, or right under **Settings**.
- **Lantern sizing & edge tucking**: Choose 52, 68 (default), 83, or 104 points. Enable **Tuck the lantern at screen edges** to dock against an outer left or right edge as a compact tab; hover to reveal.
- **Menu bar indicators**: Active unlimited manual sessions always display **♾️** on both icons. Enable **Settings → Show remaining time in menu bar** for a compact minute-aligned countdown (e.g. `29m`, `1h58`) with zero 1-second background polling. Active display blackout displays **◐** in the menu bar and an indigo crescent on the lantern.
- **Keyboard & hot corners**: Use **⌘1–⌘5** inside the panel to switch between Session, Display, Smart, Connect, and Settings. Configure global shortcuts for manual session (default **⌃⌥⌘K**), physical display disconnect (default **⌃⌥⌘D**), agent watch, and controls, plus half-second hot corners on any display.
- **General settings**: Choose system/light/dark appearance (instant), system/English/Simplified Chinese (on relaunch), native macOS Login Items integration, and manual or opt-in daily GitHub release checks.

### Screen sharing & optional browser controller

Select a Bonjour name, LAN IP, or routable VPN address in **Connect**. The header badge probes loopback port `5900` on demand so you know immediately whether macOS Screen Sharing is listening. Copy the `vnc://` URL or show its QR code for native macOS Screen Sharing or compatible VNC clients.

For browser control, download **Wickwatch-0.7.0-Browser.zip** and its `.sha256` on the **controlling Mac or Linux computer**, verify and unzip it, then run the command copied from **Connect → Copy browser setup command**:

```sh
python3 Tools/Browser/install.py --connect 'studio.local'
```

For phone browsers behind an owner-configured private HTTPS endpoint, see [Browser controller instructions and tested scope](docs/remote/browser.md).

## Terminal

All commands work with the desktop app closed and do not alter saved desktop session settings:

```sh
wick=/Applications/Wickwatch.app/Contents/MacOS/Wickwatch
"$wick" --for 30                  # bare numbers are minutes
"$wick" --for 90s                 # s, m and h suffixes; 1 second to 12 hours
"$wick" --for 2h --display        # also prevent idle display sleep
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
