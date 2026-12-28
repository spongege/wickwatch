import Foundation
import Testing
@testable import Wickwatch

struct RuntimeTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func wakesOnlyForTheEarliestRelevantDeadline() {
        var policy = WatchPolicy()
        func wake(_ nextSample: Date? = nil, idle: TimeInterval = 0, failed: Bool = false) -> Date? {
            policy.nextWake(at: now, idle: idle, nextSample: nextSample, retryAssertion: failed)
        }

        #expect(wake() == nil)
        policy.start(minutes: 0, now: now, waitForIdle: false)
        #expect(wake() == nil)
        #expect(wake(failed: true) == now.addingTimeInterval(3))
        policy.start(minutes: 2, now: now, waitForIdle: false)
        #expect(wake() == now.addingTimeInterval(120))
        #expect(wake(now.addingTimeInterval(3)) == now.addingTimeInterval(3))

        policy.start(minutes: 0, now: now, waitForIdle: true)
        #expect(wake(idle: 240) == now.addingTimeInterval(60))
        _ = policy.tick(now: now, idle: 300, mode: .off, signalAt: nil, protected: false)
        #expect(wake() == nil)
        policy.cancelManual()
        _ = policy.tick(now: now, idle: 0, mode: .presence, signalAt: now, protected: false)
        #expect(wake() == now.addingTimeInterval(90))
        #expect(wake(now.addingTimeInterval(100)) == now.addingTimeInterval(90))
    }

    @Test @MainActor func modelSchedulesAndReleasesTheActualTimer() throws {
        let domain = "Wickwatch.tests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let model = LampState(prefs: defaults)
        defer { model.stop() }
        var callbacks = 0
        model.appearanceChanged = { callbacks += 1 }
        model.launch()
        model.launch()
        model.cancel()
        #expect(model.scheduledWake == nil)
        #expect(callbacks == 1)
        model.start(minutes: 1, delayed: false)
        #expect(model.scheduledWake == model.end)
        let end = try #require(model.end)
        model.addQuarterHour()
        #expect(model.scheduledWake == end.addingTimeInterval(900))
        model.start(minutes: 0, delayed: false)
        #expect(model.active)
        #expect(model.scheduledWake == nil)
        model.stop()
        #expect(!model.manual && !model.active)
        #expect(model.scheduledWake == nil)
        model.launch()
        #expect(model.scheduledWake == nil)
    }

    @Test @MainActor func timebaseChangeReplacesTheTimerEvenForTheSameDeadline() throws {
        let domain = "Wickwatch.tests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let model = LampState(prefs: defaults)
        defer { model.stop() }
        model.launch()
        model.start(minutes: 25, delayed: false)
        let deadline = try #require(model.end)
        let original = try #require(model.clock)
        model.timebaseChanged()
        let restored = try #require(model.clock)
        #expect(original !== restored)
        #expect(!original.isValid && restored.isValid)
        #expect(restored.fireDate == deadline)
    }

    @Test @MainActor func quickScanReusesCurrentPowerReading() async throws {
        let domain = "Wickwatch.tests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        var reads = 0
        let baseline = Date().addingTimeInterval(86_400)
        var elapsed: TimeInterval = 0
        let model = LampState(prefs: defaults, scanTime: { ScanInstant(date: baseline.addingTimeInterval(elapsed), uptime: elapsed) },
                              powerLimited: { _ in reads += 1; return false }, presenceScan: { _ in ["codex"] })
        defer { model.stop() }
        model.mode = .presence
        model.launch()
        let work = try #require(model.sampleTask)
        elapsed = 0.1  // A fast scan, regardless of when the shared CI runner resumes this actor.
        await work.value
        #expect(reads == 1)
        #expect(model.active)
        #expect(model.scheduledWake != nil)
    }

    @Test @MainActor func slowScanChecksPowerIndependentlyAndRejectsStaleResult() async throws {
        let domain = "Wickwatch.tests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let finish = DispatchSemaphore(value: 0)
        let (started, signalStarted) = AsyncStream<Void>.makeStream()
        var reads = 0
        var paused = false
        let baseline = Date().addingTimeInterval(86_400)
        var elapsed: TimeInterval = 0
        let model = LampState(prefs: defaults, scanTime: { ScanInstant(date: baseline.addingTimeInterval(elapsed), uptime: elapsed) },
                              powerLimited: { _ in reads += 1; return paused }, presenceScan: { _ in
            signalStarted.yield(())
            signalStarted.finish()
            finish.wait()
            return ["codex"]
        })
        defer { model.stop(); finish.signal() }
        model.mode = .presence
        model.launch()
        let work = try #require(model.sampleTask)
        var iterator = started.makeAsyncIterator()
        _ = await iterator.next()
        let powerTick = try #require(model.clock)
        #expect(powerTick.fireDate == baseline.addingTimeInterval(3))
        elapsed = 3
        powerTick.fire()
        #expect(reads == 2 && model.sampleTask != nil)
        let readsBeforeFinish = reads
        elapsed = 4
        paused = true
        finish.signal()
        await work.value
        #expect(reads > readsBeforeFinish)
        #expect(model.limited && !model.active)
        #expect(model.agents.isEmpty)
        #expect(model.scheduledWake != nil)
    }

    @Test func fourMinuteIdleStartsAtTheConfiguredBoundary() {
        var policy = WatchPolicy(idleMinutes: 4)
        policy.start(minutes: 25, now: now, waitForIdle: true)
        #expect(policy.nextWake(at: now, idle: 239, nextSample: nil, retryAssertion: false) == now.addingTimeInterval(1))
        #expect((policy.tick(now: now, idle: 239, mode: .off, signalAt: nil, protected: false)) == .none)
        #expect((policy.tick(now: now, idle: 240, mode: .off, signalAt: nil, protected: false)) == .manual)
        #expect(policy.manualUntil == now.addingTimeInterval(25 * 60))
    }

    @Test @MainActor func thresholdsRestoreAndApplyToPowerSampling() throws {
        let domain = "Wickwatch.thresholds." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }
        prefs.set(0, forKey: "idleMinutes")
        prefs.set(999, forKey: "batteryThreshold")
        var checked = 0
        let model = LampState(prefs: prefs, powerLimited: { checked = $0; return true })
        defer { model.stop() }
        #expect(model.idleMinutes == 5 && model.batteryThreshold == 20)
        model.idleMinutes = 4
        model.batteryThreshold = 30
        model.mode = .presence
        model.launch()
        #expect(checked == 30 && model.limited)
        model.batteryThreshold = 25
        #expect(checked == 25)
        let restored = LampState(prefs: prefs)
        #expect(restored.idleMinutes == 4 && restored.batteryThreshold == 25)
    }

    @Test func presenceAndOffDoNotKeepAnActivityBaseline() {
        let agent = ProcessRow(pid: 5, parent: 1, cpu: 0, name: "codex")
        let worker = ProcessRow(pid: 8, parent: 5, cpu: 0, name: "swift")
        let busy = ProcessRow(pid: 8, parent: 5, cpu: 1, name: "swift")
        var scanner = ProcessScanner()
        let names = ProcessScanner.names(in: " CLI , CodeX , ,")
        #expect(names.contains("cli") && names.contains("codex") && !names.contains(""))
        for mode in [WatchMode.presence, .off] {
            _ = scanner.sample([agent, worker], names: names, mode: .activity)
            _ = scanner.sample([agent, worker], names: names, mode: mode)
            #expect((scanner.sample([agent, busy], names: names, mode: .activity)).isEmpty)
        }
    }

    @Test func presenceWithoutCPUFieldsUsesTheSameExactNamesAsActivity() {
        let listing = """
         /Applications/Codex.app/Contents/MacOS/Codex
         /Users/test/Tools With Spaces/bin/CoDeX
           custom agent
         unlisted
         codex
        """
        #expect(Mac.matchPresentAgents(in: listing, names: ["custom agent", "codex"]) == ["codex", "custom agent"])
        #expect(Mac.matchPresentAgents(in: listing, names: ["codex.app"]) == ["codex.app"])
        #expect(Mac.matchPresentAgents(in: "", names: ["codex"]).isEmpty)
    }

    @Test func backwardClockChangeKeepsGraceBoundedAndForwardJumpExpiresIt() {
        var policy = WatchPolicy()
        _ = policy.tick(now: now, idle: 0, mode: .presence, signalAt: now, protected: false)
        let past = now.addingTimeInterval(-3_600)
        #expect((policy.tick(now: past, idle: 0, mode: .presence, signalAt: nil, protected: false)) == .grace)
        #expect(policy.nextWake(at: past, idle: 0, nextSample: nil, retryAssertion: false) == past.addingTimeInterval(90))
        #expect((policy.tick(now: now, idle: 0, mode: .presence, signalAt: nil, protected: false)) == .none)
        #expect((policy.tick(now: past, idle: 0, mode: .presence, signalAt: nil, protected: false)) == .none)
    }

    @Test func delayedProcessResultsCannotExtendOrReviveExpiredGrace() {
        var policy = WatchPolicy()
        let observed = now.addingTimeInterval(1)
        let almostExpired = observed.addingTimeInterval(89)
        let expires = observed.addingTimeInterval(90)
        #expect((policy.tick(now: almostExpired, idle: 0, mode: .presence, signalAt: observed, protected: false)) == .agents)
        #expect(policy.lastSignal == observed)
        #expect(policy.nextWake(at: almostExpired, idle: 0, nextSample: nil, retryAssertion: false) == expires)
        #expect((policy.tick(now: expires, idle: 0, mode: .presence, signalAt: nil, protected: false)) == .none)
        for completion in [expires, expires.addingTimeInterval(60)] {
            #expect(!WatchPolicy.acceptsSample(started: observed, at: completion))
            #expect((policy.tick(now: completion, idle: 0, mode: .presence, signalAt: observed, protected: false)) == .none)
            #expect(policy.lastSignal == nil)
        }
        #expect(!WatchPolicy.acceptsSample(started: observed, at: now))
    }

    @Test func fiveMinuteGraceUsesTheOriginalObservationAndRejectsStaleSamples() {
        var policy = WatchPolicy(grace: .fiveMinutes)
        _ = policy.tick(now: now, idle: 0, mode: .presence, signalAt: now, protected: false)
        let beforeEnd = now.addingTimeInterval(299)
        #expect((policy.tick(now: beforeEnd, idle: 0, mode: .presence, signalAt: nil, protected: false)) == .grace)
        #expect(policy.nextWake(at: beforeEnd, idle: 0, nextSample: nil, retryAssertion: false) == now.addingTimeInterval(300))
        #expect((policy.tick(now: now.addingTimeInterval(300), idle: 0, mode: .presence, signalAt: nil, protected: false)) == .none)
        for age in [90.0, 150.0] {
            let completed = now.addingTimeInterval(age)
            #expect(!policy.acceptsSignal(started: now, at: completed))
            #expect((policy.tick(now: completed, idle: 0, mode: .presence, signalAt: now, protected: false)) == .none)
        }
    }

    @Test func changingGraceReschedulesOnlyAnUnexpiredWatch() {
        var policy = WatchPolicy()
        _ = policy.tick(now: now, idle: 0, mode: .activity, signalAt: now, protected: false)
        let changed = now.addingTimeInterval(45)
        policy.changeGrace(to: .fiveMinutes, at: changed)
        #expect(policy.nextWake(at: changed, idle: 0, nextSample: nil, retryAssertion: false) == now.addingTimeInterval(300))
        policy.changeGrace(to: .short, at: changed)
        #expect((policy.tick(now: changed, idle: 0, mode: .activity, signalAt: nil, protected: false)) == .none)
        #expect(!policy.acceptsSignal(started: now, at: changed))
        // A settings action can arrive just before the expired timer's callback runs.
        _ = policy.tick(now: changed, idle: 0, mode: .activity, signalAt: changed, protected: false)
        let expired = changed.addingTimeInterval(30)
        policy.changeGrace(to: .fiveMinutes, at: expired)
        #expect((policy.tick(now: expired, idle: 0, mode: .activity, signalAt: nil, protected: false)) == .none)
    }

    @Test @MainActor func gracePreferenceRestoresAndDoesNotInterruptManualSessions() throws {
        let domain = "Wickwatch.tests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        #expect(LampState(prefs: defaults).agentGrace == .standard)
        defaults.set(-10, forKey: AgentGrace.preference)
        #expect(LampState(prefs: defaults).agentGrace == .standard)
        defaults.set("bad", forKey: AgentGrace.preference)
        let model = LampState(prefs: defaults)
        #expect(model.agentGrace == .standard)
        defer { model.stop() }
        model.launch()
        model.start(minutes: 25, delayed: false)
        let deadline = try #require(model.end)
        model.agentGrace = .fiveMinutes
        #expect(model.active && model.scheduledWake == deadline)
        #expect(defaults.integer(forKey: AgentGrace.preference) == 300)
        model.stop()
        model.launch()
        #expect(model.agentGrace == .fiveMinutes && !model.active && model.scheduledWake == nil)
        #expect(LampState(prefs: defaults).agentGrace == .fiveMinutes)
    }

    @Test func relatedWorkersAreAttributedToTheirNearestAgent() {
        let names: Set<String> = ["claude", "codex"]
        func tree(cpu: Double) -> [ProcessRow] {
            [
                ProcessRow(pid: 8, parent: 6, cpu: cpu, name: "compiler"),
                ProcessRow(pid: 7, parent: 6, cpu: cpu, name: "compiler"),
                ProcessRow(pid: 6, parent: 5, cpu: 0, name: "shell"),
                ProcessRow(pid: 5, parent: 2, cpu: 0, name: "codex"),
                ProcessRow(pid: 2, parent: 1, cpu: 0, name: "claude"),
            ]
        }
        var scanner = ProcessScanner()
        _ = scanner.sample(tree(cpu: 0), names: names, mode: .activity)
        #expect((scanner.sample(tree(cpu: 1), names: names, mode: .activity)) == ["codex"])
        #expect((scanner.sample([], names: names, mode: .activity)).isEmpty)
        #expect((scanner.sample(tree(cpu: 2), names: names, mode: .activity)).isEmpty)
    }
}
