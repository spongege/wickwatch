import AppKit
import Foundation
import IOKit.ps

struct WatchedApp: Codable, Identifiable, Equatable, Hashable {
    let bundleID: String
    let name: String
    var id: String { bundleID }
}

/// An instance, rather than a bundle preference: reopening the same app must not renew a one-off watch.
struct RunningAppChoice: Identifiable, Equatable {
    let pid: pid_t
    let launchedAt: Date?
    let name: String

    var id: pid_t { pid }

    func matches(_ other: Self) -> Bool { pid == other.pid && launchedAt == other.launchedAt }
}

private final class PowerCallbackBox {
    weak var owner: SmartTriggerMonitor?
}

private let powerSourceCallback: IOPowerSourceCallbackType = { context in
    guard let context else { return }
    let box = Unmanaged<PowerCallbackBox>.fromOpaque(context).takeUnretainedValue()
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            box.owner?.powerSourceDidChange()
        }
    }
}

@MainActor
final class SmartTriggerMonitor: ObservableObject {
    private enum Key {
        static let watchedApps = "smartTrigger.watchedApps"
        static let keepAwakeOnAC = "smartTrigger.keepAwakeOnAC"
        static let endManualOnUnplug = "smartTrigger.endManualOnUnplug"
    }

    private struct ActiveSources: Equatable {
        var apps: [String] = []
        var oneOff: RunningAppChoice?
        var ac = false
    }

    // A preference's didSet already sees its new value. Compare against the
    // previous evaluation so a rule edit and a hardware event behave the same.
    private var lastSources = ActiveSources()
    let prefs: UserDefaults
    private let readACPower: @MainActor () -> Bool
    private let readRunningBundleIDs: @MainActor () -> Set<String>
    private let readRunningApps: @MainActor () -> [RunningAppChoice]
    private var running = false
    private var launchObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?
    private var powerSource: CFRunLoopSource?
    private let callbackBox = PowerCallbackBox()

    @Published private(set) var watchedApps: [WatchedApp] = []
    @Published private(set) var followedApp: RunningAppChoice?
    @Published private(set) var activeAppNames: [String] = []
    @Published private(set) var isOnACPower = true

    @Published var keepAwakeOnAC: Bool {
        didSet {
            guard keepAwakeOnAC != oldValue else { return }
            prefs.set(keepAwakeOnAC, forKey: Key.keepAwakeOnAC)
            reconcileObservers()
            evaluate()
        }
    }

    @Published var endManualOnUnplug: Bool {
        didSet {
            guard endManualOnUnplug != oldValue else { return }
            prefs.set(endManualOnUnplug, forKey: Key.endManualOnUnplug)
            reconcileObservers()
        }
    }

    var onTriggerChanged: (() -> Void)?
    var onUnplugged: (() -> Void)?

    var isTriggered: Bool {
        followedApp != nil || !activeAppNames.isEmpty || (keepAwakeOnAC && isOnACPower)
    }

    var triggerSummary: String { activeReasons.joined(separator: " · ") }

    var activeReasons: [String] {
        var parts = activeAppNames
        if let followedApp { parts.append(tr("This run: ", "仅本次：") + followedApp.name) }
        if keepAwakeOnAC && isOnACPower {
            parts.append(tr("AC power", "已接通电源"))
        }
        return parts
    }

    init(
        prefs: UserDefaults = .standard,
        readACPower: (@MainActor () -> Bool)? = nil,
        readRunningBundleIDs: (@MainActor () -> Set<String>)? = nil,
        readRunningApps: (@MainActor () -> [RunningAppChoice])? = nil
    ) {
        self.prefs = prefs
        self.readACPower = readACPower ?? { SmartTriggerMonitor.systemIsOnACPower() }
        self.readRunningBundleIDs = readRunningBundleIDs ?? { SmartTriggerMonitor.systemRunningBundleIDs() }
        self.readRunningApps = readRunningApps ?? { SmartTriggerMonitor.systemRunningApps() }
        keepAwakeOnAC = prefs.bool(forKey: Key.keepAwakeOnAC)
        endManualOnUnplug = prefs.bool(forKey: Key.endManualOnUnplug)
        if let data = prefs.data(forKey: Key.watchedApps),
           let decoded = try? JSONDecoder().decode([WatchedApp].self, from: data) {
            watchedApps = decoded
        }
        callbackBox.owner = self
        evaluate(notify: false)
    }

    deinit {
        if let powerSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .commonModes)
        }
    }

    func start() {
        guard !running else { return }
        running = true
        reconcileObservers()
        evaluate(notify: false)
    }

    func stop() {
        running = false
        removeWorkspaceObservers()
        removePowerObserver()
        if followedApp != nil { followedApp = nil }
    }

    func runningAppsForFollowing() -> [RunningAppChoice] {
        readRunningApps().sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func followOnce(_ choice: RunningAppChoice) {
        guard followedApp?.matches(choice) != true,
              readRunningApps().contains(where: { $0.matches(choice) }) else { return }
        followedApp = choice
        reconcileObservers()
        // Catch exits in the interval between showing the picker and installing the observer.
        evaluate()
    }

    func endFollowingOnce() {
        guard followedApp != nil else { return }
        followedApp = nil
        reconcileObservers()
        evaluate()
    }

    func addWatchedApp(_ app: WatchedApp) {
        let trimmedID = app.bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = app.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty, !trimmedName.isEmpty,
              !watchedApps.contains(where: { $0.bundleID == trimmedID }) else { return }
        watchedApps.append(WatchedApp(bundleID: trimmedID, name: trimmedName))
        watchedApps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        saveWatchedApps()
        reconcileObservers()
        evaluate()
    }

    func removeWatchedApp(bundleID: String) {
        let before = watchedApps.count
        watchedApps.removeAll { $0.bundleID == bundleID }
        guard watchedApps.count != before else { return }
        saveWatchedApps()
        reconcileObservers()
        evaluate()
    }

    func runningUserApps() -> [WatchedApp] {
        let selfID = Bundle.main.bundleIdentifier
        let existing = Set(watchedApps.map(\.bundleID))
        var seen = Set<String>()
        var result = [WatchedApp]()
        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular,
                  let id = app.bundleIdentifier,
                  id != selfID,
                  !existing.contains(id),
                  seen.insert(id).inserted else { continue }
            let name = app.localizedName ?? id
            result.append(WatchedApp(bundleID: id, name: name))
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func powerSourceDidChange() { evaluate() }

    func evaluate(notify: Bool = true) {
        if let followedApp, !readRunningApps().contains(where: { $0.matches(followedApp) }) {
            self.followedApp = nil
            reconcileObservers()
        }
        if watchedApps.isEmpty {
            if !activeAppNames.isEmpty { activeAppNames = [] }
        } else {
            let live = readRunningBundleIDs()
            let matched = watchedApps.filter { live.contains($0.bundleID) }.map(\.name)
            if activeAppNames != matched { activeAppNames = matched }
        }
        let acNow = readACPower()
        let endOnUnplug = isOnACPower && !acNow && endManualOnUnplug
        if isOnACPower != acNow { isOnACPower = acNow }
        let sources = ActiveSources(apps: activeAppNames, oneOff: followedApp, ac: keepAwakeOnAC && acNow)
        let changed = sources != lastSources
        if changed { lastSources = sources }
        if notify && endOnUnplug { onUnplugged?() }
        if notify && changed { onTriggerChanged?() }
    }

    private func saveWatchedApps() {
        if let data = try? JSONEncoder().encode(watchedApps) {
            prefs.set(data, forKey: Key.watchedApps)
        }
    }

    private func reconcileObservers() {
        guard running else { return }
        if watchedApps.isEmpty && followedApp == nil {
            removeWorkspaceObservers()
        } else if launchObserver == nil {
            let center = NSWorkspace.shared.notificationCenter
            launchObserver = center.addObserver(
                forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.evaluate() }
            }
            terminateObserver = center.addObserver(
                forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.evaluate() }
            }
        }

        if keepAwakeOnAC || endManualOnUnplug {
            if powerSource == nil {
                let context = Unmanaged.passUnretained(callbackBox).toOpaque()
                if let source = IOPSNotificationCreateRunLoopSource(powerSourceCallback, context)?.takeRetainedValue() {
                    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
                    powerSource = source
                }
            }
        } else {
            removePowerObserver()
        }
    }

    private func removeWorkspaceObservers() {
        let center = NSWorkspace.shared.notificationCenter
        if let launchObserver { center.removeObserver(launchObserver) }
        if let terminateObserver { center.removeObserver(terminateObserver) }
        launchObserver = nil
        terminateObserver = nil
    }

    private func removePowerObserver() {
        if let powerSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .commonModes)
            self.powerSource = nil
        }
    }

    static func systemIsOnACPower() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return true }
        let type = IOPSGetProvidingPowerSourceType(info)?.takeRetainedValue() as String?
        if let type { return type == kIOPMACPowerKey }
        return true
    }

    private static func systemRunningApps() -> [RunningAppChoice] {
        let selfID = Bundle.main.bundleIdentifier
        return NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, !app.isTerminated,
                  let id = app.bundleIdentifier, id != selfID else { return nil }
            return RunningAppChoice(pid: app.processIdentifier, launchedAt: app.launchDate, name: app.localizedName ?? id)
        }
    }

    static func systemRunningBundleIDs() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }
}
