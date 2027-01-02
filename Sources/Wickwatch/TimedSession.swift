import Darwin
import Foundation

enum TimedSession {
    static func seconds(_ duration: String) -> Int? {
        let digits: Substring
        let unit: Int
        switch duration.last {
        case "s":
            unit = 1
            digits = duration.dropLast()
        case "h":
            unit = 3600
            digits = duration.dropLast()
        default:
            unit = 60
            digits = duration.last == "m" ? duration.dropLast() : duration[...]
        }
        // Apply the cap before multiplication, including for arbitrarily large input.
        guard digits.utf8.allSatisfy({ (48...57).contains($0) }), let count = Int(digits),
              count > 0, count <= 43_200 / unit else { return nil }
        return count * unit
    }

    static func caffeinateArguments(flag: String, arguments: [String], now: Date = Date(),
                                    calendar: Calendar = .current) -> [String]? {
        guard let value = arguments.first else { return nil }
        var options = Array(arguments.dropFirst())
        var flags = ["-i"]
        if let index = options.firstIndex(of: "--display") {
            options.remove(at: index)
            flags.append("-d")
        }
        if flag == "--for" {
            guard options.isEmpty else { return nil }
            if value == "unlimited" { return flags }
            guard let length = seconds(value) else { return nil }
            return flags + ["-t", String(length)]
        }
        guard flag == "--until" else { return nil }
        let deadline: Date?
        if let clock = parseSessionTime(value) {
            if options.isEmpty || options == ["--tomorrow"] {
                let day: SessionDeadlineDay = options.isEmpty ? .next : .tomorrow
                deadline = day.deadline(clock: clock, after: now, calendar: calendar)
            } else if options.count == 2, options[0] == "--on" {
                deadline = CommandDeadline.onDate(options[1], clock: clock, after: now, in: calendar.timeZone)
            } else { return nil }
        } else {
            guard options.isEmpty else { return nil }
            deadline = CommandDeadline.exact(value, after: now)
        }
        guard let deadline else { return nil }
        let length = ceil(deadline.timeIntervalSince(now))
        guard length > 0, length <= Double(Int32.max) else { return nil }
        return flags + ["-t", String(Int(length))]
    }

    static func run(flag: String, arguments: [String]) -> Int32 {
        guard let flags = caffeinateArguments(flag: flag, arguments: arguments) else {
            let usage = flag == "--until"
                ? "--until HH:MM [--tomorrow | --on YYYY-MM-DD] [--display]\n       Wickwatch --until YYYY-MM-DDTHH:MM:SSZ [--display]"
                : "--for DURATION [--display]  (1s–12h or unlimited)"
            FileHandle.standardError.write(Data(("Usage: Wickwatch " + usage + "\n").utf8))
            return EX_USAGE
        }
        return runCaffeinate(flags)
    }
}

// Replace the CLI process so signals, standard streams and exit status remain the caller's.
func runCaffeinate(_ arguments: [String]) -> Int32 {
    let strings = (["caffeinate"] + arguments).map { strdup($0) }
    defer { strings.forEach { free($0) } }
    guard strings.allSatisfy({ $0 != nil }) else {
        perror("caffeinate: strdup")
        return EX_OSERR
    }
    (strings + [nil]).withUnsafeBufferPointer { _ = execv("/usr/bin/caffeinate", $0.baseAddress!) }
    perror("caffeinate")
    return EX_OSERR
}
