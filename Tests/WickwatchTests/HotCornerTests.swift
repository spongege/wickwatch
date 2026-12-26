import AppKit
import Testing
@testable import Wickwatch

struct HotCornerTests {
    let main = CGRect(x: 0, y: 0, width: 1000, height: 800)
    let left = CGRect(x: -700, y: -100, width: 700, height: 900)

    @Test func cornersAreOptInAndRespectSystemDefaults() {
        let suite = "Wickwatch.corners.tests." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        for corner in ScreenCorner.allCases {
            #expect(corner.action(in: prefs) == .none)
            #expect(corner.isReserved(dockValue: nil) == (corner == .bottomRight))
            #expect(!corner.isReserved(dockValue: 0))
            #expect(!corner.isReserved(dockValue: 1))
            #expect(corner.isReserved(dockValue: 14))
        }
        prefs.set(CornerAction.showPanel.rawValue, forKey: ScreenCorner.topLeft.preferenceKey)
        #expect(ScreenCorner.topLeft.action(in: prefs) == .showPanel)
        #expect(ScreenCorner.topRight.action(in: prefs) == .none)
        prefs.set("old-action", forKey: ScreenCorner.topLeft.preferenceKey)
        #expect(ScreenCorner.topLeft.action(in: prefs) == .none)
    }

    @Test func hitTestingUsesFullDisplayFramesAndResolvesSharedEdges() {
        let screens = [left, main]
        #expect(CornerHit.at(CGPoint(x: 0, y: 800), on: screens) == CornerHit(frame: main, corner: .topLeft))
        #expect(CornerHit.at(CGPoint(x: -0.5, y: 799), on: screens) == CornerHit(frame: left, corner: .topRight))
        #expect(CornerHit.at(CGPoint(x: -700, y: -99), on: screens) == CornerHit(frame: left, corner: .bottomLeft))
        #expect(CornerHit.at(CGPoint(x: 999, y: 1), on: screens) == CornerHit(frame: main, corner: .bottomRight))
        #expect(CornerHit.at(CGPoint(x: 100, y: 799), on: screens) == nil)
        #expect(CornerHit.at(CGPoint(x: -705, y: -90), on: screens) == nil)
        let upper = main.offsetBy(dx: 0, dy: main.height)
        #expect(CornerHit.at(CGPoint(x: 0, y: main.maxY), on: [upper, main]) == CornerHit(frame: main, corner: .topLeft))
    }

    @Test func dwellFiresOnceAndRearmsAfterLeaving() {
        var dwell = CornerDwell()
        let hit = CornerHit(frame: main, corner: .topLeft)
        dwell.record(hit, buttonEvent: false, timestamp: 7)
        #expect(dwell.confirm(hit, buttonDown: false, uptime: 7.49, lastPointerEvent: 7) == nil)
        #expect(dwell.confirm(hit, buttonDown: false, uptime: 7.50, lastPointerEvent: 7) == .topLeft)
        #expect(dwell.confirm(hit, buttonDown: false, uptime: 12, lastPointerEvent: 7) == nil)
        dwell.record(nil, buttonEvent: false, timestamp: 13)
        dwell.record(hit, buttonEvent: false, timestamp: 14)
        #expect(dwell.confirm(hit, buttonDown: false, uptime: 14.5, lastPointerEvent: 14) == .topLeft)
    }

    @Test func dragSuppressesEntireVisitAndChangingDisplayRestartsDwell() {
        var dwell = CornerDwell()
        let a = CornerHit(frame: main, corner: .topLeft)
        let b = CornerHit(frame: left, corner: .topLeft)
        dwell.record(a, buttonEvent: true, timestamp: 0)
        #expect(dwell.confirm(a, buttonDown: false, uptime: 2, lastPointerEvent: 0) == nil)
        dwell.record(b, buttonEvent: false, timestamp: 3)
        dwell.record(b, buttonEvent: true, timestamp: 3.2)
        #expect(dwell.confirm(b, buttonDown: false, uptime: 4, lastPointerEvent: 3.2) == nil)
        dwell.record(a, buttonEvent: false, timestamp: 5)
        dwell.record(b, buttonEvent: false, timestamp: 5.4)
        #expect(dwell.confirm(b, buttonDown: false, uptime: 5.5, lastPointerEvent: 5.4) == nil)
        #expect(dwell.confirm(b, buttonDown: false, uptime: 6, lastPointerEvent: 5.4) == .topLeft)
    }

    @Test func queuedLeaveAndReentryCannotTriggerOnThePreviousDeadline() {
        var dwell = CornerDwell()
        let hit = CornerHit(frame: main, corner: .topLeft)
        dwell.record(hit, buttonEvent: false, timestamp: 7)
        // Both events are still queued on the main thread at the old deadline.
        #expect(dwell.confirm(hit, buttonDown: false, uptime: 7.5, lastPointerEvent: 7.48) == nil)
        dwell.record(nil, buttonEvent: false, timestamp: 7.44)
        dwell.record(hit, buttonEvent: false, timestamp: 7.48)
        #expect(dwell.confirm(hit, buttonDown: false, uptime: 7.97, lastPointerEvent: 7.48) == nil)
        #expect(dwell.confirm(hit, buttonDown: false, uptime: 8, lastPointerEvent: 7.48) == .topLeft)
        // Ignore an older callback delivered after this visit finished.
        dwell.record(nil, buttonEvent: false, timestamp: 7.44)
        dwell.record(hit, buttonEvent: false, timestamp: 7.48)
        #expect(dwell.deadline == nil)
    }

    @Test func deadlineChecksLivePositionAndButtons() {
        var dwell = CornerDwell()
        let a = CornerHit(frame: main, corner: .topLeft)
        let b = CornerHit(frame: left, corner: .topRight)
        dwell.record(a, buttonEvent: false, timestamp: 2)
        #expect(dwell.confirm(b, buttonDown: false, uptime: 3, lastPointerEvent: 2.98) == nil)
        #expect(dwell.deadline == 3.5)
        #expect(dwell.confirm(b, buttonDown: true, uptime: 3.5, lastPointerEvent: 3.48) == nil)
        #expect(dwell.deadline == nil)
    }

    @MainActor @Test func eventLocationUsesRecordedGlobalAppKitCoordinates() throws {
        let primary = try #require(NSScreen.screens.first)
        // A Quartz point above and left of the primary display.
        let location = CGPoint(x: -300, y: -95)
        let quartz = try #require(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved,
                                          mouseCursorPosition: location, mouseButton: .left))
        let event = try #require(NSEvent(cgEvent: quartz))
        #expect(HotCornerMonitor.screenPoint(for: event) == CGPoint(x: -300, y: primary.frame.maxY + 95))
    }
}
