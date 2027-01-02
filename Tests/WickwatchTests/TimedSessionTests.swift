import Foundation
import Testing
@testable import Wickwatch

struct TimedSessionTests {
    @Test func convertsWholeDurationsWithinThePanelTimeLimit() {
        for (text, expected) in [("25", 1500), ("90s", 90), ("45m", 2700), ("2h", 7200),
                                 ("1s", 1), ("720", 43_200), ("12h", 43_200), ("43200s", 43_200)] {
            #expect(TimedSession.seconds(text) == expected)
        }
    }

    @Test func rejectsMalformedOrOutOfRangeDurations() {
        for text in ["", "s", "0", "-1", "+1m", " 1", "1.5h", "1m5s", "１２", "13h", "721",
                     "43201s", "99999999999999999999999999m"] {
            #expect(TimedSession.seconds(text) == nil)
        }
    }

    @Test func deadlinesUseTheLocalDateAndNeverRollAnExplicitDateForward() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let now = try #require(ISO8601DateFormatter().date(from: "2027-01-02T17:00:00Z"))
        func flags(_ values: [String]) -> [String]? {
            TimedSession.caffeinateArguments(flag: "--until", arguments: values, now: now, calendar: calendar)
        }
        #expect(flags(["18:30"]) == ["-i", "-t", "5400"])
        #expect(flags(["1830", "--on", "2027-01-03"]) == ["-i", "-t", "91800"])
        #expect(flags(["1830", "--tomorrow", "--display"]) == ["-i", "-d", "-t", "91800"])
        #expect(flags(["2027-01-02T17:01:00Z"]) == ["-i", "-t", "60"])
        for invalid in [["12:30", "--on", "2027-01-02"], ["23:00", "--on", "2027-02-30"],
                        ["24:00"], ["12:00", "--display", "--display"],
                        ["12:00", "--tomorrow", "--on", "2027-01-03"]] {
            #expect(flags(invalid) == nil)
        }
        #expect(TimedSession.caffeinateArguments(flag: "--for", arguments: ["unlimited", "--display"]) == ["-i", "-d"])
        #expect(WatchCommand.shellCommand(argumentsText: "--for 90m", executablePath: "/Apps/It's here/Wickwatch")
                == "'/Apps/It'\\''s here/Wickwatch' --for 90m")
    }

    @Test func copiedAutumnDeadlineKeepsTheSecondOccurrenceWhenBothAreFuture() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let iso = ISO8601DateFormatter()
        let beforeBoth = try #require(iso.date(from: "2026-11-01T08:00:00Z"))
        let later = try #require(iso.date(from: "2026-11-01T09:30:00Z"))
        let command = WatchCommand.until(later, keepDisplay: true, calendar: calendar)
        let arguments = command.argumentsText.split(separator: " ").map(String.init)
        #expect(arguments.first == "--until")
        #expect(TimedSession.caffeinateArguments(flag: "--until", arguments: Array(arguments.dropFirst()),
                                                now: beforeBoth, calendar: calendar) == ["-i", "-d", "-t", "5400"])

        // Running an old command after the first 01:30 must never silently select the second 01:30.
        let earlier = try #require(iso.date(from: "2026-11-01T08:30:00Z"))
        let expired = WatchCommand.until(earlier, keepDisplay: false, calendar: calendar)
        let expiredArgs = expired.argumentsText.split(separator: " ").map(String.init)
        #expect(TimedSession.caffeinateArguments(flag: "--until", arguments: Array(expiredArgs.dropFirst()),
                                                now: earlier, calendar: calendar) == nil)
    }

    @Test @MainActor func copiesSelectedOrRunningManualConfigurationWithoutChangingIt() throws {
        let domain = "Wickwatch.command-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let monitor = SmartTriggerMonitor(prefs: prefs, readACPower: { true }, readRunningBundleIDs: { [] })
        let model = LampState(prefs: prefs, triggers: monitor, powerLimited: { _ in false })
        defer { model.stop() }
        model.launch()
        model.keepDisplay = true
        model.applyCustomMinutes(90)
        #expect(model.currentWatchCommand?.argumentsText == "--for 90m --display")
        model.startScene(.background)
        model.extend(by: 15)
        #expect(model.currentWatchCommand?.argumentsText == "--for 135m")
        model.start(until: Date().addingTimeInterval(9_000))
        #expect(model.currentWatchCommand?.argumentsText.hasPrefix("--until ") == true)
        model.selectDuration(.unlimited)
        #expect(model.currentWatchCommand?.argumentsText == "--for unlimited")
        model.cancel()
        model.startWhenIdle = true
        #expect(model.currentWatchCommand == nil && model.watchCommandUnavailableReason != nil)
        model.startWhenIdle = false
        monitor.keepAwakeOnAC = true
        #expect(model.hold == .trigger && model.currentWatchCommand == nil)
    }
}
