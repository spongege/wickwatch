import Foundation
import Testing
@testable import Wickwatch

struct EdgeDockTests {
    let display = CGRect(x: -1400, y: 80, width: 1400, height: 900)
    let visible = CGRect(x: -1350, y: 110, width: 1350, height: 845)

    @Test func onlySnapsToNearbyExteriorEdgesAcrossLampSizes() {
        for size in LanternSize.allCases {
            let left = CGRect(origin: CGPoint(x: visible.minX + 6, y: visible.midY), size: size.dimensions)
            let right = CGRect(origin: CGPoint(x: visible.maxX - size.points - 10, y: visible.midY), size: size.dimensions)
            let middle = left.offsetBy(dx: 100, dy: 0)
            #expect(LanternDockEdge.snapped(frame: left, display: display, visible: visible, otherDisplays: []) == .left)
            #expect(LanternDockEdge.snapped(frame: right, display: display, visible: visible, otherDisplays: []) == .right)
            #expect(LanternDockEdge.snapped(frame: middle, display: display, visible: visible, otherDisplays: []) == nil)
            let docked = CGRect(origin: LanternDockEdge.right.origin(for: right, in: visible), size: size.dimensions)
            #expect(visible.contains(docked) && docked.maxX == visible.maxX)
            for side in ToolbarPlacement.allCases {
                let bar = side.frame(nextTo: docked, in: visible)
                #expect(visible.contains(bar) && bar.intersection(docked).isEmpty)
            }
        }
    }

    @Test func restoringRightDockFollowsTheNewEdgeAndChecksTheProjectedWindow() throws {
        let old = CGRect(x: 100, y: -200, width: 900, height: 700)
        let wider = CGRect(x: 100, y: -200, width: 1500, height: 700)
        let saved = CGRect(x: old.maxX - 68, y: 100, width: 68, height: 68)
        // A freshly dropped lamp at the old coordinate should not snap. A previously
        // docked lamp keeps the same edge upon launch and when displays reconfigure.
        #expect(LanternDockEdge.snapped(frame: saved, display: wider, visible: wider, otherDisplays: []) == nil)
        let restored = try #require(LanternDockEdge.right.restoredFrame(for: saved, display: wider, visible: wider, otherDisplays: []))
        #expect(restored.maxX == wider.maxX && restored.minY == saved.minY && restored.size == saved.size)
        let partialNeighbor = CGRect(x: wider.maxX, y: restored.maxY - 1, width: 800, height: 450)
        #expect(LanternDockEdge.right.restoredFrame(for: saved, display: wider, visible: wider, otherDisplays: [partialNeighbor]) == nil)
        let atCorner = partialNeighbor.offsetBy(dx: 0, dy: 1)
        #expect(LanternDockEdge.right.restoredFrame(for: saved, display: wider, visible: wider, otherDisplays: [atCorner]) == restored)
    }

    @Test func adjacentDisplaysUsePhysicalBoundariesAndOnlyBlockTheirSharedSpan() {
        // The macOS Dock insets the usable left edge by 50 points. A neighboring physical
        // display still makes that boundary internal over its own vertical extent.
        let neighbor = CGRect(x: display.minX - 900, y: 80, width: 900, height: 450)
        let shared = CGRect(x: visible.minX, y: 300, width: 68, height: 68)
        #expect(LanternDockEdge.snapped(frame: shared, display: display, visible: visible, otherDisplays: [neighbor]) == nil)
        let straddling = shared.offsetBy(dx: 0, dy: 200)
        #expect(LanternDockEdge.snapped(frame: straddling, display: display, visible: visible, otherDisplays: [neighbor]) == nil)
        let exposed = shared.offsetBy(dx: 0, dy: 245)
        #expect(LanternDockEdge.snapped(frame: exposed, display: display, visible: visible, otherDisplays: [neighbor]) == .left)
        let enlarged = LanternSize.large.frame(resizing: exposed, in: visible)
        #expect(LanternDockEdge.snapped(frame: enlarged, display: display, visible: visible, otherDisplays: [neighbor]) == nil)
    }
}
