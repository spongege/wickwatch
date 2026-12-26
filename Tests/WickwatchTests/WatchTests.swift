import Foundation
import Testing
@testable import Wickwatch

struct WatchTests {
    let t = Date(timeIntervalSince1970: 1750000000)
    func row(_ id: Int, _ parent: Int, _ name: String, _ cpu: Double) -> ProcessRow {
        ProcessRow(pid: id, parent: parent, cpu: cpu, name: name)
    }
    @Test func testProcessTablePreservesSpacesAndParsesHours() {
        let item = ProcessRow.parse("  81 9 1:02:03.25 /X Y/bin/Codex"[...])
        #expect((item) == row(81, 9, "codex", 3723.25))
        #expect((ProcessRow.parse("truncated"[...])) == nil)
    }
    @Test func testDesktopAppIsDistinctFromCLI() {
        let gui = ProcessRow.parse(" 1 0 0:02.0 /Applications/Codex.app/Contents/MacOS/Codex"[...])
        #expect(gui?.name == "codex.app")
    }
    @Test func testPresenceAndExactName() {
        var scanner = ProcessScanner()
        #expect((scanner.sample([row(1,0,"codex",0), row(2,0,"notcodex",1)], names: ["codex"], mode: .presence)) == ["codex"])
    }
    @Test func testActivityRequiresDeltaAndIncludesWorkers() {
        var scanner = ProcessScanner()
        let agent = row(5, 1, "claude", 0)
        #expect((scanner.sample([agent, row(8,5,"swiftc",2)], names: ["claude"], mode: .activity)) == [])
        #expect((scanner.sample([agent, row(8,5,"swiftc",3)], names: ["claude"], mode: .activity)) == ["claude"])
        #expect((scanner.sample([agent, row(8,5,"swiftc",3)], names: ["claude"], mode: .activity)) == [])
    }
    @Test func testReusedChildAndCycleDoNotClaimActivity() {
        var scanner = ProcessScanner()
        _ = scanner.sample([row(5,6,"a",0), row(6,5,"b",0)], names: ["codex"], mode: .activity)
        #expect((scanner.sample([row(5,6,"a",1), row(6,5,"b",1)], names: ["codex"], mode: .activity)) == [])
        #expect((scanner.sample([row(5,1,"codex",100)], names: ["codex"], mode: .activity)) == [])
    }
    @Test func testGraceExpiresAtBoundary() {
        var p = WatchPolicy()
        #expect((p.tick(now: t, idle: 0, mode: .activity, signalAt: t, protected: false)) == .agents)
        #expect((p.tick(now: t.addingTimeInterval(89), idle: 0, mode: .activity, signalAt: nil, protected: false)) == .grace)
        #expect((p.tick(now: t.addingTimeInterval(90), idle: 0, mode: .activity, signalAt: nil, protected: false)) == .none)
    }
    @Test func testManualExpiryFallsBackToAgent() {
        var p = WatchPolicy()
        p.start(minutes: 1, now: t, waitForIdle: false)
        #expect((p.tick(now: t, idle: 0, mode: .presence, signalAt: t, protected: false)) == .manual)
        #expect((p.tick(now: t.addingTimeInterval(60), idle: 0, mode: .presence, signalAt: t.addingTimeInterval(60), protected: false)) == .agents)
        #expect((p.manualUntil) == nil)
    }
    @Test func testProtectionClearsGraceButKeepsManualChoice() {
        var p = WatchPolicy()
        _ = p.tick(now: t, idle: 0, mode: .activity, signalAt: t, protected: false)
        #expect((p.tick(now: t, idle: 0, mode: .activity, signalAt: t, protected: true)) == .none)
        #expect((p.lastSignal) == nil)
        p.start(minutes: 0, now: t, waitForIdle: false)
        #expect((p.tick(now: t, idle: 0, mode: .activity, signalAt: t, protected: true)) == .manual)
        #expect((p.manualUntil) == .distantFuture)
    }
    @Test func testIdleArmingAndCancel() {
        var p = WatchPolicy()
        p.start(minutes: 25, now: t, waitForIdle: true)
        #expect((p.tick(now: t, idle: 299, mode: .off, signalAt: nil, protected: false)) == .none)
        #expect((p.tick(now: t, idle: 300, mode: .off, signalAt: nil, protected: false)) == .manual)
        #expect((p.manualUntil) == t.addingTimeInterval(1500))
        p.cancelManual()
        #expect((p.pendingMinutes) == nil)
        #expect((p.manualUntil) == nil)
    }
    @Test func testRemoteHostAndIPv6() {
        #expect((RemoteAddress.url(host: " desk.local ")?.absoluteString) == "vnc://desk.local")
        #expect((RemoteAddress.url(host: "::1")?.absoluteString) == "vnc://[::1]")
        #expect((RemoteAddress.url(host: "[::1]")) == RemoteAddress.url(host: "::1"))
        #expect((RemoteAddress.url(host: "192.168.1.4")?.scheme) == "vnc")
    }
    @Test func testRejectRemoteCredentialsOrOtherSchemes() {
        for bad in ["", "vnc://desk", "name@host", "host:5900", "host/path", "a..b", "-x", "foo?bar", "[hello]", "host\nfoo"] {
            #expect((RemoteAddress.url(host: bad)) == nil)
        }
    }
}
