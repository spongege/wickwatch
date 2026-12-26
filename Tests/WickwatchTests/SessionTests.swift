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
        #expect(model.selectedMinutes == 25)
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
        restored.startWhenIdle = true
        #expect(LampState(prefs: prefs).startWhenIdle)
        #expect(!LampState(prefs: prefs).manual)
        restored.toggleManualSession()
        #expect(!restored.manual)
    }
}
