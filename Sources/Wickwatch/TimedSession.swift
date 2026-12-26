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

    static func run(_ arguments: ArraySlice<String>) -> Int32 {
        guard let duration = arguments.first, let seconds = Self.seconds(duration),
              arguments.count == 1 || (arguments.count == 2 && arguments.last == "--display") else {
            FileHandle.standardError.write(Data("""
            Usage: Wickwatch --for DURATION [--display]
            Use whole minutes or an s/m/h suffix, from 1s to 12h (e.g. 25, 90s, 45m, 2h).

            """.utf8))
            return EX_USAGE
        }
        let flags = arguments.count == 2 ? ["-i", "-d"] : ["-i"]
        return runCaffeinate(flags + ["-t", String(seconds)])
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
