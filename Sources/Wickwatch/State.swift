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

extension SessionLength {
    var shortTitle: String {
        switch self {
        case .thirty: return tr("30m", "30分")
        case .hour: return tr("60m", "60分")
        case .twoHours: return tr("120m", "120分")
        case .unlimited: return "∞"
        case .custom: return tr("Custom", "自定义")
        }
    }

    var menuTitle: String {
        switch self {
        case .thirty: return tr("30 minutes", "30 分钟")
        case .hour: return tr("60 minutes", "60 分钟")
        case .twoHours: return tr("120 minutes", "120 分钟")
        case .unlimited: return tr("Unlimited (♾️)", "不限时 (♾️)")
        case .custom: return tr("Custom", "自定义")
        }
    }
}

enum SessionScene: CaseIterable {
    case presentation, background

    var title: String {
        switch self {
        case .presentation: return tr("Present for 1 hour", "演示 1 小时")
        case .background: return tr("Background task for 2 hours", "后台任务 2 小时")
        }
    }
}

/// The timer uses wall time; elapsed scan latency uses monotonic time even when the wall clock changes.
struct ScanInstant {
    let date: Date
    let uptime: TimeInterval

    static var current: Self { Self(date: Date(), uptime: ProcessInfo.processInfo.systemUptime) }
}

@MainActor
final class LampState: ObservableObject {
    let prefs: UserDefaults
    let triggers: SmartTriggerMonitor
    private let lease = PowerLease()
    private var policy: WatchPolicy
    private var scanner = ProcessScanner()
    private(set) var clock: Timer?
    private static let scanInterval: TimeInterval = 3
    private let scanTime: () -> ScanInstant
    private let powerLimited: (Int) -> Bool
    private let presenceScan: @Sendable (Set<String>) throws -> [String]
    private var nextSample: Date?
    private var nextPowerCheck: Date?
    private(set) var sampleTask: Task<Void, Never>?
    private var names: Set<String>
    private var running = false
    private var sleeping = false
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var dayObserver: NSObjectProtocol?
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
        let idleMinutes: Int
        let agents: [String]
        let triggerSummary: String
        let showMenuCountdown: Bool
    }

    @Published private(set) var automaticPausedUntil: Date?
    @Published private(set) var scene: SessionScene?
    @Published private(set) var watchReasons: [String] = []
    @Published private(set) var remindersEnabled: Bool
    @Published private(set) var reminderMessage = ""
    private var makeReminderDelivery: (@MainActor () -> any SessionReminderDelivery)?
    private var reminders: SessionReminders?
    private(set) var reminderPermissionRequest: Task<Void, Never>?
    private var reminderAuthorized = false

    var effectiveCompanion: Bool { companion && scene != .presentation }
    var effectiveKeepDisplay: Bool {
        switch scene {
        case .presentation: return true
        case .background: return false
        case nil: return keepDisplay
        }
    }

    var automaticReasons: [String] {
        guard automaticPausedUntil == nil, !limited else { return [] }
        var reasons = triggers.activeReasons
        if mode != .off, policy.lastSignal != nil {
            if agents.isEmpty {
                reasons.append(tr("Agent grace period", "Agent 收尾期"))
            } else {
                reasons.append("Agent · " + agents.joined(separator: ", "))
            }
        }
        return reasons
    }

    private var generation = 0
    @Published private(set) var sessionBegan: Date?
    private(set) var watchHistory: WatchHistory
    @Published private(set) var hold: Hold = .none
    @Published private(set) var agents = [String]()
    @Published private(set) var limited = false
    @Published private(set) var error = ""
    @Published private(set) var scanFailed = false
    @Published private(set) var end: Date?
    @Published private(set) var manualStarted: Date?
    @Published private(set) var waiting = false
    var scheduledWake: Date? { clock?.fireDate }
    @Published private(set) var lastSession: TimeInterval?
    @Published private(set) var dailyStats: DailyWatchStats
    @Published var sessionLength: SessionLength { didSet { prefs.set(sessionLength.rawValue, forKey: "sessionLength") } }
    @Published var customMinutes: Int { didSet {
        if (1...720).contains(customMinutes) { prefs.set(customMinutes, forKey: "customMinutes") }
    }}
    static let idleChoices = [1, 2, 4, 5, 10, 15]
    static let batteryChoices = [10, 15, 20, 25, 30, 40, 50]

    @Published var idleMinutes: Int { didSet {
        guard Self.idleChoices.contains(idleMinutes) else { return }
        prefs.set(idleMinutes, forKey: "idleMinutes")
        policy.idleThreshold = TimeInterval(idleMinutes) * 60
        refresh()
    }}
    @Published var batteryThreshold: Int { didSet {
        guard Self.batteryChoices.contains(batteryThreshold) else { return }
        prefs.set(batteryThreshold, forKey: "batteryThreshold")
        nextPowerCheck = nil
        reconcilePower()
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
    @Published var showMenuCountdown: Bool { didSet {
        prefs.set(showMenuCountdown, forKey: "showMenuCountdown")
        appearanceChanged?()
    }}
    @Published var extra: String { didSet {
        guard extra != oldValue else { return }
        prefs.set(extra, forKey: "extra")
        names = ProcessScanner.names(in: extra)
        resetWatch()
    }}
    var companionChanged: (() -> Void)?
    var appearanceChanged: (() -> Void)?
    var onSessionEnded: (() -> Void)?
    var manual: Bool { end != nil || waiting }
    var manualUsesDeadline: Bool { policy.manualUsesDeadline }
    var active: Bool { hold != .none && error.isEmpty }
    var canExtend: Bool { policy.canExtend(at: Date()) }
    var selectedMinutes: Int? {
        if sessionLength == .custom { return (1...720).contains(customMinutes) ? customMinutes : nil }
        return sessionLength.rawValue
    }

    private var needsAutomaticWatch: Bool {
        automaticPausedUntil == nil && (mode != .off || triggers.isTriggered)
    }

    init(prefs: UserDefaults = .standard, initialNames: Set<String>? = nil,
         triggers: SmartTriggerMonitor? = nil,
         scanTime: @escaping () -> ScanInstant = { .current },
         powerLimited: @escaping (Int) -> Bool = { Mac.limitedPower(at: $0) },
         presenceScan: @escaping @Sendable (Set<String>) throws -> [String] = { try Mac.presentAgents(names: $0) }) {
        self.prefs = prefs
        remindersEnabled = prefs.bool(forKey: "sessionEndReminder")
        if let until = prefs.object(forKey: "pauseAutomaticUntil") as? Date {
            if until > Date() { automaticPausedUntil = until }
            else { prefs.removeObject(forKey: "pauseAutomaticUntil") }
        }
        self.triggers = triggers ?? SmartTriggerMonitor(prefs: prefs)
        self.scanTime = scanTime
        self.powerLimited = powerLimited
        self.presenceScan = presenceScan
        let savedGrace = (prefs.object(forKey: AgentGrace.preference) as? Int).flatMap(AgentGrace.init(rawValue:)) ?? .standard
        agentGrace = savedGrace
        let savedIdle = prefs.integer(forKey: "idleMinutes")
        let idle = Self.idleChoices.contains(savedIdle) ? savedIdle : 5
        idleMinutes = idle
        let savedBattery = prefs.integer(forKey: "batteryThreshold")
        batteryThreshold = Self.batteryChoices.contains(savedBattery) ? savedBattery : 20
        policy = WatchPolicy(grace: savedGrace, idleMinutes: idle)
        if let rawLength = prefs.object(forKey: "sessionLength") as? Int {
            sessionLength = SessionLength.fromPreference(rawLength)
        } else {
            sessionLength = .thirty
        }
        let savedMinutes = prefs.integer(forKey: "customMinutes")
        customMinutes = (1...720).contains(savedMinutes) ? savedMinutes : 45
        startWhenIdle = prefs.bool(forKey: "startWhenIdle")
        mode = WatchMode(rawValue: prefs.string(forKey: "mode") ?? "") ?? .off
        keepDisplay = prefs.bool(forKey: "display")
        protect = (prefs.object(forKey: "protect") as? Bool) ?? true
        companion = (prefs.object(forKey: "companion") as? Bool) ?? true
        showMenuCountdown = prefs.bool(forKey: "showMenuCountdown")
        let savedNames = prefs.string(forKey: "extra") ?? ""
        names = initialNames ?? ProcessScanner.names(in: savedNames)
        extra = savedNames
        lastSession = prefs.object(forKey: "lastDuration") as? Double
        dailyStats = DailyWatchStats.load(from: prefs)
        watchHistory = WatchHistory(prefs: prefs)

        self.triggers.onTriggerChanged = { [weak self] in
            self?.reconcilePower()
        }
        self.triggers.onUnplugged = { [weak self] in
            guard let self, self.manual else { return }
            self.cancel()
        }
    }

    /// Called only by the desktop app, before launch. No notification center is constructed until opted in.
    func prepareSessionReminders(using make: @escaping @MainActor () -> any SessionReminderDelivery = { MacSessionReminderDelivery() }) {
        makeReminderDelivery = make
        if remindersEnabled { configureReminders(requestPermission: false) }
    }

    func setRemindersEnabled(_ enabled: Bool) {
        guard remindersEnabled != enabled else { return }
        if enabled, makeReminderDelivery == nil {
            reminderMessage = tr("Open the installed app to enable notifications.", "请在已安装的应用中开启通知。")
            return
        }
        reminderPermissionRequest?.cancel()
        reminderAuthorized = false
        remindersEnabled = enabled
        reminderMessage = ""
        if enabled {
            configureReminders(requestPermission: true)
        } else {
            prefs.removeObject(forKey: "sessionEndReminder")
            reminders?.setDeadline(nil)
            reminders = nil
        }
    }

    private func configureReminders(requestPermission: Bool) {
        guard let makeReminderDelivery else { return }
        let delivery = makeReminderDelivery()
        let scheduler = SessionReminders(delivery: delivery, onExtend: { [weak self] deadline in
            guard let self, self.active, self.canExtend, self.end == deadline else { return }
            self.extend(by: 15)
        }, onError: { [weak self] message in self?.reminderMessage = message })
        reminders = scheduler
        reminderPermissionRequest = Task { [weak self] in
            do {
                let allowed = try await delivery.isAllowed(requestIfNeeded: requestPermission)
                guard !Task.isCancelled, let self, self.reminders === scheduler else { return }
                self.reminderAuthorized = allowed
                self.remindersEnabled = allowed
                self.prefs.set(allowed, forKey: "sessionEndReminder")
                if allowed {
                    scheduler.setDeadline(self.active ? self.end : nil)
                } else {
                    self.reminderMessage = tr("Allow Wickwatch notifications in System Settings → Notifications.",
                                              "请在「系统设置 → 通知」中允许 Wickwatch 通知。")
                    self.reminders = nil
                }
            } catch {
                guard !Task.isCancelled, let self, self.reminders === scheduler else { return }
                self.reminderAuthorized = false
                self.remindersEnabled = false
                self.prefs.removeObject(forKey: "sessionEndReminder")
                self.reminderMessage = error.localizedDescription
                self.reminders = nil
            }
        }
    }

    func launch() {
        guard !running else { return }
        running = true
        triggers.start()
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.sleeping = true
                self.recordEnd(at: Date())
            }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.sleeping = false
                self?.timebaseChanged()
            }
        }
        dayObserver = NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.watchHistory.prune(in: self.prefs, asOf: Date())
                self.dailyStats = DailyWatchStats.load(from: self.prefs)
            }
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
        triggers.stop()
        reminderPermissionRequest?.cancel()
        reminderPermissionRequest = nil
        reminderAuthorized = false
        reminders?.setDeadline(nil)
        reminders = nil
        makeReminderDelivery = nil
        if scene != nil { scene = nil }
        if !watchReasons.isEmpty { watchReasons = [] }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        if let sleepObserver { NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver) }
        if let dayObserver { NotificationCenter.default.removeObserver(dayObserver) }
        if let clockObserver { NotificationCenter.default.removeObserver(clockObserver) }
        wakeObserver = nil
        sleepObserver = nil
        dayObserver = nil
        sleeping = false
        clockObserver = nil
        clock?.invalidate()
        clock = nil
        generation += 1
        nextSample = nil
        nextPowerCheck = nil
        scanner = ProcessScanner()
        policy = WatchPolicy(grace: agentGrace, idleMinutes: idleMinutes)
        if end != nil { end = nil }
        if manualStarted != nil { manualStarted = nil }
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

    func start(until deadline: Date) {
        let now = Date()
        guard deadline > now else { return }
        policy.start(until: deadline, now: now)
        refresh(at: now)
    }

    func startScene(_ selected: SessionScene) {
        setScene(selected)
        policy.start(minutes: selected == .presentation ? 60 : 120, now: Date(), waitForIdle: false)
        refresh()
    }

    private func setScene(_ value: SessionScene?) {
        guard scene != value else { return }
        let wasVisible = effectiveCompanion
        scene = value
        if effectiveCompanion != wasVisible { companionChanged?() }
    }

    func pauseAutomatic(until date: Date?) {
        let deadline = date.flatMap { $0 > Date() ? $0 : nil }
        guard automaticPausedUntil != deadline else { return }
        automaticPausedUntil = deadline
        if let deadline { prefs.set(deadline, forKey: "pauseAutomaticUntil") }
        else { prefs.removeObject(forKey: "pauseAutomaticUntil") }
        triggers.evaluate(notify: false)
        resetWatch()
    }

    func start(minutes: Int, delayed: Bool) {
        setScene(nil)
        policy.start(minutes: minutes, now: Date(), waitForIdle: delayed)
        refresh()
    }

    func cancel() { policy.cancelManual(); refresh() }

    func toggleManualSession() {
        if manual { cancel() }
        else if let selectedMinutes { start(minutes: selectedMinutes, delayed: startWhenIdle) }
    }

    /// Select a duration preset. If a manual session is already lit or waiting, reschedule it live without extinguishing.
    func selectDuration(_ length: SessionLength) {
        if sessionLength != length { sessionLength = length }
        guard manual else { return }
        guard let minutes = selectedMinutes else { return }
        policy.rescheduleManual(minutes: minutes, now: Date())
        refresh()
    }

    /// Start a manual session with the given preset if resting, or live-switch duration if already lit.
    func activateOrSwitchDuration(_ length: SessionLength) {
        if sessionLength != length { sessionLength = length }
        guard let minutes = selectedMinutes else { return }
        if manual {
            policy.rescheduleManual(minutes: minutes, now: Date())
            refresh()
        } else {
            start(minutes: minutes, delayed: startWhenIdle)
        }
    }

    /// Update custom minutes and immediately apply to a running/pending manual session if active.
    func applyCustomMinutes(_ minutes: Int) {
        guard (1...720).contains(minutes) else { return }
        if customMinutes != minutes { customMinutes = minutes }
        if sessionLength != .custom { sessionLength = .custom }
        if manual {
            policy.rescheduleManual(minutes: minutes, now: Date())
            refresh()
        }
    }

    func extend(by minutes: Int) {
        policy.extend(minutes: minutes, now: Date())
        refresh()
    }

    func addQuarterHour() {
        extend(by: 15)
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
        nextSample = running && automaticPausedUntil == nil && mode != .off ? scanTime().date : nil
        reconcilePower()
    }

    private func reconcilePower() {
        let instant = scanTime()
        let now = instant.date
        if let deadline = automaticPausedUntil, deadline <= now {
            automaticPausedUntil = nil
            prefs.removeObject(forKey: "pauseAutomaticUntil")
            triggers.evaluate(notify: false)
        }
        guard running, needsAutomaticWatch else {
            nextPowerCheck = nil
            if limited { limited = false }
            refresh(at: now)
            return
        }
        updatePower(at: now)
        if mode != .off, sampleTask == nil, !limited, (nextSample ?? now) <= now { beginSample(at: instant) }
        refresh(at: now)
    }

    private func updatePower(at now: Date, force: Bool = false) {
        let paused: Bool
        if protect {
            guard force || (nextPowerCheck ?? now) <= now else { return }
            paused = powerLimited(batteryThreshold)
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
        nextSample = (paused || mode == .off) ? nil : now
    }

    private func beginSample(at instant: ScanInstant) {
        let start = instant.date
        let version = generation
        let watched = names
        let selectedMode = mode
        let previous = scanner
        let presenceScan = self.presenceScan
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
            let completion = scanTime()
            let now = completion.date
            let slow = completion.uptime - instant.uptime >= Self.scanInterval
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
        dailyStats = DailyWatchStats.record(start: started, end: date, in: prefs)
        watchHistory.record(start: started, end: date, in: prefs)
        sessionBegan = nil
    }

    private func refresh(at date: Date = Date(), signalAt: Date? = nil) {
        let wasActive = active
        let idle = policy.pendingMinutes == nil ? 0 :
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .init(rawValue: ~0)!)
        let signaled = !agents.isEmpty && mode != .off
        let desired = policy.tick(
            now: date,
            idle: idle,
            mode: automaticPausedUntil == nil ? mode : .off,
            signalAt: signalAt,
            protected: limited || automaticPausedUntil != nil,
            triggerActive: triggers.isTriggered
        )
        if policy.manualUntil == nil { setScene(nil) }
        let ok = lease.apply(awake: desired != .none, display: effectiveKeepDisplay)
        let report = ok ? "" : tr("macOS declined the power assertion.", "macOS 未能建立唤醒请求。")
        if error != report { error = report }
        let next: Hold = desired == .grace && signaled ? .agents : desired
        if hold != next { hold = next }
        if end != policy.manualUntil { end = policy.manualUntil }
        if manualStarted != policy.manualStarted { manualStarted = policy.manualStarted }
        let pending = policy.pendingMinutes != nil
        var reasons = automaticReasons
        if desired == .manual {
            let manualReason: String
            if let scene {
                manualReason = scene == .presentation ? tr("Presentation", "演示守候") : tr("Background task", "后台任务守候")
            } else {
                manualReason = tr("Manual session", "手动守候")
            }
            reasons.insert(manualReason, at: 0)
        }
        if watchReasons != reasons { watchReasons = reasons }
        if reminderAuthorized { reminders?.setDeadline(active ? end : nil) }
        if waiting != pending { waiting = pending }
        if active, !sleeping, sessionBegan == nil { sessionBegan = date }
        if !active {
            recordEnd(at: date)
            if wasActive { onSessionEnded?() }
        }
        let status = MenuStatus(
            hold: hold, error: error, end: end, waiting: waiting, limited: limited,
            mode: mode, grace: agentGrace, idleMinutes: idleMinutes, agents: agents,
            triggerSummary: triggers.triggerSummary, showMenuCountdown: showMenuCountdown
        )
        if status != lastStatus {
            lastStatus = status
            appearanceChanged?()
        }
        var nextWatch = automaticPausedUntil == nil && mode != .off && sampleTask == nil && !limited ? nextSample : nil
        if let powerCheck = nextPowerCheck, needsAutomaticWatch,
           nextWatch.map({ powerCheck < $0 }) ?? true {
            nextWatch = powerCheck
        }
        if let resume = automaticPausedUntil, nextWatch.map({ resume < $0 }) ?? true { nextWatch = resume }
        schedule(policy.nextWake(at: date, idle: idle, nextSample: nextWatch, retryAssertion: !ok))
    }

    var headline: String {
        if !error.isEmpty { return tr("Power request failed", "唤醒请求失败") }
        switch hold {
        case .manual: return tr("Lamp is lit", "守候灯已点亮")
        case .agents: return tr("On agent watch", "正在为 Agent 守候")
        case .grace: return tr("Winding down", "正在收尾")
        case .trigger: return tr("Smart trigger active", "智能触发守候中")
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
        case .trigger: return triggers.triggerSummary
        case .none:
            if waiting {
                let duration = idleMinutes == 1 ? "1 minute" : "\(idleMinutes) minutes"
                return tr("Starts after " + duration + " without input", "连续 \(idleMinutes) 分钟无输入后开始")
            }
            if limited { return tr("Auto watch paused for power or heat", "电量或温度保护已暂停自动守候") }
            if mode != .off { return tr("Listening for coding agents", "正在留意编程 Agent") }
            if !triggers.watchedApps.isEmpty || triggers.keepAwakeOnAC {
                return tr("Smart triggers armed", "智能触发器已就绪")
            }
            return tr("Mac follows its sleep settings", "Mac 遵循系统休眠设置")
        }
    }
}
