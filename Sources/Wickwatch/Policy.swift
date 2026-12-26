import Foundation

enum WatchMode: String, CaseIterable { case off, activity, presence }
enum Hold: String, Equatable { case none, manual, agents, grace }
enum SessionLength: Int { case short = 25, hour = 60, unlimited = 0, custom = -1 }

struct ProcessRow: Equatable {
    let pid: Int
    let parent: Int
    let cpu: Double
    let name: String

    static func parse(_ line: Substring) -> Self? {
        let fields = line.split(maxSplits: 3, whereSeparator: \.isWhitespace)
        guard fields.count == 4, let pid = Int(fields[0]), let parent = Int(fields[1]) else { return nil }
        let clock = fields[2].split(separator: ":")
        guard (2...3).contains(clock.count), clock.allSatisfy({ Double($0) != nil }) else { return nil }
        let cpu = clock.reduce(0.0) { $0 * 60 + (Double($1) ?? 0) }
        let executable = String(fields[3]).trimmingCharacters(in: .whitespaces)
        // GUI applications can share a basename with a CLI (for example Codex.app).
        let base = URL(fileURLWithPath: executable).lastPathComponent.lowercased()
        let name = executable.contains(".app/Contents/MacOS/") ? base + ".app" : base
        return Self(pid: pid, parent: parent, cpu: cpu, name: name)
    }
}

struct ProcessScanner {
    static let known = ["claude", "codex", "gemini", "cursor-agent", "copilot", "aider", "opencode"]
    private var previous = [Int: ProcessRow]()

    mutating func sample(_ rows: [ProcessRow], names: Set<String>, mode: WatchMode) -> [String] {
        var table = [Int: ProcessRow]()
        for row in rows { table[row.pid] = row }
        defer { previous = table }
        guard mode != .off else { return [] }
        if mode == .presence { return Array(Set(rows.map(\.name)).intersection(names)).sorted() }
        var active = Set<String>()
        for row in rows {
            guard let before = previous[row.pid], before.name == row.name, before.parent == row.parent,
                  row.cpu - before.cpu >= 0.05 else { continue }
            var current: ProcessRow? = row
            var visited = Set<Int>()
            while let item = current, visited.insert(item.pid).inserted {
                if names.contains(item.name) { active.insert(item.name); break }
                current = table[item.parent]
            }
        }
        return active.sorted()
    }
}

struct WatchPolicy {
    var manualUntil: Date?
    var pendingMinutes: Int?
    private(set) var lastSignal: Date?
    static let grace: TimeInterval = 90

    mutating func start(minutes: Int, now: Date, waitForIdle: Bool) {
        pendingMinutes = waitForIdle ? minutes : nil
        manualUntil = waitForIdle ? nil : Self.end(minutes, now)
    }

    private static func end(_ minutes: Int, _ now: Date) -> Date {
        minutes == 0 ? .distantFuture : now.addingTimeInterval(TimeInterval(minutes) * 60)
    }

    mutating func cancelManual() { manualUntil = nil; pendingMinutes = nil }
    mutating func resetSignal() { lastSignal = nil }

    func canExtend(at now: Date) -> Bool {
        guard let manualUntil else { return false }
        return manualUntil > now && manualUntil != .distantFuture
    }

    mutating func addQuarterHour(now: Date) {
        guard canExtend(at: now), let end = manualUntil else { return }
        manualUntil = end.addingTimeInterval(15 * 60)
    }

    mutating func tick(now: Date, idle: TimeInterval, mode: WatchMode, signal: Bool, protected: Bool) -> Hold {
        if let minutes = pendingMinutes, idle >= 300 {
            pendingMinutes = nil
            manualUntil = Self.end(minutes, now)
        }
        if let end = manualUntil, end <= now { manualUntil = nil }
        if mode == .off || protected { lastSignal = nil }
        else if signal { lastSignal = now }
        if manualUntil != nil { return .manual }
        guard let lastSignal, now.timeIntervalSince(lastSignal) < Self.grace else { return .none }
        return signal ? .agents : .grace
    }
}

enum RemoteAddress {
    static func url(host input: String) -> URL? {
        let host = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, host.utf8.count <= 253 else { return nil }
        var addr6 = in6_addr()
        let bare = host.hasPrefix("[") && host.hasSuffix("]") ? String(host.dropFirst().dropLast()) : host
        if inet_pton(AF_INET6, bare, &addr6) == 1 { return URL(string: "vnc://[" + bare + "]") }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.allSatisfy({ label in
            !label.isEmpty && label.utf8.count <= 63 && label.first != "-" && label.last != "-" &&
            label.utf8.allSatisfy { (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }
        }) else { return nil }
        return URL(string: "vnc://" + host)
    }
}
