import AppKit
import Testing
@testable import Wickwatch

struct SessionDeadlineTests {
    @Test func acceptsContinuousTypingAndPastedClockTimes() {
        for input in ["1537", "15:37", " １５：３７ "] {
            #expect(parseSessionTime(input) == DateComponents(hour: 15, minute: 37, second: 0))
        }
        #expect(parseSessionTime("930") == parseSessionTime("9:30"))
        for invalid in ["", "9", "15:3", "24:00", "2360", "1:537", "1a:00"] {
            #expect(parseSessionTime(invalid) == nil)
        }
    }

    @Test func nextAndTomorrowUseThePreviewedLocalMinute() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let clock = try #require(parseSessionTime("01:00"))
        let oneAM = Date(timeIntervalSince1970: 3_600)
        let midnight = Date(timeIntervalSince1970: 0)
        let nextDay = midnight.addingTimeInterval(86_400 + 3_600)
        #expect(SessionDeadlineDay.next.deadline(clock: clock, after: midnight, calendar: calendar) == oneAM)
        #expect(SessionDeadlineDay.tomorrow.deadline(clock: clock, after: midnight, calendar: calendar) == nextDay)
        #expect(SessionDeadlineDay.next.deadline(clock: clock, after: oneAM, calendar: calendar) == nextDay)
    }

    @Test func missingAndRepeatedLocalHoursRespectTheSelectedDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let iso = ISO8601DateFormatter()
        func date(_ value: String) throws -> Date { try #require(iso.date(from: value)) }
        let beforeSpring = try date("2026-03-07T23:00:00Z")
        let halfPastTwo = try #require(parseSessionTime("02:30"))
        #expect(SessionDeadlineDay.tomorrow.deadline(clock: halfPastTwo, after: beforeSpring, calendar: calendar) == nil)
        let halfPastOne = try #require(parseSessionTime("01:30"))
        let secondHalfPastOne = try date("2026-11-01T09:30:00Z")
        let between = try date("2026-11-01T08:45:00Z")
        #expect(SessionDeadlineDay.next.deadline(clock: halfPastOne, after: between, calendar: calendar) == secondHalfPastOne)
    }
}

@MainActor
struct SessionOptionsMenuTests {
    @Test func copiesTheDisplayedCommandUsingTheInstalledExecutable() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let command = WatchCommand.duration(minutes: 90, keepDisplay: true)
        #expect(command.argumentsText == "--for 90m --display")
        #expect(WatchCommand.copy(command.shellCommand, to: pasteboard))
        #expect(pasteboard.string(forType: .string) == command.shellCommand)
    }

    @Test func menuRoutesToEditorsWithoutQueryingRunningAppsAndAppliesScenesAndPause() throws {
        _ = NSApplication.shared
        let domain = "Wickwatch.session-options." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        var appReads = 0
        let triggers = SmartTriggerMonitor(prefs: prefs, readACPower: { true }, readRunningBundleIDs: { [] },
                                          readRunningApps: { appReads += 1; return [] })
        triggers.keepAwakeOnAC = true
        let model = LampState(prefs: prefs, triggers: triggers, powerLimited: { _ in false })
        defer { model.stop() }
        model.launch()
        let form = PanelInputs(prefs: prefs)
        var opened: [SessionDestination] = []
        let presenter = SessionMenu(model: model, form: form) {
            if form.page == .session, let destination = form.sessionDestination { opened.append(destination) }
        }
        let root = presenter.menu
        presenter.menuNeedsUpdate(root)
        let options = try #require(root.item(withTitle: tr("Watch options", "守候选项"))?.submenu)
        func choose(_ title: String, in menu: NSMenu) throws {
            let item = try #require(menu.item(withTitle: title))
            #expect(item.isEnabled)
            menu.performActionForItem(at: menu.index(of: item))
            presenter.menuNeedsUpdate(root)
        }
        for destination in [SessionDestination.deadline, .reasons, .followApp, .history] {
            form.page = .connect
            #expect(form.sessionDestination == nil)
            try choose(destination.title, in: destination == .deadline ? root : options)
        }
        #expect(opened == [.deadline, .reasons, .followApp, .history])
        #expect(appReads == 0 && presenter.countdownTimer == nil)

        for scene in SessionScene.allCases {
            try choose(scene.title, in: options)
            #expect(model.scene == scene)
            #expect(options.item(withTitle: scene.title)?.state == .on)
            #expect(root.items.first?.title.contains(model.sceneEffects) == true)
            #expect(!model.marksDurationPreset(model.sessionLength))
        }
        #expect(model.afterManualSummary.contains(tr("AC power", "已接通电源")))
        let deadline = model.end
        let pause = try #require(options.item(withTitle: tr("Pause auto watch for 1 hour", "暂停自动守候 1 小时")))
        try choose(pause.title, in: options)
        #expect(model.end == deadline && model.automaticReasons.isEmpty)
        let until = try #require(model.automaticPausedUntil)
        #expect(abs(until.timeIntervalSinceNow - 3_600) < 5)
        try choose(pause.title, in: options)
        #expect(model.automaticPausedUntil == nil && model.end == deadline)
        #expect(appReads == 0 && presenter.countdownTimer == nil)
    }
}
