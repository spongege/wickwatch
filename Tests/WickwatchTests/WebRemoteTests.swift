import CoreGraphics
import Darwin
import Foundation
import Testing
@testable import Wickwatch

struct WebRemoteTests {
    @MainActor private final class Gate {
        private var continuation: CheckedContinuation<Void, Never>?
        private(set) var waiting = false
        private var released = false
        func wait() async {
            if released { return }
            waiting = true
            await withCheckedContinuation { continuation = $0 }
        }
        func release() {
            released = true
            continuation?.resume()
            continuation = nil
        }
        func waitForEntry() async throws {
            let deadline = ContinuousClock.now + .seconds(2)
            while !waiting, ContinuousClock.now < deadline { await Task.yield() }
            try #require(waiting)
        }
    }

    @MainActor private final class ProbeStream: SwitchableCaptureStream {
        var startGate: Gate?
        var starts = 0
        var stops = 0
        func startCapture() async throws {
            starts += 1
            await startGate?.wait()
        }
        func stopCapture() async throws { stops += 1 }
    }

    @Test @MainActor func supersededCaptureCannotInstallOrStopANewerStream() async throws {
        let lifecycle = CaptureStreamLifecycle<ProbeStream>()
        let slowPrepare = Gate()
        let slowStart = Gate()
        defer { slowPrepare.release(); slowStart.release() }
        let first = ProbeStream(), second = ProbeStream(), live = ProbeStream()
        second.startGate = slowStart
        var output: ProbeStream?
        let setOutput: (ProbeStream?, CGDirectDisplayID?) -> Void = { stream, _ in output = stream }
        let preparing = Task { try await lifecycle.start(prepare: {
            await slowPrepare.wait()
            return (first, 1)
        }, setOutput: setOutput) }
        try await slowPrepare.waitForEntry()
        let starting = Task { try await lifecycle.start(prepare: { (second, 2) }, setOutput: setOutput) }
        try await slowStart.waitForEntry()
        try await lifecycle.start(prepare: { (live, 3) }, setOutput: setOutput)
        slowStart.release()
        slowPrepare.release()
        for task in [preparing, starting] {
            switch await task.result {
            case .failure(let error): #expect(error is CancellationError)
            case .success: Issue.record("An obsolete capture request completed")
            }
        }
        #expect(first.starts == 0 && second.stops > 0)
        #expect(output === live && lifecycle.current === live && live.stops == 0)

        let stopped = ProbeStream()
        let gate = Gate()
        defer { gate.release() }
        let last = Task { try await lifecycle.start(prepare: {
            await gate.wait()
            return (stopped, 4)
        }, setOutput: setOutput) }
        try await gate.waitForEntry()
        _ = lifecycle.invalidate()
        gate.release()
        switch await last.result {
        case .failure(let error): #expect(error is CancellationError)
        case .success: Issue.record("Stopped capture installed a new stream")
        }
        #expect(lifecycle.current == nil && output == nil && stopped.starts == 0)
    }

    @Test func rfc6455HandshakeAcceptKeyMatchesStandardTestVector() {
        // RFC 6455 Section 1.3 canonical test vector
        let accept = WebRemoteAuth.webSocketAccept(for: "dGhlIHNhbXBsZSBub25jZQ==")
        #expect(accept == "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=")
    }

    @Test func webSocketCodecRoundTripsMaskedSmallAndMediumFrames() {
        // Client-to-server masked frame for "hello"
        let payload = Array("hello".utf8)
        let mask: [UInt8] = [0x37, 0xFA, 0x21, 0x3D]
        var wire = Data([0x81, UInt8(0x80 | payload.count)])
        wire.append(contentsOf: mask)
        for (i, b) in payload.enumerated() { wire.append(b ^ mask[i & 3]) }

        let decoded = WebSocketCodec.decode(from: &wire)
        #expect(!decoded.invalid)
        #expect(decoded.frame?.opcode == 0x1)
        #expect(decoded.frame?.payload == Data("hello".utf8))
        #expect(wire.isEmpty)

        // Medium 300-byte server frame
        let medium = Data(repeating: 0xAB, count: 300)
        var encoded = WebSocketCodec.encode(opcode: 0x2, payload: medium)
        let roundTrip = WebSocketCodec.decode(from: &encoded)
        #expect(!roundTrip.invalid && roundTrip.frame?.opcode == 0x2 && roundTrip.frame?.payload == medium)
    }

    @Test func constantTimeAuthAndPINFormat() {
        let pin = WebRemoteAuth.randomPIN()
        #expect(pin.count == 6 && pin.allSatisfy(\.isNumber))
        #expect(WebRemoteAuth.constantTimeEquals(pin, pin))
        #expect(!WebRemoteAuth.constantTimeEquals(pin, "0000000"))
        #expect(!WebRemoteAuth.constantTimeEquals("", ""))
    }

    @Test @MainActor func liveHTTPAndWebSocketServerServesViewerAuthenticatesAndShutsDownCleanly() async throws {
        let domain = "Wickwatch.webremote.tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: domain))
        defer { prefs.removePersistentDomain(forName: domain) }

        let controller = WebRemoteController(prefs: prefs, displayControl: nil, skipCaptureForTesting: true)
        defer { controller.stop() }
        // Bind ephemeral port (0 -> NWEndpoint.Port.any via fallback or random high port)
        controller.start(preferredPort: 0)
        for _ in 0..<40 where controller.boundPort == 0 {
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(controller.isRunning && controller.boundPort > 0)
        let port = controller.boundPort

        // 1. Verify GET / returns the embedded mobile/desktop HTML viewer
        let pageURL = try #require(URL(string: "http://127.0.0.1:\(port)/"))
        let (pageData, pageResp) = try await URLSession.shared.data(from: pageURL)
        let httpPage = try #require(pageResp as? HTTPURLResponse)
        #expect(httpPage.statusCode == 200)
        let html = try #require(String(data: pageData, encoding: .utf8))
        #expect(html.contains("Wickwatch") && html.contains("/ws"))
        #expect(html.contains(#"<html lang="zh-CN" data-theme="classic">"#))

        // 2. Verify GET /health returns JSON ok:true
        let healthURL = try #require(URL(string: "http://127.0.0.1:\(port)/health"))
        let (healthData, healthResp) = try await URLSession.shared.data(from: healthURL)
        #expect((healthResp as? HTTPURLResponse)?.statusCode == 200)
        #expect(String(data: healthData, encoding: .utf8)?.contains("\"ok\":true") == true)

        // 3. Verify live RFC 6455 WebSocket upgrade + wrong PIN rejection + valid PIN auth_ok
        let wsURL = try #require(URL(string: "ws://127.0.0.1:\(port)/ws"))
        let badWS = URLSession.shared.webSocketTask(with: wsURL)
        badWS.resume()
        try await badWS.send(.string("{\"type\":\"auth\",\"pin\":\"wrong!\"}"))
        if case let .string(reply) = try await badWS.receive() {
            #expect(reply.contains("\"auth_err\""))
        } else {
            Issue.record("Expected auth_err text frame")
        }
        badWS.cancel(with: .goingAway, reason: nil)

        // A page already open at the PIN screen catches up when it authenticates.
        controller.setTheme(.onePiece)
        let goodWS = URLSession.shared.webSocketTask(with: wsURL)
        goodWS.resume()
        try await goodWS.send(.string("{\"type\":\"auth\",\"pin\":\"\(controller.pin)\"}"))
        if case let .string(reply) = try await goodWS.receive() {
            #expect(reply.contains("\"auth_ok\""))
            #expect(reply.contains(#""theme":"onePiece""#))
        } else {
            Issue.record("Expected auth_ok text frame")
        }
        for _ in 0..<20 where controller.connectedCount == 0 {
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(controller.connectedCount == 1)

        controller.setTheme(.naruto)
        // A state request supplies a second reply so a missing theme broadcast fails the assertion.
        try await goodWS.send(.string(#"{"type":"selectDisplay","id":1}"#))
        if case let .string(reply) = try await goodWS.receive() {
            #expect(reply.contains(#""type":"theme""#) && reply.contains(#""theme":"naruto""#))
        } else {
            Issue.record("Expected live theme update on the authenticated socket")
        }
        #expect(controller.connectedCount == 1)
        let (newPage, _) = try await URLSession.shared.data(from: pageURL)
        #expect(String(decoding: newPage, as: UTF8.self).contains(#"<html lang="zh-CN" data-theme="naruto">"#))

        goodWS.cancel(with: .normalClosure, reason: nil)
        controller.stop()
        #expect(!controller.isRunning && controller.connectedCount == 0)
    }
}
