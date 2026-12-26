import AppKit
import SwiftUI

extension AgentGrace {
    var durationLabel: String {
        if rawValue.isMultiple(of: 60) {
            let minutes = rawValue / 60
            return tr("\(minutes) minutes", "\(minutes) 分钟")
        }
        return tr("\(rawValue) seconds", "\(rawValue) 秒")
    }
}

@MainActor
final class LampState: ObservableObject {
    let prefs: UserDefaults
    private let lease = PowerLease()
    private var policy: WatchPolicy
    private var scanner = ProcessScanner()
    private(set) var clock: Timer?
    private static let scanInterval: TimeInterval = 3
    private let powerLimited: () -> Bool
    private let presenceScan: @Sendable (Set<String>) throws -> [String]
    private var nextSample: Date?
    private var nextPowerCheck: Date?
    private(set) var sampleTask: Task<Void, Never>?
    private var names: Set<String>
    private var running = false
    private var wakeObserver: NSObjectProtocol?
    private var clockObserver: NSObjectProtocol?
    private var lastStatus: MenuStatus?

    private struct MenuStatus: Equatable {
        let hold: Hold
        let error: String
        let end: Date?
        let waiting: Bool
        let limited: Bool
        let mode: WatchMode
        let grace: AgentGrace
        let agents: [String]
    }

    private var generation = 0
    private var sessionBegan: Date?
    @Published private(set) var hold: Hold = .none
    @Published private(set) var agents = [String]()
    @Published private(set) var limited = false
    @Published private(set) var error = ""
    @Published private(set) var scanFailed = false
    @Published private(set) var end: Date?
    @Published private(set) var waiting = false
    var scheduledWake: Date? { clock?.fireDate }
    @Published private(set) var lastSession: TimeInterval?
    @Published var sessionLength: SessionLength { didSet { prefs.set(sessionLength.rawValue, forKey: "sessionLength") } }
    @Published var customMinutes: Int { didSet {
        if (1...720).contains(customMinutes) { prefs.set(customMinutes, forKey: "customMinutes") }
    }}
    @Published var startWhenIdle: Bool { didSet { prefs.set(startWhenIdle, forKey: "startWhenIdle") } }
    @Published var mode: WatchMode { didSet {
        guard mode != oldValue else { return }
        let lastEnabled = mode == .off ? oldValue : mode
        if lastEnabled != .off { prefs.set(lastEnabled.rawValue, forKey: "lastWatchMode") }
        prefs.set(mode.rawValue, forKey: "mode")
        resetWatch()
    }}
    @Published var agentGrace: AgentGrace { didSet {
        guard agentGrace != oldValue else { return }
        prefs.set(agentGrace.rawValue, forKey: AgentGrace.preference)
        let now = Date()
        policy.changeGrace(to: agentGrace, at: now)
        refresh(at: now)
    }}
    @Published var keepDisplay: Bool { didSet { prefs.set(keepDisplay, forKey: "display"); refresh() } }
    @Published var protect: Bool { didSet {
        prefs.set(protect, forKey: "protect")
        nextPowerCheck = nil
        reconcilePower()
    }}
    @Published var companion: Bool { didSet { prefs.set(companion, forKey: "companion"); companionChanged?() } }
    @Published var extra: String { didSet {
        guard extra != oldValue else { return }
        prefs.set(extra, forKey: "extra")
        names = ProcessScanner.names(in: extra)
        resetWatch()
    }}
    var companionChanged: (() -> Void)?
    var appearanceChanged: (() -> Void)?
    var manual: Bool { end != nil || waiting }
    var active: Bool { hold != .none && error.isEmpty }
    var canExtend: Bool { policy.canExtend(at: Date()) }
    var selectedMinutes: Int? {
        if sessionLength == .custom { return (1...720).contains(customMinutes) ? customMinutes : nil }
        return sessionLength.rawValue
    }

    init(prefs: UserDefaults = .standard, initialNames: Set<String>? = nil,
         powerLimited: @escaping () -> Bool = { Mac.limitedPower },
         presenceScan: @escaping @Sendable (Set<String>) throws -> [String] = { try Mac.presentAgents(names: $0) }) {
        self.prefs = prefs
        self.powerLimited = powerLimited
        self.presenceScan = presenceScan
        let savedGrace = (prefs.object(forKey: AgentGrace.preference) as? Int).flatMap(AgentGrace.init(rawValue:)) ?? .standard
        agentGrace = savedGrace
        policy = WatchPolicy(grace: savedGrace)
        sessionLength = (prefs.object(forKey: "sessionLength") as? Int).flatMap(SessionLength.init(rawValue:)) ?? .short
        let savedMinutes = prefs.integer(forKey: "customMinutes")
        customMinutes = (1...720).contains(savedMinutes) ? savedMinutes : 45
        startWhenIdle = prefs.bool(forKey: "startWhenIdle")
        mode = WatchMode(rawValue: prefs.string(forKey: "mode") ?? "") ?? .off
        keepDisplay = prefs.bool(forKey: "display")
        protect = (prefs.object(forKey: "protect") as? Bool) ?? true
        companion = (prefs.object(forKey: "companion") as? Bool) ?? true
        let savedNames = prefs.string(forKey: "extra") ?? ""
        names = initialNames ?? ProcessScanner.names(in: savedNames)
        extra = savedNames
        lastSession = prefs.object(forKey: "lastDuration") as? Double
    }

    func launch() {
        guard !running else { return }
        running = true
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.timebaseChanged() }
        }
        clockObserver = NotificationCenter.default.addObserver(
            forName: .NSSystemClockDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.timebaseChanged() }
        }
        resetWatch()
    }

    func stop() {
        running = false
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        if let clockObserver { NotificationCenter.default.removeObserver(clockObserver) }
        wakeObserver = nil
        clockObserver = nil
        clock?.invalidate()
        clock = nil
        generation += 1
        nextSample = nil
        nextPowerCheck = nil
        scanner = ProcessScanner()
        policy = WatchPolicy(grace: agentGrace)
        if end != nil { end = nil }
        if waiting { waiting = false }
        if hold != .none { hold = .none }
        if !agents.isEmpty { agents = [] }
        if scanFailed { scanFailed = false }
        if limited { limited = false }
        if !error.isEmpty { error = "" }
        lease.release()
        recordEnd(at: Date())
        lastStatus = nil
    }

    func start(minutes: Int, delayed: Bool) {
        policy.start(minutes: minutes, now: Date(), waitForIdle: delayed)
        refresh()
    }
    func cancel() { policy.cancelManual(); refresh() }

    func toggleManualSession() {
        if manual { cancel() }
        else if let selectedMinutes { start(minutes: selectedMinutes, delayed: startWhenIdle) }
    }

    func addQuarterHour() {
        policy.addQuarterHour(now: Date())
        refresh()
    }

    func timebaseChanged() {
        // Foundation may have armed the timer against the pre-wake/clock-change
        // uptime. Reinstall it even if the intended wall-clock date is identical.
        clock?.invalidate()
        clock = nil
        resetWatch(preserveGrace: true)
    }

    private func resetWatch(preserveGrace: Bool = false) {
        generation += 1
        scanner = ProcessScanner()
        if !preserveGrace { policy.resetSignal() }
        if !agents.isEmpty { agents = [] }
        if scanFailed { scanFailed = false }
        nextPowerCheck = nil
        nextSample = running && mode != .off ? Date() : nil
        reconcilePower()
    }

    private func reconcilePower() {
        guard running, mode != .off else {
            if limited { limited = false }
            refresh()
            return
        }
        let now = Date()
        updatePower(at: now)
        if sampleTask == nil, !limited, (nextSample ?? now) <= now { beginSample(at: now) }
        refresh()
    }

    private func updatePower(at now: Date, force: Bool = false) {
        let paused: Bool
        if protect {
            guard force || (nextPowerCheck ?? now) <= now else { return }
            paused = powerLimited()
            nextPowerCheck = now.addingTimeInterval(Self.scanInterval)
        } else {
            paused = false
            nextPowerCheck = nil
        }
        guard limited != paused else { return }
        limited = paused
        generation += 1  // Drop any sample collected before the power transition.
        scanner = ProcessScanner()
        if !agents.isEmpty { agents = [] }
        if scanFailed { scanFailed = false }
        nextSample = paused ? nil : now
    }

    private func beginSample(at start: Date) {
        let version = generation
        let watched = names
        let selectedMode = mode
        let previous = scanner
        let presenceScan = self.presenceScan
        let startUptime = ProcessInfo.processInfo.systemUptime
        nextSample = start.addingTimeInterval(Self.scanInterval)
        // Transfer the last snapshot to a utility task. Only the compact result
        // is published on the main actor. At most one ps process is in flight.
        sampleTask = Task { [weak self] in
            let (updatedScanner, matches, failed) = await Task.detached(priority: .utility) {
                do {
                    if selectedMode == .presence {
                        return (ProcessScanner(), try presenceScan(watched), false)
                    }
                    var detector = previous
                    let matches = detector.sample(try Mac.sample(), names: watched, mode: selectedMode)
                    return (detector, matches, false)
                } catch {
                    return (ProcessScanner(), [String](), true)
                }
            }.value
            guard let self else { return }
            sampleTask = nil
            guard running else { return }
            let now = Date()
            let slow = ProcessInfo.processInfo.systemUptime - startUptime >= Self.scanInterval
            // The worker can finish while a due timer is still queued. Validate
            // power again before accepting a slow scan or an overdue cached read.
            if generation == version { updatePower(at: now, force: slow) }
            guard generation == version else { reconcilePower(); return }
            // ps can return long after the observed process has exited. Count
            // grace from scan start and discard expired rows and their CPU baseline.
            let current = policy.acceptsSignal(started: start, at: now)
            scanner = current ? updatedScanner : ProcessScanner()
            let liveMatches = current ? matches : []
            if agents != liveMatches { agents = liveMatches }
            if scanFailed != failed { scanFailed = failed }
            if slow { nextSample = now.addingTimeInterval(Self.scanInterval) }
            refresh(at: now, signalAt: liveMatches.isEmpty ? nil : start)
        }
    }

    private func schedule(_ deadline: Date?) {
        guard running else { return }
        if clock?.fireDate == deadline { return }
        clock?.invalidate()
        clock = nil
        guard let deadline else { return }
        let timer = Timer(fire: deadline, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.clock = nil
                self?.reconcilePower()
            }
        }
        // Keep policy deadlines precise; only allow coalescing on sampling ticks.
        if deadline == nextSample { timer.tolerance = 0.25 }
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }

    private func recordEnd(at date: Date) {
        guard let started = sessionBegan else { return }
        let duration = max(0, date.timeIntervalSince(started))
        lastSession = duration
        prefs.set(duration, forKey: "lastDuration")
        sessionBegan = nil
    }

    private func refresh(at date: Date = Date(), signalAt: Date? = nil) {
        let idle = policy.pendingMinutes == nil ? 0 :
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .init(rawValue: ~0)!)
        let signaled = !agents.isEmpty && mode != .off
        let desired = policy.tick(now: date, idle: idle, mode: mode, signalAt: signalAt, protected: limited)
        let ok = lease.apply(awake: desired != .none, display: keepDisplay)
        let report = ok ? "" : tr("macOS declined the power assertion.", "macOS 未能建立唤醒请求。")
        if error != report { error = report }
        let next: Hold = desired == .grace && signaled ? .agents : desired
        if hold != next { hold = next }
        if end != policy.manualUntil { end = policy.manualUntil }
        let pending = policy.pendingMinutes != nil
        if waiting != pending { waiting = pending }
        if active, sessionBegan == nil { sessionBegan = date }
        if !active { recordEnd(at: date) }
        let status = MenuStatus(hold: hold, error: error, end: end, waiting: waiting, limited: limited, mode: mode, grace: agentGrace, agents: agents)
        if status != lastStatus {
            lastStatus = status
            appearanceChanged?()
        }
        var nextWatch = sampleTask == nil && !limited ? nextSample : nil
        if let powerCheck = nextPowerCheck, nextWatch.map({ powerCheck < $0 }) ?? true { nextWatch = powerCheck }
        let deadline = policy.nextWake(at: date, idle: idle, nextSample: nextWatch, retryAssertion: !ok)
        schedule(deadline)
    }

    var headline: String {
        if !error.isEmpty { return tr("Power request failed", "唤醒请求失败") }
        switch hold {
        case .manual: return tr("Lamp is lit", "守候灯已点亮")
        case .agents: return tr("On agent watch", "正在为 Agent 守候")
        case .grace: return tr("Winding down", "正在收尾")
        case .none: return waiting ? tr("Waiting for quiet", "等待空闲") : tr("Lamp is resting", "守候灯休息中")
        }
    }

    var detail: String {
        if !error.isEmpty { return error }
        switch hold {
        case .manual:
            if let end, end != .distantFuture {
                return tr("Until ", "守候至 ") + end.formatted(date: .omitted, time: .shortened)
            }
            return tr("Until you end the session", "手动结束后熄灯")
        case .agents: return agents.joined(separator: " · ")
        case .grace: return tr("Holding for " + agentGrace.durationLabel + " after the last signal",
                               "最后一次信号后继续守候 " + agentGrace.durationLabel)
        case .none:
            if waiting { return tr("Starts after 5 minutes without input", "连续 5 分钟无输入后开始") }
            if limited { return tr("Agent watch paused for power or heat", "电量或温度保护已暂停自动守候") }
            return mode == .off ? tr("Mac follows its sleep settings", "Mac 遵循系统休眠设置") : tr("Listening for coding agents", "正在留意编程 Agent")
        }
    }
}
