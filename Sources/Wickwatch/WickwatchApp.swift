import AppKit
import Darwin

@main
struct WickwatchApp {
    @MainActor static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.first == "--wait-pid" {
            exit(ProcessWatch.run(arguments.dropFirst()))
        }
        if arguments.first == "--run" {
            guard arguments.count > 1 else {
                FileHandle.standardError.write(Data("Usage: Wickwatch --run COMMAND [ARG ...]\n".utf8))
                exit(64)
            }
            let strings = (["caffeinate", "-i", "--"] + arguments.dropFirst()).map { strdup($0) } + [nil]
            strings.withUnsafeBufferPointer { _ = execv("/usr/bin/caffeinate", $0.baseAddress!) }
            perror("caffeinate")
            exit(71)
        }
        if arguments.first == "--artwork", arguments.count == 2 {
            _ = NSApplication.shared
            do { try writeArtwork(to: arguments[1]); exit(0) } catch { print(error); exit(1) }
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
        guard smoke || arguments.isEmpty else {
            print("Wickwatch | --run COMMAND [ARG ...] | --wait-pid PID | --system-check | --ui-check")
            exit(arguments == ["--help"] ? 0 : 64)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let domain = "Wickwatch.check." + UUID().uuidString
        let defaults = smoke ? UserDefaults(suiteName: domain)! : .standard
        let delegate = AppDelegate(model: LampState(prefs: defaults), smoke: smoke)
        if smoke && arguments.count == 2 { delegate.previewPath = arguments[1] }
        app.delegate = delegate
        if smoke {
            _ = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
                UserDefaults.standard.removePersistentDomain(forName: domain)
            }
        }
        app.run()
    }
}
