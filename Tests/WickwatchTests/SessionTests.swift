import Foundation
import Testing
@testable import Wickwatch

struct SessionTests {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func extensionAddsToTheDeadlineAndExpiresNormally() {
        var policy = WatchPolicy()
        policy.start(minutes: 1, now: start, waitForIdle: false)
        policy.addQuarterHour(now: start.addingTimeInterval(59))
        #expect(policy.manualUntil == start.addingTimeInterval(16 * 60))
        policy.addQuarterHour(now: start.addingTimeInterval(16 * 60))
        #expect(policy.tick(now: start.addingTimeInterval(16 * 60), idle: 0, mode: .off, signalAt: nil, protected: false) == .none)
    }

    @Test func extensionLeavesPendingUnlimitedAndAutomaticWatchesAlone() {
        var policy = WatchPolicy()
        _ = policy.tick(now: start, idle: 0, mode: .activity, signalAt: start, protected: false)
        policy.addQuarterHour(now: start)
        #expect(policy.manualUntil == nil)
        #expect(policy.lastSignal == start)
        policy.start(minutes: 25, now: start, waitForIdle: true)
        policy.addQuarterHour(now: start)
        #expect(policy.pendingMinutes == 25)
        #expect(policy.manualUntil == nil)
        policy.start(minutes: 0, now: start, waitForIdle: false)
        policy.addQuarterHour(now: start)
        #expect(!policy.canExtend(at: start))
        #expect(policy.manualUntil == .distantFuture)
    }

    @MainActor @Test func shortcutsUseSavedChoicesWithoutRestoringTheSession() throws {
        let domain = "Wickwatch.tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let model = LampState(prefs: prefs)
        #expect(model.selectedMinutes == 30)
        model.sessionLength = .custom
        model.customMinutes = 37
        model.customMinutes = 0
        model.toggleManualSession()
        #expect(!model.manual)
        let restored = LampState(prefs: prefs)
        #expect(restored.selectedMinutes == 37)
        let before = Date()
        restored.toggleManualSession()
        let end = try #require(restored.end)
        #expect(end >= before.addingTimeInterval(37 * 60))
        #expect(end <= Date().addingTimeInterval(37 * 60))
        restored.addQuarterHour()
        #expect(restored.end == end.addingTimeInterval(15 * 60))
        restored.extend(by: 30)
        #expect(restored.end == end.addingTimeInterval(45 * 60))
        restored.startWhenIdle = true
        #expect(LampState(prefs: prefs).startWhenIdle)
        #expect(!LampState(prefs: prefs).manual)
        restored.toggleManualSession()
        #expect(!restored.manual)
    }

    @MainActor @Test func liveDurationSelectionReschedulesWithoutDroppingSession() throws {
        let domain = "Wickwatch.live.tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        // Legacy 25-minute default migrates cleanly to 30 minutes.
        prefs.set(25, forKey: "sessionLength")
        let model = LampState(prefs: prefs)
        defer { model.stop() }
        #expect(model.sessionLength == .thirty)
        #expect(model.selectedMinutes == 30)

        model.launch()
        model.toggleManualSession()
        #expect(model.active && model.hold == .manual)
        let initialEnd = try #require(model.end)
        #expect(abs(initialEnd.timeIntervalSinceNow - 30 * 60) < 5)

        // Switch from 30m -> 60m -> 120m -> unlimited -> custom 50m while lit.
        model.selectDuration(.hour)
        #expect(model.active && model.hold == .manual)
        let hourEnd = try #require(model.end)
        #expect(abs(hourEnd.timeIntervalSinceNow - 60 * 60) < 5)

        model.selectDuration(.twoHours)
        #expect(model.active && model.hold == .manual)
        let twoHourEnd = try #require(model.end)
        #expect(abs(twoHourEnd.timeIntervalSinceNow - 120 * 60) < 5)

        model.selectDuration(.unlimited)
        #expect(model.active && model.hold == .manual && model.end == .distantFuture)

        model.applyCustomMinutes(50)
        #expect(model.active && model.sessionLength == .custom && model.customMinutes == 50)
        let customEnd = try #require(model.end)
        #expect(abs(customEnd.timeIntervalSinceNow - 50 * 60) < 5)

        // While armed for idle, switching duration updates pending minutes without starting early.
        model.cancel()
        model.start(minutes: 30, delayed: true)
        if model.waiting {
            model.selectDuration(.twoHours)
            #expect(model.waiting && model.sessionLength == .twoHours)
        }
    }
}
