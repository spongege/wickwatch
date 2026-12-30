import Foundation
import Testing
@testable import Wickwatch

@MainActor
private final class FakeReminderDelivery: SessionReminderDelivery {
    var onExtend: ((String) -> Void)?
    var allowed = true
    var prompts: [Bool] = []
    var requests: [(id: String, deadline: Date, due: Date)] = []
    var removed: [String] = []

    func isAllowed(requestIfNeeded: Bool) async throws -> Bool {
        prompts.append(requestIfNeeded)
        return allowed
    }

    func clearStale(keeping: @escaping @MainActor (String) -> Bool) {}
    func schedule(id: String, deadline: Date, due: Date) async throws {
        requests.append((id, deadline, due))
    }
    func cancel(id: String) { removed.append(id) }
}

@MainActor
struct SessionFeaturesTests {
    @Test func deadlineAndSceneOverridesSurviveAutomaticHandoffWithoutEditingPreferences() async throws {
        let domain = "Wickwatch.feature-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let monitor = SmartTriggerMonitor(prefs: prefs, readACPower: { true }, readRunningBundleIDs: { [] })
        monitor.keepAwakeOnAC = true
        let model = LampState(prefs: prefs, triggers: monitor, powerLimited: { _ in false })
        defer { model.stop() }
        model.launch()
        #expect(model.active && model.hold == .trigger)
        model.startScene(.presentation)
        #expect(model.hold == .manual && model.effectiveKeepDisplay && !model.effectiveCompanion)
        #expect(!model.keepDisplay && model.companion && model.watchReasons.count == 2)
        #expect(model.automaticReasons == [tr("AC power", "已接通电源")])
        let target = Date().addingTimeInterval(3_711)
        model.start(until: target)
        #expect(model.end == target && model.scene == .presentation)
        model.start(until: Date.distantPast)
        #expect(model.end == target)
        model.extend(by: 15)
        #expect(model.end == target.addingTimeInterval(900))
        model.cancel()
        #expect(model.active && model.hold == .trigger && model.scene == nil)
        #expect(!model.effectiveKeepDisplay && model.effectiveCompanion)
        model.keepDisplay = true
        model.startScene(.background)
        #expect(model.keepDisplay && !model.effectiveKeepDisplay && model.effectiveCompanion)
        model.start(until: Date().addingTimeInterval(0.15))
        await settle { model.scene == nil }
        #expect(model.hold == .trigger && !model.manual && model.effectiveKeepDisplay)
    }

    @Test func automaticPauseKeepsManualDeadlineAndReevaluatesLiveConditions() throws {
        let domain = "Wickwatch.feature-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        var activeIDs: Set<String> = ["org.example.demo"]
        let monitor = SmartTriggerMonitor(prefs: prefs, readACPower: { true }, readRunningBundleIDs: { activeIDs })
        monitor.addWatchedApp(WatchedApp(bundleID: "org.example.demo", name: "Example"))
        let start = Date()
        var elapsed: TimeInterval = 0
        let model = LampState(prefs: prefs, triggers: monitor,
                              scanTime: { ScanInstant(date: start.addingTimeInterval(elapsed), uptime: elapsed) },
                              powerLimited: { _ in false })
        defer { model.stop() }
        model.launch()
        let target = Date().addingTimeInterval(600)
        model.start(until: target)
        let pause = Date().addingTimeInterval(3600)
        model.pauseAutomatic(until: pause)
        #expect(model.active && model.hold == .manual && model.end == target)
        #expect(model.automaticReasons.isEmpty && model.watchReasons.count == 1)
        #expect(LampState(prefs: prefs).automaticPausedUntil == pause)
        model.cancel()
        #expect(!model.active && model.scheduledWake == pause)
        activeIDs = []
        model.pauseAutomatic(until: nil)
        #expect(!model.active && model.scheduledWake == nil)
        let resumeAt = start.addingTimeInterval(3_600)
        model.pauseAutomatic(until: resumeAt)
        let resumeTimer = try #require(model.clock)
        #expect(resumeTimer.isValid && resumeTimer.fireDate == resumeAt)
        activeIDs = ["org.example.demo"]
        elapsed = 3_600
        resumeTimer.fire()
        #expect(model.automaticPausedUntil == nil)
        #expect(model.active && model.hold == .trigger && model.watchReasons == ["Example"])
    }

    @Test func pausingInvalidatesAnInFlightAgentSample() async throws {
        let domain = "Wickwatch.feature-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let finish = DispatchSemaphore(value: 0)
        let model = LampState(prefs: prefs, powerLimited: { _ in false }, presenceScan: { _ in
            _ = finish.wait(timeout: .now() + 3)
            return ["codex"]
        })
        defer { model.stop() }
        model.mode = .presence
        model.launch()
        let inFlight = try #require(model.sampleTask)
        let resume = Date().addingTimeInterval(3600)
        model.pauseAutomatic(until: resume)
        finish.signal()
        await inFlight.value
        #expect(!model.active && model.agents.isEmpty && model.watchReasons.isEmpty)
        #expect(model.scheduledWake == resume && model.sampleTask == nil)
    }

    @Test func ruleEditsAndPowerEventsNotifyOnceForEachEffectiveSourceChange() throws {
        let domain = "Wickwatch.feature-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        var ac = true
        let run = RunningAppChoice(pid: 321, launchedAt: Date(), name: "Example")
        let monitor = SmartTriggerMonitor(prefs: prefs, readACPower: { ac },
                                          readRunningBundleIDs: { ["org.example"] }, readRunningApps: { [run] })
        let model = LampState(prefs: prefs, triggers: monitor, powerLimited: { _ in false })
        defer { model.stop() }
        model.launch()
        var changes = 0
        let updateModel = monitor.onTriggerChanged
        monitor.onTriggerChanged = { changes += 1; updateModel?() }

        // Already plugged in: enabling the rule must immediately light a resting lamp.
        monitor.keepAwakeOnAC = true
        monitor.powerSourceDidChange()
        #expect(changes == 1 && model.hold == .trigger && model.watchReasons == [tr("AC power", "已接通电源")])
        monitor.keepAwakeOnAC = false
        #expect(changes == 2 && !model.active && model.watchReasons.isEmpty)
        ac = false
        monitor.powerSourceDidChange()
        monitor.keepAwakeOnAC = true
        #expect(changes == 2 && !model.active)
        ac = true
        monitor.powerSourceDidChange()
        #expect(changes == 3 && model.active)
        let app = WatchedApp(bundleID: "org.example", name: "Example")
        monitor.addWatchedApp(app)
        monitor.addWatchedApp(app)
        #expect(changes == 4 && model.watchReasons.count == 2)
        monitor.followOnce(run)
        monitor.followOnce(run)
        #expect(changes == 5 && model.watchReasons.count == 3)
        ac = false
        monitor.powerSourceDidChange()
        monitor.powerSourceDidChange()
        #expect(changes == 6 && model.active && model.watchReasons.count == 2)
        monitor.removeWatchedApp(bundleID: app.bundleID)
        monitor.removeWatchedApp(bundleID: app.bundleID)
        #expect(changes == 7 && model.active && model.watchReasons.count == 1)
        monitor.endFollowingOnce()
        monitor.endFollowingOnce()
        #expect(changes == 8 && !model.active)
    }

    @Test func oneOffWatchFollowsInstanceAndNeverRestartsOnRelaunch() throws {
        let domain = "Wickwatch.feature-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let app = RunningAppChoice(pid: 123, launchedAt: Date(), name: "App")
        var instances = [app]
        let monitor = SmartTriggerMonitor(prefs: prefs, readACPower: { false }, readRunningBundleIDs: { [] },
                                          readRunningApps: { instances })
        let model = LampState(prefs: prefs, triggers: monitor, powerLimited: { _ in false })
        defer { model.stop() }
        model.launch()
        monitor.followOnce(app)
        #expect(model.active && monitor.followedApp == app && monitor.watchedApps.isEmpty)
        instances = [RunningAppChoice(pid: 123, launchedAt: Date.distantFuture, name: "App")]
        monitor.evaluate()
        #expect(!model.active && monitor.followedApp == nil)
        monitor.followOnce(app)
        #expect(!model.active)
        monitor.followOnce(instances[0])
        #expect(model.active)
        monitor.endFollowingOnce()
        #expect(!model.active && model.scheduledWake == nil)
    }

    @Test func reminderRequiresOptInAndRejectsReplacedOrExpiredActions() async throws {
        let domain = "Wickwatch.feature-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let transport = FakeReminderDelivery()
        let model = LampState(prefs: prefs)
        defer { model.stop() }
        model.prepareSessionReminders { transport }
        model.launch()
        let deadline = Date().addingTimeInterval(601)
        model.start(until: deadline)
        #expect(transport.prompts.isEmpty && transport.requests.isEmpty)
        model.setRemindersEnabled(true)
        await settle { !transport.requests.isEmpty }
        let first = try #require(transport.requests.first)
        #expect(transport.prompts == [true])
        #expect(first.deadline == deadline && first.due == deadline.addingTimeInterval(-300))
        transport.onExtend?(first.id)
        await settle { transport.requests.count == 2 }
        let second = try #require(transport.requests.last)
        #expect(transport.removed.contains(first.id))
        #expect(model.end == deadline.addingTimeInterval(900))
        transport.onExtend?(first.id)
        #expect(model.end == second.deadline)
        model.cancel()
        transport.onExtend?(second.id)
        #expect(!model.manual && transport.removed.contains(second.id))
        model.start(until: Date().addingTimeInterval(120))
        #expect(transport.requests.count == 2)
        model.setRemindersEnabled(false)
        #expect(!prefs.bool(forKey: "sessionEndReminder"))
    }

    @Test func restoredNotificationSettingChecksAuthorizationWithoutPrompting() async throws {
        let domain = "Wickwatch.feature-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        prefs.set(true, forKey: "sessionEndReminder")
        let transport = FakeReminderDelivery()
        transport.allowed = false
        let model = LampState(prefs: prefs)
        defer { model.stop() }
        model.prepareSessionReminders { transport }
        await settle { !model.remindersEnabled }
        #expect(transport.prompts == [false] && !model.reminderMessage.isEmpty)
    }

    private func settle(until condition: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(3)
        while !condition(), ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(condition())
    }
}
