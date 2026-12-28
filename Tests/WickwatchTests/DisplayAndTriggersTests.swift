import AppKit
import CoreGraphics
import Foundation
import Testing
@testable import Wickwatch

private final class MockVirtualDisplay: VirtualDisplaySession {
    let displayID: CGDirectDisplayID
    var invalidated = false
    var onInvalidate: (() -> Void)?

    init(id: CGDirectDisplayID, onInvalidate: @escaping () -> Void) {
        self.displayID = id
        self.onInvalidate = onInvalidate
    }

    func invalidate() {
        guard !invalidated else { return }
        invalidated = true
        onInvalidate?()
    }
}

private final class MockDisplayBackend: DisplayBackend {
    var supportsSoftDisconnect = true
    var supportsVirtualDisplay = true
    var isBaseM3Chip = false
    var physicalIDs: [CGDirectDisplayID] = [1]
    var activeIDs: Set<CGDirectDisplayID> = [1]
    var brightness: [CGDirectDisplayID: Float] = [1: 0.75]
    var virtualComesOnline = true
    var allowDisconnect = true
    var nextVirtualID: CGDirectDisplayID = 50
    var activeVirtualID: CGDirectDisplayID?
    var sleepCalls = 0

    func snapshot() -> DisplaySnapshot {
        var online = physicalIDs
        if let v = activeVirtualID, virtualComesOnline { online.append(v) }
        return DisplaySnapshot(online: online, active: Array(activeIDs).sorted())
    }

    func displayInfo(for id: CGDirectDisplayID, activeSet: Set<CGDirectDisplayID>,
                     virtualID: CGDirectDisplayID?, cachedName: String?,
                     disconnectedByApp: Bool) -> DisplayInfo {
        let isVirtual = id == virtualID || id == activeVirtualID
        let isBuiltin = !isVirtual && id == 1
        return DisplayInfo(
            id: id,
            name: isVirtual ? "Wickwatch Virtual Display" : (isBuiltin ? "Built-in Retina Display" : "External #\(id)"),
            width: activeSet.contains(id) ? 1728 : 0,
            height: activeSet.contains(id) ? 1117 : 0,
            scaleFactor: 2.0,
            isBuiltin: isBuiltin,
            isVirtual: isVirtual,
            isActive: activeSet.contains(id),
            isDisconnectedByApp: disconnectedByApp
        )
    }

    func primaryPhysicalSize(excluding virtualID: CGDirectDisplayID?) -> CGSize? {
        CGSize(width: 1728, height: 1117)
    }

    func createVirtualDisplay(width: Int, height: Int, sizeInMillimeters: CGSize) -> VirtualDisplaySession? {
        guard supportsVirtualDisplay else { return nil }
        let id = nextVirtualID
        nextVirtualID += 1
        activeVirtualID = id
        if virtualComesOnline { activeIDs.insert(id) }
        return MockVirtualDisplay(id: id) { [weak self] in
            guard let self else { return }
            self.activeIDs.remove(id)
            if self.activeVirtualID == id { self.activeVirtualID = nil }
        }
    }

    func setDisplayEnabled(_ id: CGDirectDisplayID, enabled: Bool) -> Bool {
        if enabled {
            activeIDs.insert(id)
            return true
        }
        guard allowDisconnect else { return false }
        activeIDs.remove(id)
        return true
    }

    func getBrightness(_ id: CGDirectDisplayID) -> Float? { brightness[id] }

    func setBrightness(_ id: CGDirectDisplayID, value: Float) -> Bool {
        brightness[id] = value
        return true
    }

    func sleepDisplaysNow() async -> Bool {
        sleepCalls += 1
        return true
    }
}

@MainActor
struct DisplayAndTriggersTests {
    @Test func privacyBlackoutCreatesVirtualDisplayDisconnectsPhysicalAndRestoresBrightness() async throws {
        let domain = "Wickwatch.display.tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let backend = MockDisplayBackend()
        let controller = DisplayController(prefs: prefs, backend: backend, virtualReadyAttempts: 1, virtualPollMillis: 0)

        // Single physical screen cannot be soft-disconnected without virtual display.
        #expect(!controller.setPhysicalDisplay(1, connected: false))
        #expect(backend.activeIDs.contains(1))

        // Privacy blackout creates virtual screen, dims & disconnects physical display, persists recovery state.
        #expect(await controller.enablePrivacyBlackout())
        #expect(controller.privacyActive && controller.hasDisconnectedDisplays)
        #expect(!backend.activeIDs.contains(1))
        #expect(backend.activeVirtualID != nil && backend.activeIDs.contains(backend.activeVirtualID!))
        #expect(backend.brightness[1] == 0)
        #expect((prefs.array(forKey: "displayControl.disconnectedIDs") as? [Int]) == [1])

        // Session end auto-restores physical display when restoreOnSessionEnd is true.
        controller.handleSessionEnded()
        #expect(!controller.privacyActive && !controller.hasDisconnectedDisplays)
        #expect(backend.activeIDs.contains(1))
        #expect(backend.activeVirtualID == nil)
        #expect(prefs.object(forKey: "displayControl.disconnectedIDs") == nil)
        try await Task.sleep(for: .milliseconds(250))
        #expect(backend.brightness[1] == 0.75)

        // Second consecutive cycle must also succeed cleanly.
        #expect(await controller.enablePrivacyBlackout())
        #expect(controller.privacyActive && !backend.activeIDs.contains(1))
        #expect(controller.restoreAllPhysicalDisplays())
        #expect(!controller.privacyActive && backend.activeIDs.contains(1) && backend.activeVirtualID == nil)
    }

    @Test func touchIDScreenLockNotificationRestoresPhysicalDisplayWhenEnabled() async throws {
        let domain = "Wickwatch.display.lock." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let backend = MockDisplayBackend()
        // Use a private local NotificationCenter so tests never broadcast lock events to macOS Dock.
        let center = NotificationCenter()
        let controller = DisplayController(prefs: prefs, backend: backend,
                                           lockNotificationCenter: center,
                                           virtualReadyAttempts: 1, virtualPollMillis: 0)
        defer { controller.stop() }
        controller.start()
        #expect(controller.restoreOnLock)

        // When restoreOnLock is true (default), com.apple.screenIsLocked restores display 1 immediately.
        #expect(await controller.enablePrivacyBlackout())
        #expect(controller.privacyActive && !backend.activeIDs.contains(1))
        center.post(name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        for _ in 0..<40 where controller.hasDisconnectedDisplays {
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(!controller.privacyActive && !controller.hasDisconnectedDisplays)
        #expect(backend.activeIDs.contains(1) && backend.activeVirtualID == nil)

        // When disabled, lock notifications leave the physical display disconnected.
        controller.restoreOnLock = false
        #expect(DisplayController(prefs: prefs, backend: backend).restoreOnLock == false)
        #expect(await controller.enablePrivacyBlackout())
        controller.handleScreenLockEvent()
        #expect(controller.privacyActive && !backend.activeIDs.contains(1))

        // Re-enabling restores on unlock event too.
        controller.restoreOnLock = true
        center.post(name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)
        for _ in 0..<40 where controller.hasDisconnectedDisplays {
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(!controller.privacyActive && backend.activeIDs.contains(1))
    }

    @Test func privacyBlackoutAbortsSafelyIfVirtualDisplayNeverComesOnline() async throws {
        let domain = "Wickwatch.display.abort." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let backend = MockDisplayBackend()
        backend.virtualComesOnline = false
        let controller = DisplayController(prefs: prefs, backend: backend, virtualReadyAttempts: 1, virtualPollMillis: 0)

        #expect(!(await controller.enablePrivacyBlackout()))
        #expect(!controller.privacyActive && !controller.hasDisconnectedDisplays)
        #expect(backend.activeIDs.contains(1))
        #expect(backend.activeVirtualID == nil)
        #expect(backend.brightness[1] == 0.75)
    }

    @Test func crashRecoveryRestoresStrandedDisplaysOnNextLaunch() throws {
        let domain = "Wickwatch.display.recover." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        prefs.set([1], forKey: "displayControl.disconnectedIDs")
        prefs.set(["1": 0.6], forKey: "displayControl.savedBrightness")

        let backend = MockDisplayBackend()
        backend.activeIDs = []
        backend.brightness[1] = 0
        let controller = DisplayController(prefs: prefs, backend: backend)
        defer { controller.stop() }
        controller.start()

        #expect(backend.activeIDs.contains(1))
        #expect(!controller.hasDisconnectedDisplays)
        #expect(prefs.object(forKey: "displayControl.disconnectedIDs") == nil)
    }

    @Test func multiMonitorPerDisplayDisconnectAndStandaloneVirtualSafety() async throws {
        let domain = "Wickwatch.display.multi." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let backend = MockDisplayBackend()
        backend.physicalIDs = [1, 2]
        backend.activeIDs = [1, 2]
        let controller = DisplayController(prefs: prefs, backend: backend, virtualReadyAttempts: 1, virtualPollMillis: 0)

        // With 2 displays active, built-in display 1 can be soft-disconnected individually.
        #expect(controller.setPhysicalDisplay(1, connected: false))
        #expect(!backend.activeIDs.contains(1) && backend.activeIDs.contains(2))
        // Cannot also disconnect display 2 (would leave 0 active displays).
        #expect(!controller.setPhysicalDisplay(2, connected: false))
        #expect(backend.activeIDs.contains(2))

        // Standalone virtual display can be toggled and cleans up safely.
        #expect(controller.setStandaloneVirtualDisplay(true))
        #expect(controller.standaloneVirtualActive && backend.activeVirtualID != nil)
        #expect(controller.setStandaloneVirtualDisplay(false))
        #expect(!controller.standaloneVirtualActive && backend.activeVirtualID == nil)
        // Turning off standalone virtual display also restored disconnected physical display 1.
        #expect(backend.activeIDs.contains(1))

        #expect(await controller.sleepDisplaysNow())
        #expect(backend.sleepCalls == 1)
    }

    @Test func smartTriggersActivateHoldRespectProtectionAndEndOnUnplug() throws {
        let domain = "Wickwatch.triggers.tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }

        var onAC = false
        var runningApps: Set<String> = []
        var powerGuard = false

        let triggers = SmartTriggerMonitor(
            prefs: prefs,
            readACPower: { onAC },
            readRunningBundleIDs: { runningApps }
        )
        let model = LampState(prefs: prefs, triggers: triggers, powerLimited: { _ in powerGuard })
        defer { model.stop() }
        model.launch()
        #expect(!model.active && model.hold == .none)

        // App trigger activates Hold.trigger without polling.
        triggers.addWatchedApp(WatchedApp(bundleID: "com.apple.dt.Xcode", name: "Xcode"))
        #expect(!model.active)
        runningApps.insert("com.apple.dt.Xcode")
        triggers.evaluate()
        #expect(model.active && model.hold == .trigger)
        #expect(model.detail.contains("Xcode"))

        // Battery/thermal guard pauses smart trigger hold.
        powerGuard = true
        model.protect = true
        #expect(!model.active && model.limited)
        powerGuard = false
        model.protect = false
        #expect(model.active && model.hold == .trigger)

        // App terminates -> trigger releases.
        runningApps.removeAll()
        triggers.evaluate()
        #expect(!model.active && model.hold == .none)

        // AC power trigger activates on AC, and endManualOnUnplug cancels manual session on unplug.
        onAC = true
        triggers.keepAwakeOnAC = true
        #expect(model.active && model.hold == .trigger)

        triggers.endManualOnUnplug = true
        model.start(minutes: 60, delayed: false)
        #expect(model.manual && model.hold == .manual)

        onAC = false
        triggers.powerSourceDidChange()
        #expect(!model.manual && !model.active)

        // Persistence check
        let restored = SmartTriggerMonitor(prefs: prefs, readACPower: { false }, readRunningBundleIDs: { [] })
        #expect(restored.watchedApps.map(\.bundleID) == ["com.apple.dt.Xcode"])
        #expect(restored.keepAwakeOnAC && restored.endManualOnUnplug)
    }

    @Test func dailyWatchStatsAccumulateAndResetAcrossCalendarDays() throws {
        let domain = "Wickwatch.stats.tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let day1 = Date(timeIntervalSince1970: 1_800_000_000)
        let day2 = day1.addingTimeInterval(86_400)

        let s1 = DailyWatchStats.record(duration: 900, in: prefs, now: day1, calendar: cal)
        #expect(s1.sessionCount == 1 && s1.totalMinutes == 15)
        let s2 = DailyWatchStats.record(duration: 1_800, in: prefs, now: day1, calendar: cal)
        #expect(s2.sessionCount == 2 && s2.totalMinutes == 45)
        let nextDay = DailyWatchStats.load(from: prefs, now: day2, calendar: cal)
        #expect(nextDay.sessionCount == 0 && nextDay.totalSeconds == 0)
    }

    @Test func sessionMenuLiveDurationSubmenuAndPrivacyToggle() async throws {
        _ = NSApplication.shared
        let domain = "Wickwatch.menu.live." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let backend = MockDisplayBackend()
        let displayControl = DisplayController(prefs: prefs, backend: backend, virtualReadyAttempts: 1, virtualPollMillis: 0)
        let model = LampState(prefs: prefs)
        defer { model.stop() }
        let presenter = SessionMenu(model: model, displayControl: displayControl) {}
        let menu = presenter.menu
        presenter.menuNeedsUpdate(menu)

        let durationMenu = try #require(menu.items.first(where: { $0.submenu != nil })?.submenu)
        let item60 = try #require(durationMenu.items.first(where: { $0.tag == SessionLength.hour.rawValue }))
        durationMenu.performActionForItem(at: durationMenu.index(of: item60))
        #expect(model.active && model.sessionLength == .hour)
        let end60 = try #require(model.end)
        #expect(abs(end60.timeIntervalSinceNow - 60 * 60) < 5)

        // Switch live from 60m to 120m without stopping.
        let item120 = try #require(durationMenu.items.first(where: { $0.tag == SessionLength.twoHours.rawValue }))
        durationMenu.performActionForItem(at: durationMenu.index(of: item120))
        #expect(model.active && model.sessionLength == .twoHours)
        let end120 = try #require(model.end)
        #expect(abs(end120.timeIntervalSinceNow - 120 * 60) < 5)

        // Toggle privacy blackout from right-click menu.
        presenter.menuNeedsUpdate(menu)
        let disconnectTitle = tr("Disconnect physical display", "断开物理屏（虚拟隐私屏）")
        let privacyItem = try #require(menu.item(withTitle: disconnectTitle))
        menu.performActionForItem(at: menu.index(of: privacyItem))
        for _ in 0..<20 where !displayControl.privacyActive {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(displayControl.privacyActive && !backend.activeIDs.contains(1))

        presenter.menuNeedsUpdate(menu)
        let restoreTitle = tr("Restore physical display", "恢复物理显示器")
        let restoreItem = try #require(menu.item(withTitle: restoreTitle))
        menu.performActionForItem(at: menu.index(of: restoreItem))
        #expect(!displayControl.privacyActive && backend.activeIDs.contains(1))

        // Sleep displays item in right-click menu triggers backend after short settle delay.
        let sleepTitle = tr("Sleep displays now", "立即熄屏")
        let sleepItem = try #require(menu.item(withTitle: sleepTitle))
        menu.performActionForItem(at: menu.index(of: sleepItem))
        for _ in 0..<30 where backend.sleepCalls == 0 {
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(backend.sleepCalls == 1)
    }
}
