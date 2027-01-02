import Foundation

struct WatchCommand: Equatable {
    private let arguments: [String]

    private init(_ arguments: [String], keepDisplay: Bool) {
        self.arguments = arguments + (keepDisplay ? ["--display"] : [])
    }

    static func duration(minutes: Int, keepDisplay: Bool) -> Self {
        Self(["--for", minutes == 0 ? "unlimited" : "\(minutes)m"], keepDisplay: keepDisplay)
    }

    static func until(_ deadline: Date, keepDisplay: Bool, calendar: Calendar = .current) -> Self {
        Self(CommandDeadline.arguments(for: deadline, calendar: calendar), keepDisplay: keepDisplay)
    }

    var argumentsText: String { arguments.joined(separator: " ") }

    var shellCommand: String {
        Self.shellCommand(argumentsText: argumentsText)
    }

    /// Use only for preformatted arguments generated here or fixed help examples.
    /// User-supplied argument strings must never be treated as shell syntax.
    static func shellCommand(argumentsText: String, executablePath: String? = nil) -> String {
        let path = executablePath ?? Bundle.main.executableURL?.path ?? ProcessInfo.processInfo.arguments[0]
        let quoted = "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        return quoted + " " + argumentsText
    }
}

extension LampState {
    var watchCommandUnavailableReason: String? {
        if waiting || (!manual && startWhenIdle) {
            return tr("The terminal starts immediately. Turn off Start when idle to copy this session.",
                      "终端会立即开始。关闭「空闲后再开始」即可复制此守候。")
        }
        if !manual && active {
            return tr("This watch follows an automatic rule. Choose a manual session to copy a command.",
                      "当前守候由自动规则触发。开始手动守候后即可复制对应命令。")
        }
        if !manual && selectedMinutes == nil {
            return tr("Enter a duration from 1 to 720 minutes.", "请输入 1 至 720 分钟的时长。")
        }
        return nil
    }

    var currentWatchCommand: WatchCommand? {
        guard watchCommandUnavailableReason == nil else { return nil }
        if let end {
            if end == .distantFuture { return .duration(minutes: 0, keepDisplay: effectiveKeepDisplay) }
            guard let manualStarted, end > Date() else { return nil }
            let minutes = Int((end.timeIntervalSince(manualStarted) / 60).rounded())
            if !manualUsesDeadline && (1...720).contains(minutes) {
                return .duration(minutes: minutes, keepDisplay: effectiveKeepDisplay)
            }
            return .until(end, keepDisplay: effectiveKeepDisplay)
        }
        guard let selectedMinutes else { return nil }
        return .duration(minutes: selectedMinutes, keepDisplay: effectiveKeepDisplay)
    }
}
