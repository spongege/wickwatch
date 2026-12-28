import AppKit
import Testing
@testable import Wickwatch

@MainActor
struct SessionMenuTests {
    @Test func menuThemesKeepNativeActionsAndDistinctTemplateGlyphs() throws {
        _ = NSApplication.shared
        let domain = "Wickwatch.menu.themes." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let model = LampState(prefs: prefs)
        defer { model.stop() }
        let general = GeneralSettingsModel(prefs: prefs)
        let presenter = SessionMenu(model: model, general: general) {}
        let menu = presenter.menu
        let header = try #require(menu.items.first)
        let originalActions = menu.items.map(\.action)
        var glyphs = Set<Data>()
        for selected in WickwatchTheme.allCases {
            general.theme = selected
            presenter.menuNeedsUpdate(menu)
            #expect((header.image == nil) == (selected == .classic))
            #expect(menu.items.map(\.action) == originalActions)
            #expect(presenter.countdownTimer == nil)
            for lit in [false, true] {
                let image = menuGlyph(lit: lit, theme: selected)
                #expect(image.isTemplate && image.size == NSSize(width: 20, height: 18))
                let tiff = try #require(image.tiffRepresentation)
                let bitmap = try #require(NSBitmapImageRep(data: tiff))
                var mask = Data()
                for y in 0..<bitmap.pixelsHigh {
                    for x in 0..<bitmap.pixelsWide {
                        mask.append((bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 ? 1 : 0)
                    }
                }
                #expect(mask.contains(1) && glyphs.insert(mask).inserted)
            }
        }
        general.theme = .classic
        presenter.menuNeedsUpdate(menu)
        #expect(header.image == nil)
    }

    @Test func choosingThemesUpdatesSettingsAndOpenMenuWithoutRestartingTheSession() throws {
        _ = NSApplication.shared
        let domain = "Wickwatch.menu.theme-selection." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        prefs.set(WickwatchTheme.naruto.rawValue, forKey: WickwatchTheme.preference)
        let general = GeneralSettingsModel(prefs: prefs)
        var applied = [WickwatchTheme]()
        general.onThemeChange = { applied.append($0) }
        let model = LampState(prefs: prefs)
        defer { model.stop() }
        let presenter = SessionMenu(model: model, general: general) {}
        let menu = presenter.menu
        let choices = try #require(menu.item(withTitle: tr("Interface theme", "界面主题"))?.submenu)
        let expectedTitles = WickwatchTheme.allCases.map(\.title)
        #expect(choices.items.map(\.title) == expectedTitles)
        #expect(choices.items.allSatisfy { $0.image?.isTemplate == true && $0.isEnabled })
        func checkedTitles() -> [String] { choices.items.filter { $0.state == .on }.map(\.title) }
        #expect(checkedTitles() == [WickwatchTheme.naruto.title])
        model.start(minutes: 30, delayed: false)
        let deadline = try #require(model.end)
        presenter.menuNeedsUpdate(menu)
        presenter.menuWillOpen(menu)
        let timer = try #require(presenter.countdownTimer)
        for selected in WickwatchTheme.allCases {
            let item = try #require(choices.item(withTitle: selected.title))
            choices.performActionForItem(at: choices.index(of: item))
            #expect(general.theme == selected && WickwatchTheme.load(from: prefs) == selected)
            #expect(checkedTitles() == [selected.title])
            #expect(presenter.countdownTimer === timer && model.end == deadline)
        }
        #expect(applied == WickwatchTheme.allCases)
        general.theme = .onePiece
        #expect(checkedTitles() == [WickwatchTheme.onePiece.title])
        #expect(presenter.countdownTimer === timer && timer.isValid && model.end == deadline)
        presenter.menuDidClose(menu)
        #expect(!timer.isValid && presenter.countdownTimer == nil)
        general.theme = .classic
        presenter.menuNeedsUpdate(menu)
        #expect(checkedTitles() == [WickwatchTheme.classic.title])
    }

    @Test func formatsCountdownAtMinuteAndHourBoundaries() {
        let fixtures: [(TimeInterval, String)] = [
            (-0.2, "00:00"), (0, "00:00"), (0.2, "00:01"), (59.1, "01:00"),
            (60, "01:00"), (3_599, "59:59"), (3_599.2, "1:00:00"),
            (3_661, "1:01:01"), (43_200, "12:00:00"),
        ]
        for (interval, expected) in fixtures {
            #expect(SessionMenu.countdown(interval) == expected)
        }
    }

    @Test func nativeMenuActionsUseTheSelectedSessionAndAgentPreferences() throws {
        _ = NSApplication.shared
        let domain = "Wickwatch.menu.tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        prefs.set(WatchMode.presence.rawValue, forKey: "lastWatchMode")
        let model = LampState(prefs: prefs)
        defer { model.stop() }
        var openings = 0
        let presenter = SessionMenu(model: model) { openings += 1 }
        let menu = presenter.menu
        let header = try #require(menu.items.first)
        func item(_ title: String) throws -> NSMenuItem {
            try #require(menu.item(withTitle: title))
        }
        func choose(_ title: String) throws {
            let target = try item(title)
            #expect(target.isEnabled)
            menu.performActionForItem(at: menu.index(of: target))
            presenter.menuNeedsUpdate(menu)
        }
        let start = tr("Start manual session", "开始手动守候")
        let extend = tr("Extend by 15 minutes", "延长 15 分钟")
        let agent = tr("Agent watch", "Agent 守候")
        model.sessionLength = .custom
        model.customMinutes = 0
        presenter.menuNeedsUpdate(menu)
        #expect(!header.isEnabled && header.title == model.headline)
        let startItem = try item(start)
        let extendItem = try item(extend)
        #expect(!startItem.isEnabled && !extendItem.isEnabled)

        model.customMinutes = 37
        model.startWhenIdle = true
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .init(rawValue: ~0)!)
        presenter.menuNeedsUpdate(menu)
        try choose(start)
        // A quiet CI desktop may have already crossed the real five-minute idle threshold.
        if model.waiting {
            #expect(header.title == tr("Manual session · Waiting for idle", "手动守候 · 等待空闲"))
            try choose(tr("Cancel pending session", "取消等待中的守候"))
        } else {
            #expect(idle >= 299 && model.end != nil)
            try choose(tr("End manual session", "结束手动守候"))
        }
        #expect(!model.manual)
        model.startWhenIdle = false
        try choose(start)
        let deadline = try #require(model.end)
        #expect(abs(deadline.timeIntervalSinceNow - 37 * 60) < 5)
        try choose(extend)
        #expect(model.end == deadline.addingTimeInterval(900))
        try choose(tr("End manual session", "结束手动守候"))
        #expect(!model.manual)
        let agentItem = try item(agent)
        try choose(agent)
        #expect(model.mode == .presence && agentItem.state == .on)
        try choose(agent)
        #expect(model.mode == .off && agentItem.state == .off)
        let displayTitle = tr("Keep display on", "保持屏幕常亮")
        let lanternTitle = tr("Desktop lantern", "桌面提灯")
        let displayItem = try item(displayTitle)
        let lanternItem = try item(lanternTitle)
        #expect(displayItem.state == .off && lanternItem.state == .on)
        try choose(displayTitle)
        try choose(lanternTitle)
        #expect(model.keepDisplay && displayItem.state == .on && prefs.bool(forKey: "display"))
        #expect(!model.companion && lanternItem.state == .off && !prefs.bool(forKey: "companion"))
        #expect(!model.manual && !model.active)
        try choose(lanternTitle)
        #expect(model.companion && lanternItem.state == .on)
        try choose(tr("Open controls…", "打开控制面板…"))
        #expect(openings == 1)
    }

    @Test func countdownTimerExistsOnlyWhileTrackingAFiniteSession() async throws {
        _ = NSApplication.shared
        let domain = "Wickwatch.menu.tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        let model = LampState(prefs: prefs)
        defer { model.stop() }
        let presenter = SessionMenu(model: model) {}
        let menu = presenter.menu
        model.start(minutes: 1, delayed: false)
        presenter.menuNeedsUpdate(menu)
        let header = try #require(menu.items.first)
        // Read the actual displayed timestamp. Other native suites can occupy the main
        // actor for seconds before this async test resumes on a shared CI machine.
        func showsDeadline(_ end: Date, between earliest: Date, and latest: Date) -> Bool {
            let fields = header.title.components(separatedBy: CharacterSet(charactersIn: "0123456789:").inverted)
            guard let displayed = fields.first(where: { $0.contains(":") }) else { return false }
            let parts = displayed.split(separator: ":")
            guard parts.count == 2, let minutes = Int(parts[0]), let seconds = Int(parts[1]), seconds < 60 else { return false }
            let actual = minutes * 60 + seconds
            let lower = max(0, Int(ceil(end.timeIntervalSince(latest))))
            let upper = max(0, Int(ceil(end.timeIntervalSince(earliest))))
            return (lower...max(lower, upper)).contains(actual)
        }
        let initialEnd = try #require(model.end)
        #expect(showsDeadline(initialEnd, between: initialEnd.addingTimeInterval(-60), and: Date()))
        #expect(presenter.countdownTimer == nil)
        presenter.menuWillOpen(menu)
        let timer = try #require(presenter.countdownTimer)
        #expect(timer.isValid)
        header.title = ""
        timer.fire()
        #expect(!header.title.isEmpty && menu.items.first === header)

        let extendedAt = Date()
        let previous = header.title
        model.addQuarterHour()
        let extendedEnd = try #require(model.end)
        #expect(extendedEnd == initialEnd.addingTimeInterval(900))
        // Allow the published change to reach the menu; the wall clock keeps running.
        let timeout = ProcessInfo.processInfo.systemUptime + 5
        while header.title == previous && ProcessInfo.processInfo.systemUptime < timeout {
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(showsDeadline(extendedEnd, between: extendedAt, and: Date()))
        #expect(presenter.countdownTimer === timer)
        model.cancel()
        try await Task.sleep(for: .milliseconds(15))
        #expect(header.title == model.headline && !timer.isValid && presenter.countdownTimer == nil)

        model.start(minutes: 0, delayed: false)
        try await Task.sleep(for: .milliseconds(15))
        #expect(header.title == tr("Manual session · Unlimited", "手动守候 · 不限时"))
        #expect(presenter.countdownTimer == nil)
        model.start(minutes: 5, delayed: false)
        try await Task.sleep(for: .milliseconds(15))
        let next = try #require(presenter.countdownTimer)
        presenter.menuDidClose(menu)
        #expect(!next.isValid && presenter.countdownTimer == nil)

        let previousTitle = header.title
        model.addQuarterHour()
        try await Task.sleep(for: .milliseconds(15))
        #expect(header.title == previousTitle && presenter.countdownTimer == nil)
        let reopenedAt = Date()
        presenter.menuNeedsUpdate(menu)
        let reopenedEnd = try #require(model.end)
        #expect(showsDeadline(reopenedEnd, between: reopenedAt, and: Date()))
        #expect(menu.items.first === header && presenter.countdownTimer == nil)
    }
}
