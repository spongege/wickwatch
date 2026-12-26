import Foundation
import Testing
@testable import Wickwatch

struct ToolbarTests {
    @Test func respectsThePreferredSideWhenThereIsRoom() {
        let screen = CGRect(x: -1512, y: 150, width: 1512, height: 944)
        let lamp = CGRect(x: -900, y: 600, width: 83, height: 83)

        let below = ToolbarPlacement.below.frame(nextTo: lamp, in: screen)
        #expect(below.maxY <= lamp.minY)
        #expect(abs(below.midX - lamp.midX) <= 1)

        let left = ToolbarPlacement.left.frame(nextTo: lamp, in: screen)
        #expect(left.maxX <= lamp.minX)
        #expect(abs(left.midY - lamp.midY) <= 1)

        let right = ToolbarPlacement.right.frame(nextTo: lamp, in: screen)
        #expect(right.minX >= lamp.maxX)
        #expect(abs(right.midY - lamp.midY) <= 1)
    }

    @Test func allActionsStayVisibleAtEveryCornerOfASecondaryDisplay() {
        let screen = CGRect(x: -1440, y: -600, width: 1440, height: 872)
        for x in [screen.minX, screen.maxX - 83] {
            for y in [screen.minY, screen.maxY - 83] {
                let lamp = CGRect(x: x, y: y, width: 83, height: 83)
                for placement in ToolbarPlacement.allCases {
                    let frame = placement.frame(nextTo: lamp, in: screen)
                    #expect(screen.contains(frame))
                    #expect(frame.size == placement.size)
                    let overlap = lamp.intersection(frame)
                    #expect(overlap.isEmpty)

                    switch placement {
                    case .below:
                        #expect(y == screen.minY ? frame.minY >= lamp.maxY : frame.maxY <= lamp.minY)
                    case .left, .right:
                        #expect(x == screen.minX ? frame.minX >= lamp.maxX : frame.maxX <= lamp.minX)
                    }
                }
            }
        }
    }

    @Test func flipsBelowOnlyWhenTheAvailableSpaceIsTooSmall() {
        let screen = CGRect(x: 100, y: 80, width: 800, height: 600)
        let size = ToolbarPlacement.below.size
        let lamp = CGRect(x: 350, y: screen.minY + size.height, width: 83, height: 83)
        let exactFit = ToolbarPlacement.below.frame(nextTo: lamp, in: screen)
        #expect(exactFit.minY == screen.minY)

        let lowerLamp = lamp.offsetBy(dx: 0, dy: -1)
        let flipped = ToolbarPlacement.below.frame(nextTo: lowerLamp, in: screen)
        #expect(flipped.minY >= lowerLamp.maxY)
    }

    @Test @MainActor func toggleRestoresThePreviouslyActiveAgentModeAfterRelaunch() throws {
        let domain = "WickwatchTests.toolbar." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        prefs.set(WatchMode.presence.rawValue, forKey: "mode")

        let previous = LampState(prefs: prefs)
        previous.toggleAgentWatch()
        #expect(previous.mode == .off)

        let relaunched = LampState(prefs: prefs)
        defer { relaunched.stop() }
        #expect(relaunched.mode == .off)
        relaunched.toggleAgentWatch()
        #expect(relaunched.mode == .presence)
    }

    @Test @MainActor func firstToggleDefaultsToActivityForUnknownOrDisabledPreviousMode() throws {
        let domain = "WickwatchTests.toolbar." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        for value in [nil, "off", "unrecognized"] as [String?] {
            prefs.removePersistentDomain(forName: domain)
            prefs.set(value, forKey: "lastWatchMode")
            let model = LampState(prefs: prefs)
            model.toggleAgentWatch()
            #expect(model.mode == .activity)
            model.stop()
        }
    }
}
