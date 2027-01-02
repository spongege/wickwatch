# Wickwatch user guide

[简体中文](guide.zh-CN.md) · [Project overview](../README.md) · [Downloads](https://github.com/spongege/wickwatch/releases/latest)

This guide covers **Wickwatch 0.9.0 (build 15)**. Use **Session** to set an end time, copy a watch command or review the last seven days of watches. **Display** controls physical and virtual screens. **Smart** manages agent detection and recurring app or power rules. **Connect** offers the built-in browser remote and native VNC addresses. **Settings** controls the theme, desktop lantern, shortcuts and launch preferences.

## 1. Install, update and reopen

1. Check **Apple menu → About This Mac**: download `arm64` for Apple silicon or `x86_64` for Intel (both require macOS 14 or later), along with the matching `.sha256` file from the same release.
2. Verify the download before unzipping:
   ```sh
   shasum -a 256 -c Wickwatch-0.9.0-macOS-arm64.zip.sha256
   # Verify signature structure after installing
   codesign --verify --strict /Applications/Wickwatch.app
   ```
3. Move **Wickwatch.app** to **Applications** and open it. First launch starts resting with a **30-minute** default preset and automatic detection off.
4. Before updating, restore any disconnected physical displays and choose **Quit Wickwatch** from the context menu, then replace the app in Applications. Saved preferences carry forward (the legacy 25-minute default maps to 30 minutes; custom minutes stay intact).
5. If the lantern is hidden, reopen Wickwatch from Applications to bring the panel forward.

Release builds use ad-hoc signing without Apple notarization. Authorize first launch in **System Settings → Privacy & Security** if prompted. [Apple’s guidance for downloaded apps](https://support.apple.com/en-us/102445)

## 2. Lantern states, telemetry and context menu

Click the desktop lantern or menu bar icon to toggle the same panel. **Option-click (⌥)** either icon to start a manual session with the selected preset, cancel a session waiting for idle, or end a running manual session. Right-click or Control-click either icon for **Set end time…**, **Watch options** and display controls.

| State | Meaning | Actions |
| --- | --- | --- |
| **Lamp is resting** | The desktop app holds no power assertion. | Click **Light the lantern** or pick a preset under **Start for duration** in the context menu. |
| **Manual session · 29:59 left** | A finite manual session is running (`h:mm:ss` at 1 hour or more). | Live per-second countdown while menu is open; switch duration live via **Switch duration**, or extend by **15 / 30 minutes**. |
| **Manual session · Unlimited** & **♾️** | An active unlimited manual session is running; both icons display `♾️`. | Switch to a finite duration live or end the session. |
| **Manual session · Waiting for idle** | Armed to begin after continuous input inactivity. | Switch target duration or cancel the pending session. |
| **On agent watch / Winding down** | A watched coding agent signaled or is in its grace interval. | Inspect active agents on the **Smart** page. |
| **Smart trigger active** | A watched macOS app is running or AC power trigger is active. | Header shows trigger source (e.g., `Xcode · AC power`). |
| **Screen off (indigo crescent / ◐)** | Wickwatch has disconnected one or more physical displays. | With the default settings, press **Control–Command–Q** to lock macOS and reconnect the displays. You can also choose **Restore physical display**, click **Restore screen** in the footer or run `--restore-displays`. |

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
6. Expand **System sleep blockers** to see which processes currently hold a macOS sleep assertion. Wickwatch reads the list on demand with `IOPMCopyAssertionsByProcess`.

### Copy a manual watch command

Beside the duration controls, the panel shows a short command for the selected preset or running manual session, such as `Wickwatch --for 30m --display`. Click **Copy command** to include the path to the installed app. With Wickwatch in Applications, the clipboard contains `'/Applications/Wickwatch.app/Contents/MacOS/Wickwatch' --for 30m --display`. Paste it into Terminal and press Return to start an independent watch. The adjacent **…** menu holds the fixed examples for watching a command or PID, watching for 30 minutes and restoring displays.

A duration command runs for its full displayed duration from the time you start it. If you extend **Background task for 2 hours** by 15 minutes, the row reads `Wickwatch --for 135m`. **Present for 1 hour** gives `Wickwatch --for 60m --display` because the scene keeps the display on. If only an automatic rule is active, or a watch is set to start on idle and has yet to begin, the row explains why copying is unavailable.

### End at a specific time

Choose **Session → Set end time…**, or the same item in the right-click menu. Type the local time in one 24-hour field. Both `0930` and `09:30` mean 09:30, and both `1537` and `15:37` mean 15:37. **Next occurrence** picks today if the time is still ahead, or tomorrow if it has passed. Choose **Tomorrow** to select the next day explicitly. Check the displayed day, date and time, then press Return or click **Start until this time**. This starts immediately or changes the deadline of the current manual session.

To use the preview in Terminal, click **Copy command** directly below the date. For example, if the preview shows January 3, 2027 at 15:37, it copies `--until 15:37 --on 2027-01-03` with the installed executable path. The command is valid until that deadline. When a clock change makes the local time ambiguous, Wickwatch copies an exact UTC timestamp. A deadline between whole minutes also uses the timestamp form.

### Read the 7-day watch history

Open **Session → 7-day watch history** or right-click either icon and choose **Watch options → 7-day watch history**. The view covers today and the previous six local dates. **Today** and **Yesterday** appear alongside their dates. Each recorded day shows its total, interval count and a timeline from 00:00 to 24:00. Rows below the timeline give each interval’s start, end and duration. A live interval ends at **Now** and is marked **In progress**.

Local midnight splits an overnight watch. For example, a watch from 23:40 yesterday to 00:30 today contributes 20 minutes to yesterday and 30 minutes to today. If the Mac sleeps, the interval closes. A new interval starts on wake if the desktop watch is still active, so time asleep is excluded.

History stays on this Mac and includes manual and automatic desktop watches. Detailed intervals begin with the first desktop watch after installing or upgrading to 0.9.0. Earlier versions saved daily totals without start or end times. Standalone terminal watches create no history entries.

### Scenes and reminders

- **Present for 1 hour** starts a manual session, keeps the display on and temporarily hides the desktop lantern. You can still open the controls from the menu bar.
- **Background task for 2 hours** keeps the Mac awake, allows the display to sleep and follows your usual desktop lantern preference. For either scene the header shows the effective display and lantern settings. Your normal preferences apply again when the scene ends. Both scenes are also available under **Watch options** in the right-click menu.
- To get a reminder, turn on **Remind me 5 minutes before the end** in **Session** and allow macOS notifications. This is off by default. Wickwatch schedules a notification only for a running, finite manual session with **more than five minutes left**. Choose **Extend 15 minutes** in its notification actions to add time to that session. Ending or rescheduling the session clears the old reminder. If permission or scheduling fails, check the message under the switch.

### Why is my Mac awake?

Click the status heading at the top of the panel or choose **Watch options → Why is my Mac awake?** in the right-click menu. The list shows the manual session or scene and all automatic reasons currently keeping the Mac awake. Before ending a manual session, the panel names any automatic reasons that will continue. For example, Xcode can still be keeping watch after a presentation ends.

Use **Session → Automatic watch → Pause for…** to suspend agent, app and AC-power holds for 15 minutes, 1 hour or 2 hours. The right-click **Watch options** menu also offers a one-hour pause. The manual session keeps its deadline. The panel and menu show when the pause ends and offer **Resume now**. When the pause ends, Wickwatch checks the current conditions.

For a one-time task, choose **Session → Follow an app this time…** or open it from **Watch options**. Select a running app. **Stop following** ends that watch early. Quitting the selected instance ends it automatically, and reopening the app starts a new instance. Use **Smart → Keep awake while apps run** for a recurring rule.

## 4. Display control & physical display disconnect (**Display** tab)

### 4.1 Privacy blackout (disconnect physical display + virtual screen)

Choose **Display → Disconnect physical display** to keep a virtual desktop available for remote Screen Sharing and GUI tasks. A countdown in the current theme shows the target and counts from **5 to 1** before disconnection. Press any key on the Mac or click **Cancel** to keep the displays connected. Disconnecting a single screen uses the same countdown. Reconnecting an existing screen takes effect immediately.

1. **Safety gate**: Wickwatch creates a `CGVirtualDisplay` (`Wickwatch Virtual Display`) and verifies WindowServer activates it before touching any physical screen. If the virtual screen fails to come online, physical displays remain untouched.
2. **Session-scoped soft disconnect & brightness restore**: Saves each physical display’s hardware brightness, applies `.forSession` soft-disconnection (plus backlight dimming where supported), and persists recovery state locally.
3. **Virtual resolution presets**: **Match main display** (default), **1920 × 1080 HiDPI (16:9)**, **2560 × 1440 HiDPI (16:9)**, or **1440 × 900 HiDPI (16:10)**.
4. **Restore physical displays**
   - **Lock macOS.** With **Display → Restore physical displays on system lock** enabled (the default), press **Control–Command–Q (⌃⌘Q)** or choose **Apple menu → Lock Screen**. On a Mac with Touch ID, a key press that actually locks macOS triggers the same recovery. Wickwatch reconnects the screens and restores their saved brightness. The Mac stays at the lock screen and requires normal authentication. You can turn off lock-triggered recovery for a remote session that should stay dark.
   - **Optional global shortcut.** Physical display disconnect is unassigned by default. To toggle disconnect/restore from the keyboard, assign a shortcut in **Settings → Global shortcuts**. An explicitly saved binding is preserved on upgrade.
   - **Restore when the session ends** is on by default. If an automatic hold remains after the manual session ends, restoration waits until the Mac is no longer on watch.
   - **Auto-restore on system wake** (default on): Reconnects displays on wake (disable for headless remote hosts).
   - **Quit, signal & crash recovery**: `applicationWillTerminate` and `SIGTERM`/`SIGINT` handlers synchronously restore displays; relaunching after an abrupt kill automatically recovers persisted display IDs.
   - **SSH / CLI recovery**: Run `/Applications/Wickwatch.app/Contents/MacOS/Wickwatch --restore-displays` from any terminal or SSH session.

> **Hardware note**: Base **Apple M3** hardware (not M3 Pro / Max / Ultra) has known built-in display reconnect caveats on some firmware builds; Wickwatch detects it and displays an advisory.

### 4.2 Per-display toggle, standalone virtual screen & instant display sleep

- **Per-display switch**: Whenever ≥2 active displays are present (e.g., MacBook + external monitor), soft-disconnect any individual physical display (such as turning off the built-in laptop panel while working open-lid on an external monitor). Wickwatch blocks disconnecting the last remaining active display unless Privacy Blackout is used.
- **Standalone virtual HiDPI display**: Attach an independent HiDPI virtual desktop without turning off physical displays. Turning it off automatically restores any physical displays relying on it first.
- **Sleep displays now** runs `pmset displaysleepnow` immediately. A running watch can continue to keep the Mac awake while the displays sleep.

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
4. Use **Touchpad** or **Direct-tap**, the mobile keyboard drawer (including IME input and modifier keys), the display switcher and quality presets. The privacy button starts the same five-second countdown shown on the Mac. During the countdown, click the button again or send keyboard input to cancel. Screen capture stops when all browsers disconnect.

### 6.2 Native macOS Screen Sharing (VNC `:5900`)

Opening **Connect** or pressing **Refresh** probes loopback port `5900` and shows **Sharing :5900** (green) or **Sharing off** (amber) with a one-click link to macOS Sharing settings. Copy a `vnc://` URL, display its QR code, or use the optional VNC bridge package. [VNC bridge guide](remote/browser.md)

## 7. Borderless panel, custom lantern size/opacity & settings (**Settings** tab)

Choose **Settings → Interface theme** (⌘5), or right-click either icon and open **Interface theme**. A checkmark identifies your selection. The choices appear in this order.

| Theme | Artwork |
| --- | --- |
| Default | Copper lantern |
| SpongeBob | Yellow sponge face and red tie against a turquoise undersea backdrop |
| Attack on Titan | Survey Corps’ Wings of Freedom and ramparts |
| One Piece | Red-banded straw hat and nautical chart |
| Naruto | Leaf emblem and ink landscape |
| Bleach | Bone-white Hollow mask with ink-black and vermilion accents |

The panel, desktop lantern, menu bar icon, display disconnect countdown and built-in browser controls update together, even during a watch or a connected browser session. A new installation or an upgrade without a saved theme starts in **Default**. **General → Appearance** controls light and dark independently. The menu bar uses a single-color version of the selected emblem.

- **Borderless floating panel**: Opens as a clean rounded floating card without standard title-bar traffic lights; click anywhere outside, switch apps, or press `Esc` to dismiss while keeping active sessions and drafts.
- **Desktop lantern size & opacity**: Presets **Compact 40 pt (default) / Small 64 pt / Original 83 pt / Large 104 pt**, plus a continuous **28–120 pt** custom size slider and **20%–100%** live opacity slider. Optional outer-edge tucking and 4-button hover toolbar (below / left / right).
- **Show remaining time in menu bar**: Opt-in compact minute-aligned countdown (`29m`, `1h58`) with zero 1-second background wakeups. Unlimited sessions always show **♾️**.
- **Global shortcuts and hot corners.** Manual session defaults to **⌃⌥⌘K**. Physical display disconnect, Agent watch and Controls can each be assigned a global shortcut, and all four actions can be assigned to a half-second hot corner.
- **General**: Instant light/dark/system appearance, system/English/Simplified Chinese language, native macOS Login Items, and manual or opt-in daily GitHub release checks.

## 8. CLI reference

A duration accepts whole seconds (`s`), minutes (`m` or no suffix) or hours (`h`), from one second to twelve hours. Use `--for unlimited` for an open-ended watch. With a local deadline, `--until HH:MM` picks the next occurrence, `--tomorrow` selects the next local day and `--on YYYY-MM-DD` fixes a specific local date. A past dated deadline is rejected. Add `--display` to a duration or deadline to keep the display on as well.

```sh
wick=/Applications/Wickwatch.app/Contents/MacOS/Wickwatch
"$wick" --for 30                  # keep awake for 30 minutes
"$wick" --for 2h --display        # also keep displays awake
"$wick" --for unlimited           # end with Control-C
"$wick" --until 15:37             # next local occurrence of 15:37
"$wick" --until 09:30 --tomorrow --display
"$wick" --run swift test          # stay awake for a command, forwarding its exit code
"$wick" --wait-pid 12345          # stay awake until PID exits
"$wick" --restore-displays        # reconnect soft-disconnected displays & restore brightness
"$wick" --system-check            # verify process sampling and power assertions
"$wick" --help
```

## 9. Capability reference

| Area | Available in v0.9.0 | Scope & boundaries |
| --- | --- | --- |
| Manual watch | Duration presets, local end times, copyable commands, scenes, +15/+30-minute extensions, optional notification and delayed start. | macOS still controls explicit sleep, shutdown and lid behavior. |
| Watch history | Start and end times, durations and active intervals over the last seven local dates. | Recorded by the desktop app on this Mac. |
| Displays and privacy | Five-second disconnect countdown, virtual HiDPI desktop, per-display switches, immediate display sleep and system-lock recovery. | Uses session-scoped CoreGraphics display configuration. Wickwatch shows an advisory for base M3 hardware. |
| Smart automation | Agent detection, recurring and one-time app watches, AC triggers, timed pause and an explanation of all active reasons. | Battery and thermal protection can suspend automatic holds. Manual holds remain independent. |
| System insight | Live header telemetry (battery, thermal, displays), on-demand **System sleep blockers** (`IOPMCopyAssertionsByProcess`), live `:5900` sharing probe. | Read on demand while the panel is open; zero background sampling when closed. |
| Remote access | Native VNC URL/QR, optional Mac/Linux browser controller, and owner-configured private HTTPS host mode. | Authentication and TLS remain under macOS and owner control; no public relay. |
