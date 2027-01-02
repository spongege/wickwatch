import Foundation

enum WatchMode: String, CaseIterable { case off, activity, presence }
enum Hold: String, Equatable { case none, manual, agents, grace, trigger }
enum AgentGrace: Int, CaseIterable {
    case short = 30, standard = 90, threeMinutes = 180, fiveMinutes = 300

    static let preference = "agentGraceSeconds"
    var seconds: TimeInterval { TimeInterval(rawValue) }
}

enum SessionLength: Int, CaseIterable {
    case thirty = 30, hour = 60, twoHours = 120, unlimited = 0, custom = -1

    static func fromPreference(_ raw: Int) -> Self {
        if raw == 25 { return .thirty }
        return Self(rawValue: raw) ?? .thirty
    }
}

struct ProcessRow: Equatable {
    let pid: Int
    let parent: Int
    let cpu: Double
    let name: String

    static func parse(_ line: Substring) -> Self? {
        let fields = line.split(maxSplits: 3, whereSeparator: \.isWhitespace)
        guard fields.count == 4, let pid = Int(fields[0]), let parent = Int(fields[1]) else { return nil }
        let clock = fields[2].split(separator: ":")
        guard (2...3).contains(clock.count) else { return nil }
        var cpu = 0.0
        for component in clock {
            guard let value = Double(component), value.isFinite, value >= 0 else { return nil }
            cpu = cpu * 60 + value
        }
        return Self(pid: pid, parent: parent, cpu: cpu, name: executableName(fields[3]))
    }

    static func executableName(_ executable: Substring) -> String {
        // ps returns a path or a bare executable name. Do not resolve every row
        // against the app's working directory just to find its last component.
        let basename = executable.lastIndex(of: "/").map { executable[executable.index(after: $0)...] } ?? executable
        let base = basename.trimmingCharacters(in: .whitespaces).lowercased()
        return executable.contains(".app/Contents/MacOS/") ? base + ".app" : base
    }
}

struct ProcessScanner {
    static let known = ["claude", "codex", "gemini", "cursor-agent", "copilot", "aider", "opencode"]
    private var previous = [Int: ProcessRow]()

    static func names(in extra: String) -> Set<String> {
        var names = Set(known)
        for entry in extra.split(separator: ",") {
            let name = entry.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !name.isEmpty { names.insert(name) }
        }
        return names
    }

    static func matches<S: Sequence>(_ executables: S, names: Set<String>) -> [String] where S.Element == String {
        var found = Set<String>()
        for name in executables where names.contains(name) { found.insert(name) }
        return found.sorted()
    }

    mutating func sample(_ rows: [ProcessRow], names: Set<String>, mode: WatchMode) -> [String] {
        guard mode == .activity else {
            previous.removeAll()
            guard mode == .presence else { return [] }
            return Self.matches(rows.lazy.map(\.name), names: names)
        }

        var table = [Int: ProcessRow](minimumCapacity: rows.count)
        for row in rows { table[row.pid] = row }
        defer { previous = table }
        guard !previous.isEmpty else { return [] }
        var active = Set<String>()
        // Many busy workers share ancestors. Resolve each chain once per
        // snapshot, including missing parents, cycles and nested agents.
        var owner = [Int: String]()
        var unowned = Set<Int>()
        var path = [Int]()
        var visited = Set<Int>()
        for row in rows {
            guard let before = previous[row.pid], before.name == row.name, before.parent == row.parent,
                  row.cpu - before.cpu >= 0.05 else { continue }
            path.removeAll(keepingCapacity: true)
            visited.removeAll(keepingCapacity: true)
            var current: ProcessRow? = row
            var match: String?
            while let item = current {
                if let cached = owner[item.pid] { match = cached; break }
                if unowned.contains(item.pid) || !visited.insert(item.pid).inserted { break }
                path.append(item.pid)
                if names.contains(item.name) { match = item.name; break }
                current = table[item.parent]
            }
            if let match {
                active.insert(match)
                for id in path { owner[id] = match }
            } else {
                unowned.formUnion(path)
            }
        }
        return active.sorted()
    }
}

struct WatchPolicy {
    var manualUntil: Date?
    private(set) var manualUsesDeadline = false
    var manualStarted: Date?
    var pendingMinutes: Int?
    private(set) var lastSignal: Date?
    private(set) var grace: AgentGrace
    private static let maximumSampleAge: TimeInterval = 90
    var idleThreshold: TimeInterval

    init(grace: AgentGrace = .standard, idleMinutes: Int = 5) {
        self.grace = grace
        idleThreshold = TimeInterval(idleMinutes) * 60
    }

    static func acceptsSample(started: Date, at now: Date) -> Bool {
        let age = now.timeIntervalSince(started)
        return age >= 0 && age < maximumSampleAge
    }

    func acceptsSignal(started: Date, at now: Date) -> Bool {
        Self.acceptsSample(started: started, at: now) && now.timeIntervalSince(started) < grace.seconds
    }

    mutating func changeGrace(to value: AgentGrace, at now: Date) {
        // Extending an interval must not revive a session that expired before the change.
        if let previous = lastSignal, now.timeIntervalSince(previous) >= grace.seconds { lastSignal = nil }
        grace = value
    }

    /// Earliest relevant event; an idle or indefinite manual session has no timer.
    func nextWake(at now: Date, idle: TimeInterval, nextSample: Date?, retryAssertion: Bool) -> Date? {
        var deadline = nextSample
        func consider(_ date: Date) {
            if deadline.map({ date < $0 }) ?? true { deadline = date }
        }
        if let end = manualUntil, end != .distantFuture { consider(end) }
        if pendingMinutes != nil { consider(now.addingTimeInterval(max(0, idleThreshold - idle))) }
        if let lastSignal {
            let end = lastSignal.addingTimeInterval(grace.seconds)
            if end > now { consider(end) }
        }
        if retryAssertion { consider(now.addingTimeInterval(3)) }
        return deadline
    }

    mutating func start(minutes: Int, now: Date, waitForIdle: Bool) {
        manualUsesDeadline = false
        pendingMinutes = waitForIdle ? minutes : nil
        manualStarted = waitForIdle ? nil : now
        manualUntil = waitForIdle ? nil : Self.end(minutes, now)
    }

    mutating func start(until deadline: Date, now: Date) {
        guard deadline > now else { return }
        manualUsesDeadline = true
        pendingMinutes = nil
        manualStarted = now
        manualUntil = deadline
    }

    /// Seamlessly change the active or pending manual session duration without dropping the hold.
    mutating func rescheduleManual(minutes: Int, now: Date) {
        manualUsesDeadline = false
        if pendingMinutes != nil {
            pendingMinutes = minutes
            return
        }
        guard manualUntil != nil else { return }
        manualStarted = now
        manualUntil = Self.end(minutes, now)
    }

    private static func end(_ minutes: Int, _ now: Date) -> Date {
        minutes == 0 ? .distantFuture : now.addingTimeInterval(TimeInterval(minutes) * 60)
    }

    mutating func cancelManual() { manualUntil = nil; manualStarted = nil; pendingMinutes = nil }
    mutating func resetSignal() { lastSignal = nil }

    func canExtend(at now: Date) -> Bool {
        guard let manualUntil else { return false }
        return manualUntil > now && manualUntil != .distantFuture
    }

    mutating func extend(minutes: Int, now: Date) {
        guard minutes > 0, canExtend(at: now), let end = manualUntil else { return }
        manualUntil = end.addingTimeInterval(TimeInterval(minutes) * 60)
    }

    mutating func addQuarterHour(now: Date) {
        extend(minutes: 15, now: now)
    }

    mutating func tick(now: Date, idle: TimeInterval, mode: WatchMode, signalAt: Date?,
                       protected: Bool, triggerActive: Bool = false) -> Hold {
        if let minutes = pendingMinutes, idle >= idleThreshold {
            pendingMinutes = nil
            manualStarted = now
            manualUntil = Self.end(minutes, now)
        }
        if let end = manualUntil, end <= now {
            manualUntil = nil
            manualStarted = nil
        }
        if mode == .off || protected { lastSignal = nil }
        else if let signalAt, acceptsSignal(started: signalAt, at: now) { lastSignal = signalAt }
        else if let previous = lastSignal, previous > now {
            // A backwards wall clock adjustment must not extend grace beyond the configured interval.
            lastSignal = now
        }
        else if let previous = lastSignal, now.timeIntervalSince(previous) >= grace.seconds { lastSignal = nil }
        if manualUntil != nil { return .manual }
        if let lastSignal {
            return signalAt == lastSignal ? .agents : .grace
        }
        if triggerActive && !protected { return .trigger }
        return .none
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
