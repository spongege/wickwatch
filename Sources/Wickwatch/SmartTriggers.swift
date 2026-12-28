import AppKit
import Foundation
import IOKit.ps

struct WatchedApp: Codable, Identifiable, Equatable, Hashable {
    let bundleID: String
    let name: String
    var id: String { bundleID }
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

    let prefs: UserDefaults
    private let readACPower: @MainActor () -> Bool
    private let readRunningBundleIDs: @MainActor () -> Set<String>
    private var running = false
    private var launchObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?
    private var powerSource: CFRunLoopSource?
    private let callbackBox = PowerCallbackBox()

    @Published private(set) var watchedApps: [WatchedApp] = []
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
        !activeAppNames.isEmpty || (keepAwakeOnAC && isOnACPower)
    }

    var triggerSummary: String {
        var parts = activeAppNames
        if keepAwakeOnAC && isOnACPower {
            parts.append(tr("AC power", "已接通电源"))
        }
        return parts.joined(separator: " · ")
    }

    init(
        prefs: UserDefaults = .standard,
        readACPower: (@MainActor () -> Bool)? = nil,
        readRunningBundleIDs: (@MainActor () -> Set<String>)? = nil
    ) {
        self.prefs = prefs
        self.readACPower = readACPower ?? { SmartTriggerMonitor.systemIsOnACPower() }
        self.readRunningBundleIDs = readRunningBundleIDs ?? { SmartTriggerMonitor.systemRunningBundleIDs() }
        keepAwakeOnAC = prefs.bool(forKey: Key.keepAwakeOnAC)
        endManualOnUnplug = prefs.bool(forKey: Key.endManualOnUnplug)
        if let data = prefs.data(forKey: Key.watchedApps),
           let decoded = try? JSONDecoder().decode([WatchedApp].self, from: data) {
            watchedApps = decoded
        }
        callbackBox.owner = self
        isOnACPower = self.readACPower()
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

    func powerSourceDidChange() {
        let previousAC = isOnACPower
        let currentAC = readACPower()
        isOnACPower = currentAC
        if previousAC && !currentAC && endManualOnUnplug {
            onUnplugged?()
        }
        evaluate()
    }

    func evaluate(notify: Bool = true) {
        let wasTriggered = isTriggered
        let oldSummary = triggerSummary
        if watchedApps.isEmpty {
            if !activeAppNames.isEmpty { activeAppNames = [] }
        } else {
            let live = readRunningBundleIDs()
            let matched = watchedApps.filter { live.contains($0.bundleID) }.map(\.name)
            if activeAppNames != matched { activeAppNames = matched }
        }
        let acNow = readACPower()
        if isOnACPower != acNow { isOnACPower = acNow }
        if notify && (wasTriggered != isTriggered || oldSummary != triggerSummary) {
            onTriggerChanged?()
        }
    }

    private func saveWatchedApps() {
        if let data = try? JSONEncoder().encode(watchedApps) {
            prefs.set(data, forKey: Key.watchedApps)
        }
    }

    private func reconcileObservers() {
        guard running else { return }
        if watchedApps.isEmpty {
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

    static func systemRunningBundleIDs() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }
}
