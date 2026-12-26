# Wickwatch · 守芯

[简体中文](README.zh-CN.md) · [Download for macOS](https://github.com/spongege/wickwatch/releases/latest) · [Performance measurements](docs/performance.md)

Wickwatch is a small desktop lantern that keeps your Mac awake during a build, a coding agent’s turn, or a screen-sharing session. A lit lantern means the desktop app holds a macOS power assertion. Click it for controls, hover for quick actions, or drag it to another display.

<p align="center"><img src="docs/panel-en.png" width="412" alt="Wickwatch control panel during a timed session, with the remaining time and session controls"></p>

## Install

1. Download the ZIP and its matching `.sha256` file from the same release. Choose `arm64` for Apple silicon or `x86_64` for an Intel Mac. The app requires macOS 14 or later.
2. In the download directory, check the archive. For example, use `shasum -a 256 -c Wickwatch-0.3.2-macOS-arm64.zip.sha256` for the Apple silicon build.
3. Unzip, move **Wickwatch.app** to Applications and open it. The lantern and menu bar icon appear. Manual sessions and agent detection start off on first launch.

Release builds use an ad-hoc signature and do not have Apple notarization. macOS may ask you to authorize opening the downloaded app. [Apple’s guidance for downloaded apps](https://support.apple.com/en-us/102445)

## Choose a session

| When | Controls | What happens |
| --- | --- | --- |
| Stepping away from a build | **Session** → 25 min, 60 min, Custom (1–720 min), or Unlimited | Start immediately or after five minutes without keyboard or mouse input. Optionally keep the display on. Extend a running timed session by 15 minutes. |
| Waiting for a coding agent | **Agents** → CPU activity or Presence | Wickwatch follows the named agent and, in activity mode, its workers. Choose how long it stays awake after the last signal: 30 seconds, 90 seconds (default), 3 minutes, or 5 minutes. |
| Connecting from another device | **Connect** → Open Sharing settings | Enable Screen Sharing in macOS, choose who may connect, then copy a reachable address or show its QR code. |
| Working in a terminal | `--for`, `--run`, or `--wait-pid` | Create an independent assertion tied to a duration, a command, or an existing process. |

The Session page’s **Copy CLI example** menu supplies ready-to-edit examples for all three terminal modes. The panel shows the current reason for staying awake, the time remaining in a timed manual session, and the most recent completed watch. Click the desktop, switch apps, or press Esc to dismiss the panel. The session keeps running, and the panel remembers the selected page and text drafts when reopened.

### Quick actions

- Under **Shortcuts → Desktop lantern size**, choose 52, 68 (default), 83 (the original size), or 104 points. Changes apply immediately, keep an anchored edge in place, and preserve the size of the hover buttons. The selected size is saved on this Mac.
- Hover over the lantern to start or stop the selected manual session, toggle the last enabled agent mode, or open the panel. Under **Shortcuts**, place the toolbar below, to the left, or to the right of the lantern. It adjusts near display edges.
- Assign an action to any available screen corner. Dwell for half a second and leave before triggering again. Corners work on each display, skip drags and respect corners reserved by macOS. All four start disabled.
- In the panel, use **⌘1–⌘4** to select Session, Agents, Connect or Shortcuts, and **Esc** to close. Open Wickwatch again in Finder to recover the controls even when the desktop lantern is hidden. The interface follows the system’s English or Chinese language preference and Reduce Motion setting.

### Agent detection and preferences

- Built-in executable names are `claude`, `codex`, `gemini`, `cursor-agent`, `copilot`, `aider`, and `opencode`. Add comma-separated exact names on the Agents page and press **Save**. A GUI app with the same basename is distinguished from its CLI.
- Presence checks executable names. Activity samples your user’s PID, parent PID, executable name and cumulative CPU time about every three seconds. An increase of at least 0.05 CPU seconds in a process or its descendants is an activity signal. Very short-lived workers, network waits and scripts running under generic interpreters can be missed. Presence and the CLI cover those cases.
- Automatic watching pauses at 20% battery or below on battery power, or during serious thermal pressure, when protection is enabled (the default). Manual sessions remain independent. Closing the lid, explicit sleep, and restarting remain under macOS control.
- Wickwatch stores preferences locally in the `io.github.spongege.wickwatch` defaults domain, including the duration preset, display and idle options, agent mode and names, lantern placement, corner assignments and preferred sharing address. Existing preferences carry forward. An active manual timer does not resume after quitting.

### Screen sharing

Choose a Bonjour name, a LAN IP or a routable VPN address in **Connect**. The QR encodes exactly the copied `vnc://` URL. Refresh after a network change. Wickwatch keeps the previous selection when it is still available. If Bonjour resolution fails, try an IP from the list. Enter another Mac’s hostname or IP to launch Apple’s Screen Sharing client. Phones need a compatible VNC client. macOS manages authentication, keyboard input and screen contents.

## Terminal

All three commands work with the desktop app closed. Run them in the foreground. None changes the saved desktop session.

```sh
wick=/Applications/Wickwatch.app/Contents/MacOS/Wickwatch
"$wick" --for 25                  # bare numbers are minutes
"$wick" --for 90s                 # s, m and h suffixes; 1 second to 12 hours
"$wick" --for 2h --display        # also prevent idle display sleep
"$wick" --run swift test          # pass arguments, streams and the command's exit status
"$wick" --wait-pid 12345          # use the PID of an existing process
"$wick" --help
```

A timed assertion ends at its deadline or on Ctrl-C. A PID watch ends when its target exits. Ctrl-C stops the watcher and leaves the target running. Its exit code describes the watch itself. Choose `--run` when the command’s exit code matters.

## Build and verify

Use Xcode or Command Line Tools with Swift 6 and Python 3 on macOS. The app has no external package dependencies. SwiftUI and AppKit draw the lantern, menu item and icon. Packaging uses a 1,024-pixel export of the Swift artwork so the archive build needs no running GUI. Use `make refresh-artwork` after editing the icon. IOKit manages power assertions, and the PID watcher uses a kernel exit event.

```sh
make check                   # Swift tests, real power assertions and CLI integration
make archive verify-archive  # package, extract, verify signature, run CLI and GUI checks
open dist/Wickwatch.app
make benchmark               # release scanner workload and live desktop samples
```

`make ui-check` exercises the panel on a logged-in Mac and writes a native capture to `.build/panel.png`. `PERF_SECONDS=600 make benchmark` increases sampling time to ten minutes per scenario. Branch CI tests both architectures on native runners. Tag packaging uses one Mac to cross-build the two ZIPs and verify their signatures, versions and architecture slices. [Measurement method and results](docs/performance.md)

[Design study — try the proposed lamp and tab transitions offline](docs/design/README.md)
