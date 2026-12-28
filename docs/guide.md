# Wickwatch user guide

[简体中文](guide.zh-CN.md) · [Project overview](../README.md) · [Downloads](https://github.com/spongege/wickwatch/releases/latest)

This guide covers **v0.7.0**. Use **Session** for timed or unlimited holds (including live duration switching while lit), **Display** for physical display disconnection and virtual HiDPI screens, **Smart** for coding agents and zero-polling triggers, **Connect** for built-in direct iPhone/browser remote access and native VNC, and **Settings** for custom lantern size/opacity, shortcuts, menu bar countdown, and general preferences.

## 1. Install, update and reopen

1. Check **Apple menu → About This Mac**: download `arm64` for Apple silicon or `x86_64` for Intel (both require macOS 14 or later), along with the matching `.sha256` file from the same release.
2. Verify the download before unzipping:
   ```sh
   shasum -a 256 -c Wickwatch-0.7.0-macOS-arm64.zip.sha256
   # Verify signature structure after installing
   codesign --verify --strict /Applications/Wickwatch.app
   ```
3. Move **Wickwatch.app** to **Applications** and open it. First launch starts resting with a **30-minute** default preset and automatic detection off.
4. Before updating, restore any disconnected physical displays and choose **Quit Wickwatch** from the context menu, then replace the app in Applications. Saved preferences carry forward (the legacy 25-minute default maps to 30 minutes; custom minutes stay intact).
5. If the lantern is hidden, reopen Wickwatch from Applications to bring the panel forward.

Release builds use ad-hoc signing without Apple notarization. Authorize first launch in **System Settings → Privacy & Security** if prompted. [Apple’s guidance for downloaded apps](https://support.apple.com/en-us/102445)

## 2. Lantern states, telemetry and context menu

Left-click either the desktop lantern or menu bar icon to **toggle the same panel** (open if closed, close if open, across both icons). Right-click or Control-click either icon for the native context menu.

| State | Meaning | Actions |
| --- | --- | --- |
| **Lamp is resting** | The desktop app holds no power assertion. | Click **Light the lantern** or pick a preset under **Start for duration** in the context menu. |
| **Manual session · 29:59 left** | A finite manual session is running (`h:mm:ss` at 1 hour or more). | Live per-second countdown while menu is open; switch duration live via **Switch duration**, or extend by **15 / 30 minutes**. |
| **Manual session · Unlimited** & **♾️** | An active unlimited manual session is running; both icons display `♾️`. | Switch to a finite duration live or end the session. |
| **Manual session · Waiting for idle** | Armed to begin after continuous input inactivity. | Switch target duration or cancel the pending session. |
| **On agent watch / Winding down** | A watched coding agent signaled or is in its grace interval. | Inspect active agents on the **Smart** page. |
| **Smart trigger active** | A watched macOS app is running or AC power trigger is active. | Header shows trigger source (e.g., `Xcode · AC power`). |
| **Screen off (Indigo crescent / ◐)** | Physical display(s) are soft-disconnected behind a virtual HiDPI screen. | Press **⌃⌥⌘D**, choose **Restore physical display**, click footer **Restore screen**, or run `--restore-displays`. |

While open, the hero header displays live **battery %, power source, thermal state, active display count**, and a thin remaining-time progress bar for timed sessions. Closing the panel releases the SwiftUI tree with zero background polling.

## 3. Manual sessions & live duration switching

1. Under **Session**, pick from five presets: **30m (default)**, **60m**, **120m**, **Unlimited (∞)**, and **Custom (1–720 min)**.
2. **Switch duration while lit (no need to stop first)**: Duration chips and custom controls remain **enabled during active or armed manual sessions**.
   - Tapping `30m`, `60m`, `120m`, or `∞` immediately reschedules the running session from `now` without releasing the macOS IOKit power assertion; `♾️` and countdowns update seamlessly.
   - For **Custom**, stepping the value, pressing Return, or clicking **Apply** immediately updates the live deadline.
   - The right-click **Switch duration** submenu supports the same instant live switch.
3. Extend running finite sessions by **+15m** or **+30m**.
4. **Keep the display on** selects between `PreventUserIdleDisplaySleep` and `PreventUserIdleSystemSleep`.
5. **Start when idle** delays countdown start until 1, 2, 4, 5 (default), 10, or 15 minutes pass without keyboard/mouse input.
6. **Today’s summary & System sleep blockers**: View today’s accumulated watch minutes and session count, or expand **System sleep blockers** to query `IOPMCopyAssertionsByProcess` on demand (zero subprocesses, zero background polling) and inspect every process currently preventing macOS sleep.

## 4. Display control & physical display disconnect (**Display** tab)

### 4.1 Privacy blackout (disconnect physical display + virtual screen)

When stepping away or controlling your Mac remotely, click **Disconnect physical display** to put physical panel(s) into genuine dark standby while keeping a GPU-rendered HiDPI desktop alive for Screen Sharing and GUI tasks:

1. **Safety gate**: Wickwatch creates a `CGVirtualDisplay` (`Wickwatch Virtual Display`) and verifies WindowServer activates it before touching any physical screen. If the virtual screen fails to come online, physical displays remain untouched.
2. **Session-scoped soft disconnect & brightness restore**: Saves each physical display’s hardware brightness, applies `.forSession` soft-disconnection (plus backlight dimming where supported), and persists recovery state locally.
3. **Virtual resolution presets**: **Match main display** (default), **1920 × 1080 HiDPI (16:9)**, **2560 × 1440 HiDPI (16:9)**, or **1440 × 900 HiDPI (16:10)**.
4. **Six-layer recovery**:
   - **Press Touch ID / power key** (default on): Pressing the MacBook’s top-right Touch ID key triggers macOS’s lock notification; Wickwatch immediately reconnects physical displays and restores brightness onto the lock screen so you can unlock with Touch ID right away. Disable under **Display** if you want locked remote sessions to stay dark.
   - **Global shortcut**: Default **⌃⌥⌘D** (customizable under **Settings → Global shortcuts**), works blindly while the screen is off with zero Accessibility or Input Monitoring permissions.
   - **Auto-restore when session ends** (default on): Automatically reconnects physical displays and restores brightness when your timed session finishes.
   - **Auto-restore on system wake** (default on): Reconnects displays on wake (disable for headless remote hosts).
   - **Quit, signal & crash recovery**: `applicationWillTerminate` and `SIGTERM`/`SIGINT` handlers synchronously restore displays; relaunching after an abrupt kill automatically recovers persisted display IDs.
   - **SSH / CLI recovery**: Run `/Applications/Wickwatch.app/Contents/MacOS/Wickwatch --restore-displays` from any terminal or SSH session.

> **Hardware note**: Base **Apple M3** hardware (not M3 Pro / Max / Ultra) has known built-in display reconnect caveats on some firmware builds; Wickwatch detects it and displays an advisory.

### 4.2 Per-display toggle, standalone virtual screen & instant display sleep

- **Per-display switch**: Whenever ≥2 active displays are present (e.g., MacBook + external monitor), soft-disconnect any individual physical display (such as turning off the built-in laptop panel while working open-lid on an external monitor). Wickwatch blocks disconnecting the last remaining active display unless Privacy Blackout is used.
- **Standalone virtual HiDPI display**: Attach an independent HiDPI virtual desktop without turning off physical displays. Turning it off automatically restores any physical displays relying on it first.
- **Sleep displays now**: Invokes macOS `pmset displaysleepnow` to sleep physical displays immediately while keeping the Mac system awake.

## 5. Agent detection & zero-polling smart triggers (**Smart** tab)

- **Agent detection**: Choose **Off**, **CPU activity** (tracks agent + descendant worker CPU deltas every ~3 s), or **Presence** (tracks matching executable names). Built-in names: `claude`, `codex`, `gemini`, `cursor-agent`, `copilot`, `aider`, `opencode`; add comma-separated custom names and click **Save**. Grace period: 30s, 90s (default), 3m, or 5m.
- **Smart triggers (event-driven, zero polling)**:
  - **Stay awake while plugged into AC power**: Driven by IOKit `IOPSNotificationCreateRunLoopSource` callbacks.
  - **End manual session when unplugged**: Automatically cancels manual sessions when switching to battery.
  - **Keep awake while apps run**: Add any running macOS app from the **+ Add app** menu; driven by `NSWorkspace` launch/terminate notifications with zero polling.
- **Power & thermal protection**: Pauses automatic Agent and Smart Trigger holds at or below the configured battery threshold (10%–50%, default 20%) or under serious/critical thermal pressure. Manual sessions remain independent.

## 6. Direct Browser Remote & Native Screen Sharing (**Connect** tab)

### 6.1 Built-in Direct Browser Remote (iPhone Safari & desktop browsers)

1. Turn on **Direct browser remote** at the top of **Connect** (off by default — zero open ports when off).
2. Grant the two macOS permissions shown in the status pills:
   - **Screen Recording** (`ScreenCaptureKit` frame streaming)
   - **Control Input / Accessibility** (`CGEvent` remote mouse/keyboard; view-only until granted)
3. On an iPhone or computer on the same LAN or VPN:
   - **QR scan**: Point your iPhone Camera at the inline QR code to open Safari straight into the Mac desktop with a one-time session token.
   - **Manual URL**: Open `http://<LAN-IP>:8765` in any browser and enter the 6-digit **PIN** (5 failed attempts trigger a 30-second cooldown; regenerate anytime).
4. Use **Touchpad** or **Direct-tap** mode, the mobile keyboard drawer (full English & IME text + `⌘/⌥/⌃/⇧/Esc/Tab/Arrows`), display switcher, quality presets, and one-tap **Disconnect / Restore physical display** from the floating mobile bar. Screen capture stops automatically when all browsers disconnect.

### 6.2 Native macOS Screen Sharing (VNC `:5900`)

Opening **Connect** or pressing **Refresh** probes loopback port `5900` and shows **Sharing :5900** (green) or **Sharing off** (amber) with a one-click link to macOS Sharing settings. Copy a `vnc://` URL, display its QR code, or use the optional VNC bridge package. [VNC bridge guide](remote/browser.md)

## 7. Borderless panel, custom lantern size/opacity & settings (**Settings** tab)

Choose **Interface theme** at the top of **Settings** (⌘5). Alternatively, right-click or Control-click the desktop lantern or menu bar icon, open **Interface theme**, and select a theme. A checkmark follows the active theme in both menus. Classic retains the copper lantern, One Piece uses a red-banded straw hat and nautical chart, and Naruto uses a Leaf emblem and ink landscape. The five tabs, desktop companion, status item and built-in browser controls update together. You can switch during a session or while a phone is connected. A new installation or an upgrade without a saved theme starts in Classic. **General → Appearance** controls light and dark independently. The menu bar uses a single-color version of the selected emblem so it stays legible over the desktop.


- **Borderless floating panel**: Opens as a clean rounded floating card without standard title-bar traffic lights; click anywhere outside, switch apps, or press `Esc` to dismiss while keeping active sessions and drafts.
- **Desktop lantern size & opacity**: Presets **Compact 40 pt (default) / Small 64 pt / Medium 83 pt / Large 104 pt**, plus a continuous **28–120 pt** custom size slider and **20%–100%** live opacity slider. Optional outer-edge tucking and 4-button hover toolbar (below / left / right).
- **Show remaining time in menu bar**: Opt-in compact minute-aligned countdown (`29m`, `1h58`) with zero 1-second background wakeups. Unlimited sessions always show **♾️**.
- **Global shortcuts & hot corners**: Native Carbon hotkeys (zero extra permissions) for Manual session (**⌃⌥⌘K**), Physical display disconnect (**⌃⌥⌘D**), Agent watch, and Controls; all four actions are also available for half-second screen hot corners.
- **General**: Instant light/dark/system appearance, system/English/Simplified Chinese language, native macOS Login Items, and manual or opt-in daily GitHub release checks.

## 8. CLI reference

```sh
wick=/Applications/Wickwatch.app/Contents/MacOS/Wickwatch
"$wick" --for 30                  # keep awake for 30 minutes
"$wick" --for 2h --display        # also keep displays awake
"$wick" --run swift test          # stay awake for a command, forwarding its exit code
"$wick" --wait-pid 12345          # stay awake until PID exits
"$wick" --restore-displays        # reconnect soft-disconnected displays & restore brightness
"$wick" --system-check            # verify process sampling and power assertions
"$wick" --help
```

## 9. Capability reference

| Area | Available in v0.7.0 | Scope & boundaries |
| --- | --- | --- |
| Manual watch | 30/60/120m, Unlimited (♾️), Custom (1–720m), **live duration switching while lit**, +15/+30m extend, idle arming, daily stats. | Prevents user-idle sleep; explicit Sleep, shutdown, and lid policy remain under macOS control. |
| Displays & privacy | **HiDPI virtual display + physical display soft-disconnect**, per-display toggle, standalone virtual display, instant display sleep, 5-layer recovery. | Uses CoreGraphics virtual displays and `.forSession` display configuration; base M3 advisory shown; no root daemon installed. |
| Smart automation | Agent detection (CPU activity / presence), **zero-polling app triggers**, **AC power connect/unplug triggers**, battery/thermal guard. | Guard pauses automatic holds; manual holds remain independent. |
| System insight | Live header telemetry (battery, thermal, displays), on-demand **System sleep blockers** (`IOPMCopyAssertionsByProcess`), live `:5900` sharing probe. | Read on demand while the panel is open; zero background sampling when closed. |
| Remote access | Native VNC URL/QR, optional Mac/Linux browser controller, and owner-configured private HTTPS host mode. | Authentication and TLS remain under macOS and owner control; no public relay. |
