import Foundation
import Testing
@testable import Wickwatch

struct WatchHistoryTests {
    private func date(_ value: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: value))
    }

    private func calendar(_ zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    @Test func nightlyWatchSplitsAtLocalMidnightAndKeepsTheLiveSegment() throws {
        let name = "Wickwatch.history-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: name))
        defer { prefs.removePersistentDomain(forName: name) }
        let calendar = try calendar("Asia/Shanghai")
        let start = try date("2027-01-01T23:40:00+08:00")
        let midnight = try date("2027-01-02T00:00:00+08:00")
        let now = try date("2027-01-02T00:30:00+08:00")
        var history = WatchHistory(prefs: prefs, now: now, calendar: calendar)
        let open = history.days(ongoingSince: start, asOf: now, calendar: calendar)
        #expect(open.count == 7)
        #expect(open[0].segments.count == 1 && open[1].segments.count == 1)
        #expect(open[0].segments[0].ongoing && !open[1].segments[0].ongoing)
        #expect(open[0].segments[0].start == midnight && open[1].segments[0].end == midnight)
        #expect(open[0].duration == 1_800 && open[1].duration == 1_200)
        #expect(history.days(ongoingSince: start, asOf: midnight, calendar: calendar)[0].segments.first?.ongoing == true)

        let stats = DailyWatchStats.record(start: start, end: now, in: prefs, calendar: calendar)
        #expect(stats.totalSeconds == open[0].duration && stats.sessionCount == 1)

        history.record(start: start, end: now, in: prefs, calendar: calendar)
        let reopened = WatchHistory(prefs: prefs, now: now, calendar: calendar)
        let closed = reopened.days(ongoingSince: nil, asOf: now, calendar: calendar)
        #expect(closed[0].duration == open[0].duration && closed[1].duration == open[1].duration)
        #expect(closed.allSatisfy { $0.segments.allSatisfy { !$0.ongoing } })
    }

    @Test func retainsSevenLocalDaysEvenAcrossDSTAndPrunesPersistedData() throws {
        let name = "Wickwatch.history-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: name))
        defer { prefs.removePersistentDomain(forName: name) }
        let calendar = try calendar("America/Los_Angeles")
        let spring = try date("2026-03-08T00:00:00-08:00")
        let monday = try date("2026-03-09T00:00:00-07:00")
        let now = try date("2026-03-10T12:00:00-07:00")
        let oldest = try date("2026-03-04T00:00:00-08:00")
        var history = WatchHistory(prefs: prefs, now: now, calendar: calendar)
        history.record(start: oldest.addingTimeInterval(-3_600), end: now, in: prefs, calendar: calendar)
        let days = history.days(ongoingSince: nil, asOf: now, calendar: calendar)
        #expect(days.last?.date == oldest && history.intervals.first?.start == oldest)
        let springDay = try #require(days.first { $0.date == spring })
        let mondayDay = try #require(days.first { $0.date == monday })
        #expect(springDay.duration == TimeInterval(23 * 3_600))
        #expect(mondayDay.duration == TimeInterval(24 * 3_600))
        let fall = try date("2026-11-01T00:00:00-07:00")
        let afterFall = try date("2026-11-02T00:05:00-08:00")
        let expired = WatchHistory(prefs: prefs, now: afterFall, calendar: calendar)
        #expect(expired.intervals.isEmpty && prefs.object(forKey: WatchHistory.preference) == nil)
        #expect(expired.days(ongoingSince: fall, asOf: afterFall, calendar: calendar)[1].duration == 25 * 3_600)
    }

    @Test func oldTotalsDoNotCreateIntervalsAndClockRollbackDoesNotDoubleCount() throws {
        let name = "Wickwatch.history-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: name))
        defer { prefs.removePersistentDomain(forName: name) }
        let now = try date("2027-01-02T12:00:00Z")
        let calendar = try calendar("UTC")
        _ = DailyWatchStats.record(duration: 900, in: prefs, now: now, calendar: calendar)
        var history = WatchHistory(prefs: prefs, now: now, calendar: calendar)
        #expect(history.intervals.isEmpty)
        let first = now.addingTimeInterval(-2_000)
        let second = now.addingTimeInterval(-1_000)
        history.record(start: first, end: second.addingTimeInterval(100), in: prefs, calendar: calendar)
        let overlapping = history.days(ongoingSince: second, asOf: now, calendar: calendar)
        #expect(overlapping[0].segments.count == 1 && overlapping[0].duration == 2_000)
        history.record(start: second, end: now, in: prefs, calendar: calendar)
        #expect(history.intervals == [DateInterval(start: first, end: now)])
    }

    @Test func midnightDSTTransitionDoesNotShiftAdjacentDaysOrTheRetentionCutoff() throws {
        let name = "Wickwatch.history-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: name))
        defer { prefs.removePersistentDomain(forName: name) }
        let calendar = try calendar("America/Havana")
        let oldest = try date("2026-03-02T00:00:00-05:00")
        let sunday = try date("2026-03-08T01:00:00-04:00") // Local midnight was skipped.
        let monday = try date("2026-03-09T00:00:00-04:00")
        let now = monday.addingTimeInterval(1_800)
        var history = WatchHistory(prefs: prefs, now: sunday, calendar: calendar)
        history.record(start: oldest.addingTimeInterval(-100), end: sunday, in: prefs, calendar: calendar)
        #expect(history.intervals.first?.start == oldest)
        let days = history.days(ongoingSince: sunday, asOf: now, calendar: calendar)
        #expect(days.count == 7)
        #expect(days[0].date == monday && days[0].duration == 1_800)
        #expect(days[1].date == sunday && days[1].end == monday && days[1].duration == 23 * 3_600)
        for (newer, older) in zip(days, days.dropFirst()) {
            #expect(older.end == newer.date)
        }
    }

    @Test @MainActor func switchingDurationsDoesNotSplitHistoryAndNormalQuitFinishesOnce() throws {
        let name = "Wickwatch.history-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: name))
        defer { prefs.removePersistentDomain(forName: name) }
        let model = LampState(prefs: prefs)
        model.launch()
        model.start(minutes: 30, delayed: false)
        let start = try #require(model.sessionBegan)
        model.selectDuration(.twoHours)
        #expect(model.sessionBegan == start && model.watchHistory.intervals.isEmpty)
        model.stop()
        model.stop()
        let completed = try #require(model.watchHistory.intervals.first)
        #expect(completed.start == start && model.watchHistory.intervals.count == 1)
        #expect(LampState(prefs: prefs).watchHistory.intervals == [completed])
    }
}
