import AppKit
import Darwin

@main
struct WickwatchApp {
    @MainActor static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.first == "--wait-pid" {
            exit(ProcessWatch.run(arguments.dropFirst()))
        }
        if let flag = arguments.first, flag == "--for" || flag == "--until" {
            exit(TimedSession.run(flag: flag, arguments: Array(arguments.dropFirst())))
        }
        if arguments.first == "--run" {
            guard arguments.count > 1 else {
                FileHandle.standardError.write(Data("Usage: Wickwatch --run COMMAND [ARG ...]\n".utf8))
                exit(64)
            }
            exit(runCaffeinate(["-i", "--"] + arguments.dropFirst()))
        }
        if arguments.first == "--artwork", arguments.count == 2 {
            _ = NSApplication.shared
            do { try writeArtwork(to: arguments[1]); exit(0) } catch { print(error); exit(1) }
        }
        if arguments == ["--restore-displays"] {
            exit(DisplayController.runRestoreCLI())
        }
        if arguments == ["--system-check"] {
            do {
                let rows = try Mac.sample()
                let lease = PowerLease()
                guard !rows.isEmpty, lease.apply(awake: true, display: false),
                      lease.apply(awake: true, display: true), lease.apply(awake: false, display: false)
                else { exit(1) }
                print("Process snapshot, system and display assertions, release: OK")
                exit(0)
            } catch { print(error); exit(1) }
        }
        let smoke = arguments.first == "--ui-check" && arguments.count <= 2
        let agentCheck = arguments.first == "--agent-check"
        guard smoke || agentCheck || arguments.isEmpty else {
            let help = """
            Wickwatch                         Open the menu bar app
            Wickwatch --for DURATION [--display]
                                              Stay awake for 1 second to 12 hours, or unlimited
                                              Examples: 30 (minutes), 90s, 45m, 2h, unlimited
            Wickwatch --until HH:MM [--tomorrow | --on YYYY-MM-DD] [--display]
                                              Until the next local time, or a specified local date
            Wickwatch --until YYYY-MM-DDTHH:MM:SSZ [--display]
                                              Until an exact UTC timestamp
            Wickwatch --run COMMAND [ARG ...]  Stay awake while a command runs
            Wickwatch --wait-pid PID          Stay awake until a process exits
            Wickwatch --restore-displays      Reconnect soft-disconnected physical displays
            Wickwatch --system-check          Check process sampling and power assertions
            Wickwatch --ui-check [PNG]        Exercise the desktop UI
            """
            if arguments == ["--help"] { print(help); exit(EX_OK) }
            FileHandle.standardError.write(Data((help + "\n").utf8))
            exit(EX_USAGE)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        // PID-based suites let the external check clean up even if it interrupts the run.
        let domain = "Wickwatch.check." + (agentCheck ? String(getpid()) : UUID().uuidString)
        let defaults = smoke || agentCheck ? UserDefaults(suiteName: domain)! : .standard
        if smoke, let language = UserDefaults.standard.string(forKey: InterfaceLanguage.preference) {
            // AppKit text and the SwiftUI date picker use the same launch language in screenshot runs.
            defaults.set(language, forKey: InterfaceLanguage.preference)
        }
        var initialNames: Set<String>?
        if agentCheck {
            guard arguments.count == 3, let mode = WatchMode(rawValue: arguments[1]), mode != .off,
                  !arguments[2].isEmpty else { exit(EX_USAGE) }
            defaults.setPersistentDomain(["mode": mode.rawValue, "companion": false, "protect": false],
                                         forName: domain)
            initialNames = [arguments[2]]
        }
        let delegate = AppDelegate(model: LampState(prefs: defaults, initialNames: initialNames),
                                   smoke: smoke, managesUserSettings: !smoke && !agentCheck)
        if smoke && arguments.count == 2 { delegate.previewPath = arguments[1] }
        app.delegate = delegate
        if agentCheck {
            _ = NotificationCenter.default.addObserver(forName: NSApplication.didFinishLaunchingNotification,
                                                        object: app, queue: .main) { _ in
                // The delegate and WindowServer have registered the normal menu item by the next turn.
                DispatchQueue.main.async {
                    delegate.togglePanel()
                    guard let panel = app.windows.first(where: { $0.isVisible && $0.title == "Wickwatch" })
                    else { print("Agent check failed: controls did not open"); exit(1) }
                    panel.close()
                    guard !panel.isVisible, panel.contentViewController == nil
                    else { print("Agent check failed: controls did not close"); exit(1) }
                    FileHandle.standardOutput.write(Data("Controls closed\n".utf8))
                }
            }
        }
        if smoke || agentCheck {
            _ = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
                UserDefaults.standard.removePersistentDomain(forName: domain)
            }
        }
        // NSApplication keeps a weak delegate, including in optimized release builds.
        withExtendedLifetime(delegate) { app.run() }
    }
}
