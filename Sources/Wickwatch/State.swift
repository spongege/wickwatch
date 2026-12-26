import AppKit
import SwiftUI

@MainActor
final class LampState: ObservableObject {
    let prefs: UserDefaults
    private let lease = PowerLease()
    private var policy = WatchPolicy()
    private var scanner = ProcessScanner()
    private var clock: Timer?
    private var sampling = false
    private var generation = 0
    private var sessionBegan: Date?
    @Published private(set) var hold: Hold = .none
    @Published private(set) var agents = [String]()
    @Published private(set) var limited = false
    @Published private(set) var error = ""
    @Published private(set) var scanFailed = false
    @Published private(set) var now = Date()
    @Published private(set) var lastSession: TimeInterval?
    @Published var sessionLength: SessionLength { didSet { prefs.set(sessionLength.rawValue, forKey: "sessionLength") } }
    @Published var customMinutes: Int { didSet {
        if (1...720).contains(customMinutes) { prefs.set(customMinutes, forKey: "customMinutes") }
    }}
    @Published var startWhenIdle: Bool { didSet { prefs.set(startWhenIdle, forKey: "startWhenIdle") } }
    @Published var mode: WatchMode { didSet {
        let lastEnabled = mode == .off ? oldValue : mode
        if lastEnabled != .off { prefs.set(lastEnabled.rawValue, forKey: "lastWatchMode") }
        prefs.set(mode.rawValue, forKey: "mode")
        resetWatch()
    }}
    @Published var keepDisplay: Bool { didSet { prefs.set(keepDisplay, forKey: "display"); refresh() } }
    @Published var protect: Bool { didSet { prefs.set(protect, forKey: "protect"); refresh() } }
    @Published var companion: Bool { didSet { prefs.set(companion, forKey: "companion"); companionChanged?() } }
    @Published var extra: String { didSet {
        prefs.set(extra, forKey: "extra")
        resetWatch()
    }}
    var companionChanged: (() -> Void)?
    var appearanceChanged: (() -> Void)?
    var end: Date? { policy.manualUntil }
    var waiting: Bool { policy.pendingMinutes != nil }
    var manual: Bool { end != nil || waiting }
    var active: Bool { hold != .none && error.isEmpty }
    var canExtend: Bool { policy.canExtend(at: now) }
    var selectedMinutes: Int? {
        if sessionLength == .custom { return (1...720).contains(customMinutes) ? customMinutes : nil }
        return sessionLength.rawValue
    }

    init(prefs: UserDefaults = .standard) {
        self.prefs = prefs
        sessionLength = (prefs.object(forKey: "sessionLength") as? Int).flatMap(SessionLength.init(rawValue:)) ?? .short
        let savedMinutes = prefs.integer(forKey: "customMinutes")
        customMinutes = (1...720).contains(savedMinutes) ? savedMinutes : 45
        startWhenIdle = prefs.bool(forKey: "startWhenIdle")
        mode = WatchMode(rawValue: prefs.string(forKey: "mode") ?? "") ?? .off
        keepDisplay = prefs.bool(forKey: "display")
        protect = (prefs.object(forKey: "protect") as? Bool) ?? true
        companion = (prefs.object(forKey: "companion") as? Bool) ?? true
        extra = prefs.string(forKey: "extra") ?? ""
        lastSession = prefs.object(forKey: "lastDuration") as? Double
    }

    func launch() {
        pulse()
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pulse() }
        }
        timer.tolerance = 0.35
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }

    func stop() {
        clock?.invalidate()
        generation += 1
        lease.release()
        recordEnd(at: Date())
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

    private func resetWatch() {
        generation += 1
        scanner = ProcessScanner()
        policy.resetSignal()
        agents = []
        scanFailed = false
        pulse()
    }

    private func pulse() {
        refresh()
        guard mode != .off, !sampling else { return }
        sampling = true
        let version = generation
        let names = Set(ProcessScanner.known + extra.lowercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
        Task {
            let result = await Task.detached(priority: .utility) { try? Mac.sample() }.value
            sampling = false
            guard generation == version else { return }
            scanFailed = result == nil
            if let result { agents = scanner.sample(result, names: names, mode: mode) }
            else { agents = []; scanner = ProcessScanner() }
            refresh(freshSample: true)
        }
    }

    private func recordEnd(at date: Date) {
        guard let started = sessionBegan else { return }
        let duration = max(0, date.timeIntervalSince(started))
        lastSession = duration
        prefs.set(duration, forKey: "lastDuration")
        sessionBegan = nil
    }

    private func refresh(freshSample: Bool = false) {
        let date = Date()
        now = date
        limited = mode != .off && protect && Mac.limitedPower
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .init(rawValue: ~0)!)
        let signaled = !agents.isEmpty && mode != .off
        let desired = policy.tick(now: date, idle: idle, mode: mode, signal: freshSample && signaled, protected: limited)
        let ok = lease.apply(awake: desired != .none, display: keepDisplay)
        error = ok ? "" : tr("macOS declined the power assertion.", "macOS 未能建立唤醒请求。")
        let next: Hold = desired == .grace && signaled ? .agents : desired
        if hold != next { hold = next }
        if active, sessionBegan == nil { sessionBegan = date }
        if !active { recordEnd(at: date) }
        appearanceChanged?()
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
        case .grace: return tr("90-second handoff between jobs", "为下一项任务保留 90 秒")
        case .none:
            if waiting { return tr("Starts after 5 minutes without input", "连续 5 分钟无输入后开始") }
            if limited { return tr("Agent watch paused for power or heat", "电量或温度保护已暂停自动守候") }
            return mode == .off ? tr("Mac follows its sleep settings", "Mac 遵循系统休眠设置") : tr("Listening for coding agents", "正在留意编程 Agent")
        }
    }
}
