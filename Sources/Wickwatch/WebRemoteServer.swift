import AppKit
import CoreGraphics
import CryptoKit
import Foundation
import Network

enum WebRemoteAuth {
    static func randomPIN() -> String {
        var rng = SystemRandomNumberGenerator()
        let number = UInt32.random(in: 0..<1_000_000, using: &rng)
        return String(format: "%06u", number)
    }

    static func randomToken() -> String {
        var rng = SystemRandomNumberGenerator()
        var bytes = [UInt8](repeating: 0, count: 16)
        for i in bytes.indices { bytes[i] = UInt8.random(in: 0...255, using: &rng) }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func constantTimeEquals(_ a: String, _ b: String) -> Bool {
        let ab = Array(a.utf8)
        let bb = Array(b.utf8)
        guard ab.count == bb.count, !ab.isEmpty else { return false }
        var diff: UInt8 = 0
        for (x, y) in zip(ab, bb) { diff |= x ^ y }
        return diff == 0
    }

    static func webSocketAccept(for key: String) -> String {
        let magic = key.trimmingCharacters(in: .whitespacesAndNewlines) + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
        let digest = Insecure.SHA1.hash(data: Data(magic.utf8))
        return Data(digest).base64EncodedString()
    }
}

enum WebSocketCodec {
    struct Frame {
        let opcode: UInt8
        let payload: Data
    }

    static func encode(opcode: UInt8, payload: Data) -> Data {
        var out = Data()
        out.append(0x80 | (opcode & 0x0F))
        let len = payload.count
        if len < 126 {
            out.append(UInt8(len))
        } else if len <= 0xFFFF {
            out.append(126)
            out.append(UInt8((len >> 8) & 0xFF))
            out.append(UInt8(len & 0xFF))
        } else {
            out.append(127)
            for shift in stride(from: 56, through: 0, by: -8) {
                out.append(UInt8((UInt64(len) >> UInt64(shift)) & 0xFF))
            }
        }
        out.append(payload)
        return out
    }

    static func decode(from buffer: inout Data, maxPayload: Int = 65_536) -> (frame: Frame?, invalid: Bool) {
        guard buffer.count >= 2 else { return (nil, false) }
        let b0 = buffer[buffer.startIndex]
        let b1 = buffer[buffer.startIndex + 1]
        let opcode = b0 & 0x0F
        let masked = (b1 & 0x80) != 0
        var length = Int(b1 & 0x7F)
        var offset = 2
        if length == 126 {
            guard buffer.count >= 4 else { return (nil, false) }
            length = (Int(buffer[buffer.startIndex + 2]) << 8) | Int(buffer[buffer.startIndex + 3])
            offset = 4
        } else if length == 127 {
            guard buffer.count >= 10 else { return (nil, false) }
            var big: UInt64 = 0
            for i in 0..<8 {
                big = (big << 8) | UInt64(buffer[buffer.startIndex + 2 + i])
            }
            guard big <= UInt64(maxPayload) else { return (nil, true) }
            length = Int(big)
            offset = 10
        }
        guard length <= maxPayload else { return (nil, true) }
        let maskLength = masked ? 4 : 0
        let total = offset + maskLength + length
        guard buffer.count >= total else { return (nil, false) }

        var payload = Data(buffer[(buffer.startIndex + offset + maskLength)..<(buffer.startIndex + total)])
        if masked {
            let maskStart = buffer.startIndex + offset
            let mask = [buffer[maskStart], buffer[maskStart + 1], buffer[maskStart + 2], buffer[maskStart + 3]]
            for i in 0..<payload.count {
                payload[i] ^= mask[i & 3]
            }
        }
        buffer.removeFirst(total)
        return (Frame(opcode: opcode, payload: payload), false)
    }
}

private final class WebRemoteClient: @unchecked Sendable {
    let id = UUID()
    let connection: NWConnection
    let remoteHost: String
    var upgraded = false
    var authenticated = false
    var buffer = Data()
    private let sendLock = NSLock()
    private var frameSendInFlight = false

    init(connection: NWConnection, remoteHost: String) {
        self.connection = connection
        self.remoteHost = remoteHost
    }

    func sendRaw(_ data: Data, closeAfter: Bool = false) {
        connection.send(content: data, completion: .contentProcessed { [weak self] _ in
            if closeAfter { self?.connection.cancel() }
        })
    }

    func sendTextJSON(_ dict: [String: Any]) {
        guard let json = try? JSONSerialization.data(withJSONObject: dict) else { return }
        sendRaw(WebSocketCodec.encode(opcode: 0x1, payload: json))
    }

    func sendBinaryFrameIfIdle(_ packet: Data) {
        sendLock.lock()
        guard !frameSendInFlight else {
            sendLock.unlock()
            return
        }
        frameSendInFlight = true
        sendLock.unlock()
        let frame = WebSocketCodec.encode(opcode: 0x2, payload: packet)
        connection.send(content: frame, completion: .contentProcessed { [weak self] _ in
            guard let self else { return }
            self.sendLock.lock()
            self.frameSendInFlight = false
            self.sendLock.unlock()
        })
    }
}

@MainActor
final class WebRemoteController: ObservableObject {
    nonisolated static let defaultPort: UInt16 = 8765

    let prefs: UserDefaults
    private weak var displayControl: DisplayController?
    // Lazily allocated only while an authenticated browser is streaming so idle memory stays minimal.
    private var capture: ScreenCaptureEngine?
    private let skipCaptureForTesting: Bool
    private let serverQueue = DispatchQueue(label: "io.github.spongege.wickwatch.webserver", qos: .userInitiated)
    private var listener: NWListener?
    private var clients = [UUID: WebRemoteClient]()
    private var failedAuthByHost = [String: (count: Int, lockedUntil: Date)]()
    private var selectedDisplayID: CGDirectDisplayID?
    private var quality: WebRemoteQuality = .balanced
    private var theme: WickwatchTheme
    private var topologyUpdate: Task<Void, Never>?
    private var captureRequest: UInt64 = 0
    private var captureTask: Task<Void, Never>?
    private var captureRunning = false

    @Published private(set) var isRunning = false
    @Published private(set) var boundPort: UInt16 = defaultPort
    @Published private(set) var pin: String = WebRemoteAuth.randomPIN()
    @Published private(set) var sessionToken: String = WebRemoteAuth.randomToken()
    @Published private(set) var connectedCount = 0
    @Published private(set) var hasScreenPermission = false
    @Published private(set) var hasInputPermission = false
    @Published private(set) var errorMessage = ""

    init(prefs: UserDefaults = .standard, displayControl: DisplayController? = nil, skipCaptureForTesting: Bool = false) {
        self.prefs = prefs
        self.theme = WickwatchTheme.load(from: prefs)
        self.displayControl = displayControl
        self.skipCaptureForTesting = skipCaptureForTesting
        displayControl?.onCountdownChanged = { [weak self] seconds in
            guard let self else { return }
            for client in self.clients.values where client.authenticated {
                client.sendTextJSON(["type": "disconnectCountdown", "seconds": seconds ?? 0])
            }
        }
        refreshPermissions()
    }

    func setTheme(_ theme: WickwatchTheme) {
        guard self.theme != theme else { return }
        self.theme = theme
        for client in clients.values where client.authenticated {
            client.sendTextJSON(["type": "theme", "theme": theme.rawValue])
        }
    }

    func refreshPermissions() {
        hasScreenPermission = CGPreflightScreenCaptureAccess()
        hasInputPermission = AXIsProcessTrusted() || CGPreflightPostEventAccess()
    }

    func requestScreenPermission() {
        _ = CGRequestScreenCaptureAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        refreshPermissions()
    }

    func requestInputPermission() {
        _ = CGRequestPostEventAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        refreshPermissions()
    }

    func regenerateCredentials() {
        pin = WebRemoteAuth.randomPIN()
        sessionToken = WebRemoteAuth.randomToken()
        failedAuthByHost.removeAll()
    }

    func url(for host: String, includeToken: Bool) -> URL? {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, RemoteAddress.url(host: trimmed) != nil else { return nil }
        let formattedHost = trimmed.contains(":") && !trimmed.hasPrefix("[") ? "[\(trimmed)]" : trimmed
        let base = "http://\(formattedHost):\(boundPort)"
        if includeToken {
            return URL(string: "\(base)/?token=\(sessionToken)")
        }
        return URL(string: base)
    }

    func setEnabled(_ enabled: Bool, preferredPort: UInt16 = defaultPort) {
        if enabled { start(preferredPort: preferredPort) }
        else { stop() }
    }

    func start(preferredPort: UInt16 = defaultPort) {
        guard !isRunning else { return }
        errorMessage = ""
        refreshPermissions()
        regenerateCredentials()

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        let targetPort = NWEndpoint.Port(rawValue: preferredPort)
        let created: NWListener
        do {
            created = try NWListener(using: params, on: targetPort ?? .any)
        } catch {
            do {
                created = try NWListener(using: params)
            } catch {
                errorMessage = tr("Could not start browser remote server.", "无法启动浏览器直连服务。")
                return
            }
        }

        created.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self, self.listener === created else { return }
                switch state {
                case .ready:
                    if let port = created.port?.rawValue {
                        self.boundPort = port
                    }
                    self.isRunning = true
                    self.errorMessage = ""
                case .failed(let err):
                    self.errorMessage = tr("Browser remote stopped: ", "浏览器直连已停止：") + err.localizedDescription
                    self.stop()
                default:
                    break
                }
            }
        }

        created.newConnectionHandler = { [weak self] conn in
            Task { @MainActor [weak self] in
                self?.accept(conn)
            }
        }

        boundPort = preferredPort
        listener = created
        created.start(queue: serverQueue)
        if let port = created.port?.rawValue, port != 0 {
            boundPort = port
        }
        isRunning = true
    }

    func stop() {
        topologyUpdate?.cancel()
        topologyUpdate = nil
        listener?.cancel()
        listener = nil
        let activeClients = Array(clients.values)
        clients.removeAll()
        for client in activeClients {
            client.connection.cancel()
        }
        connectedCount = 0
        isRunning = false
        stopCapture()
    }

    private func accept(_ connection: NWConnection) {
        let remoteHost: String
        if case let .hostPort(host, _) = connection.endpoint {
            remoteHost = "\(host)"
        } else {
            remoteHost = "unknown"
        }
        let client = WebRemoteClient(connection: connection, remoteHost: remoteHost)
        clients[client.id] = client

        connection.stateUpdateHandler = { [weak self, id = client.id] state in
            if case .failed = state {
                Task { @MainActor [weak self] in self?.removeClient(id) }
            } else if case .cancelled = state {
                Task { @MainActor [weak self] in self?.removeClient(id) }
            }
        }
        connection.start(queue: serverQueue)
        receiveNext(for: client)
    }

    private func removeClient(_ id: UUID) {
        guard let removed = clients.removeValue(forKey: id) else { return }
        removed.connection.cancel()
        updateConnectedCount()
    }

    private func updateConnectedCount() {
        let count = clients.values.filter(\.authenticated).count
        if connectedCount != count { connectedCount = count }
        if count > 0 && !captureRunning && !skipCaptureForTesting {
            requestCapture()
        } else if count == 0 {
            topologyUpdate?.cancel()
            topologyUpdate = nil
            stopCapture()
        }
    }

    private func receiveNext(for client: WebRemoteClient) {
        client.connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self, weak client] data, _, isComplete, error in
            Task { @MainActor [weak self] in
                guard let self, let client, self.clients[client.id] != nil else { return }
                if let data, !data.isEmpty {
                    client.buffer.append(data)
                    self.processBuffer(for: client)
                }
                if isComplete || error != nil {
                    self.removeClient(client.id)
                } else if self.clients[client.id] != nil {
                    self.receiveNext(for: client)
                }
            }
        }
    }

    private func processBuffer(for client: WebRemoteClient) {
        if !client.upgraded {
            guard let headerEnd = client.buffer.range(of: Data("\r\n\r\n".utf8)) else {
                if client.buffer.count > 16_384 { removeClient(client.id) }
                return
            }
            let headerData = client.buffer.subdata(in: 0..<headerEnd.lowerBound)
            client.buffer.removeSubrange(0..<headerEnd.upperBound)
            handleHTTPRequest(headerData, for: client)
            if client.upgraded && !client.buffer.isEmpty {
                processWebSocketFrames(for: client)
            }
        } else {
            processWebSocketFrames(for: client)
        }
    }

    private func handleHTTPRequest(_ headerData: Data, for client: WebRemoteClient) {
        guard let text = String(data: headerData, encoding: .utf8) else {
            sendHTTP(client, status: "400 Bad Request", contentType: "text/plain", body: Data("Bad Request".utf8))
            return
        }
        let lines = text.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { removeClient(client.id); return }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2, parts[0] == "GET" else {
            sendHTTP(client, status: "405 Method Not Allowed", contentType: "text/plain", body: Data("Method Not Allowed".utf8))
            return
        }
        let rawPath = String(parts[1])
        let path = rawPath.split(separator: "?", maxSplits: 1).first.map(String.init) ?? "/"

        var headers = [String: String]()
        for line in lines.dropFirst() {
            if let colon = line.firstIndex(of: ":") {
                let k = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                let v = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                headers[k] = v
            }
        }

        if path == "/ws", headers["upgrade"]?.lowercased() == "websocket", let wsKey = headers["sec-websocket-key"] {
            let accept = WebRemoteAuth.webSocketAccept(for: wsKey)
            let response = """
            HTTP/1.1 101 Switching Protocols\r
            Upgrade: websocket\r
            Connection: Upgrade\r
            Sec-WebSocket-Accept: \(accept)\r
            \r\n
            """
            client.upgraded = true
            client.sendRaw(Data(response.utf8))
            return
        }

        if path == "/health" {
            sendHTTP(client, status: "200 OK", contentType: "application/json; charset=utf-8",
                     body: Data("{\"ok\":true}".utf8))
            return
        }

        if path == "/" || path == "/index.html" {
            sendHTTP(client, status: "200 OK", contentType: "text/html; charset=utf-8",
                     body: Data(WebRemoteViewer.html(theme: theme).utf8))
            return
        }

        sendHTTP(client, status: "404 Not Found", contentType: "text/plain", body: Data("Not Found".utf8))
    }

    private func sendHTTP(_ client: WebRemoteClient, status: String, contentType: String, body: Data) {
        let header = """
        HTTP/1.1 \(status)\r
        Content-Type: \(contentType)\r
        Content-Length: \(body.count)\r
        Cache-Control: no-store\r
        Connection: close\r
        \r\n
        """
        var packet = Data(header.utf8)
        packet.append(body)
        client.sendRaw(packet, closeAfter: true)
    }

    private func processWebSocketFrames(for client: WebRemoteClient) {
        while true {
            let decoded = WebSocketCodec.decode(from: &client.buffer)
            if decoded.invalid {
                removeClient(client.id)
                return
            }
            guard let frame = decoded.frame else { return }
            switch frame.opcode {
            case 0x1: // Text JSON message
                handleMessage(frame.payload, from: client)
            case 0x8: // Close
                client.sendRaw(WebSocketCodec.encode(opcode: 0x8, payload: Data()), closeAfter: true)
                removeClient(client.id)
                return
            case 0x9: // Ping -> Pong
                client.sendRaw(WebSocketCodec.encode(opcode: 0xA, payload: frame.payload))
            default:
                break
            }
        }
    }

    private func handleMessage(_ data: Data, from client: WebRemoteClient) {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = obj["type"] as? String else { return }

        if !client.authenticated {
            guard type == "auth" else {
                client.sendTextJSON(["type": "auth_err", "message": tr("Authentication required.", "请先输入访问码。")])
                return
            }
            let now = Date()
            if let record = failedAuthByHost[client.remoteHost], record.lockedUntil > now {
                let wait = max(1, Int(ceil(record.lockedUntil.timeIntervalSince(now))))
                client.sendTextJSON(["type": "auth_err",
                                     "message": tr("Too many attempts. Try again in \(wait)s.", "尝试次数过多，请 \(wait) 秒后重试。")])
                return
            }
            let suppliedPin = (obj["pin"] as? String) ?? ""
            let suppliedToken = (obj["token"] as? String) ?? ""
            let valid = WebRemoteAuth.constantTimeEquals(suppliedPin, pin) ||
                        WebRemoteAuth.constantTimeEquals(suppliedToken, sessionToken)
            guard valid else {
                let prior = failedAuthByHost[client.remoteHost]?.count ?? 0
                let next = prior + 1
                let lockUntil = next >= 5 ? now.addingTimeInterval(30) : .distantPast
                failedAuthByHost[client.remoteHost] = (count: next >= 5 ? 0 : next, lockedUntil: lockUntil)
                client.sendTextJSON(["type": "auth_err", "message": tr("Invalid access PIN.", "访问码不正确，请重试。")])
                return
            }

            failedAuthByHost.removeValue(forKey: client.remoteHost)
            client.authenticated = true
            refreshPermissions()
            var payload = currentStatePayload(type: "auth_ok")
            if !hasScreenPermission && !skipCaptureForTesting {
                payload["warning"] = tr("Grant Screen Recording to Wickwatch in macOS Settings to see the screen.",
                                        "请在 Mac「系统设置 → 屏幕录制」中允许 Wickwatch，然后重新连接。")
            } else if !hasInputPermission && !skipCaptureForTesting {
                payload["warning"] = tr("View only: grant Accessibility to Wickwatch in macOS Settings for touch/mouse control.",
                                        "仅可观看：在 Mac「辅助功能」允许 Wickwatch 后即可触控键鼠。")
            }
            client.sendTextJSON(payload)
            updateConnectedCount()
            return
        }

        // Authenticated control commands
        let displayID = selectedDisplayID ?? capture?.activeDisplayID ?? CGMainDisplayID()
        if displayControl?.disconnectSeconds != nil && (type == "key" || type == "text") {
            displayControl?.cancelPendingDisconnect()
            return
        }
        switch type {
        case "move":
            if let x = obj["x"] as? Double, let y = obj["y"] as? Double {
                RemoteInputInjector.move(x: x, y: y, on: displayID, dragging: false)
            }
        case "drag":
            if let x = obj["x"] as? Double, let y = obj["y"] as? Double {
                RemoteInputInjector.move(x: x, y: y, on: displayID, dragging: true)
            }
        case "click":
            if let x = obj["x"] as? Double, let y = obj["y"] as? Double {
                RemoteInputInjector.click(x: x, y: y, on: displayID, right: false, double: false)
            }
        case "dblclick":
            if let x = obj["x"] as? Double, let y = obj["y"] as? Double {
                RemoteInputInjector.click(x: x, y: y, on: displayID, right: false, double: true)
            }
        case "rightclick":
            if let x = obj["x"] as? Double, let y = obj["y"] as? Double {
                RemoteInputInjector.click(x: x, y: y, on: displayID, right: true, double: false)
            }
        case "mousedown":
            if let x = obj["x"] as? Double, let y = obj["y"] as? Double {
                let button = (obj["button"] as? Int) ?? 0
                RemoteInputInjector.mouseButton(down: true, button: button, x: x, y: y, on: displayID)
            }
        case "mouseup":
            if let x = obj["x"] as? Double, let y = obj["y"] as? Double {
                let button = (obj["button"] as? Int) ?? 0
                RemoteInputInjector.mouseButton(down: false, button: button, x: x, y: y, on: displayID)
            }
        case "scroll":
            if let x = obj["x"] as? Double, let y = obj["y"] as? Double {
                let dx = Int32((obj["dx"] as? Int) ?? 0)
                let dy = Int32((obj["dy"] as? Int) ?? 0)
                RemoteInputInjector.scroll(x: x, y: y, dx: dx, dy: dy, on: displayID)
            }
        case "text":
            if let text = obj["text"] as? String {
                RemoteInputInjector.typeText(text)
            }
        case "key":
            if let key = obj["key"] as? String {
                let mods = (obj["modifiers"] as? [String]) ?? []
                RemoteInputInjector.pressKey(key, modifiers: mods)
            }
        case "selectDisplay":
            if let id = obj["id"] as? Int, id > 0 {
                selectedDisplayID = CGDirectDisplayID(id)
                requestCapture()
                broadcastState()
            }
        case "quality":
            if let raw = obj["value"] as? String, let next = WebRemoteQuality(rawValue: raw) {
                quality = next
                requestCapture()
            }
        case "togglePrivacy":
            displayControl?.togglePrivacyBlackout()
        case "cancelDisconnect":
            displayControl?.cancelPendingDisconnect()
        default:
            break
        }
    }

    private func currentStatePayload(type: String, message: String? = nil) -> [String: Any] {
        displayControl?.refreshDisplays()
        let activeDisplays = (displayControl?.displays.filter(\.isActive) ?? []).map { info -> [String: Any] in
            ["id": Int(info.id), "name": info.name, "virtual": info.isVirtual]
        }
        let chosen = selectedDisplayID ?? displayControl?.displays.first(where: \.isActive)?.id ?? CGMainDisplayID()
        var dict: [String: Any] = [
            "type": type,
            "theme": theme.rawValue,
            "displays": activeDisplays,
            "selectedDisplay": Int(chosen),
            "privacyActive": displayControl?.hasDisconnectedDisplays ?? false,
            "disconnectSeconds": displayControl?.disconnectSeconds ?? 0,
        ]
        if let message { dict["message"] = message }
        return dict
    }

    private func broadcastState(message: String? = nil) {
        let payload = currentStatePayload(type: "state", message: message)
        for client in clients.values where client.authenticated {
            client.sendTextJSON(payload)
        }
    }

    func displayTopologyChanged() {
        guard connectedCount > 0, let displayControl else { return }
        topologyUpdate?.cancel()
        // Immediately reject frames from the old display while WindowServer settles.
        stopCapture()
        topologyUpdate = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            guard let self, self.connectedCount > 0 else { return }
            displayControl.refreshDisplays()
            let active = displayControl.displays.filter(\.isActive)
            if !active.contains(where: { $0.id == self.selectedDisplayID }) {
                self.selectedDisplayID = active.first?.id
            }
            self.requestCapture()
            self.broadcastState()
        }
    }

    private func stopCapture() {
        captureRequest &+= 1
        captureTask?.cancel()
        captureTask = nil
        captureRunning = false
        capture?.stop()
        capture = nil
    }

    private func requestCapture() {
        guard isRunning, connectedCount > 0, !skipCaptureForTesting else { return }
        refreshPermissions()
        guard hasScreenPermission else { stopCapture(); return }
        captureRequest &+= 1
        let request = captureRequest
        captureTask?.cancel()
        captureRunning = true
        captureTask = Task { @MainActor [weak self] in
            guard let self, self.captureRequest == request else { return }
            await self.startCapture(request: request)
            if self.captureRequest == request { self.captureTask = nil }
        }
    }

    private func startCapture(request: UInt64) async {
        let engine = capture ?? ScreenCaptureEngine()
        capture = engine
        let desiredDisplay = selectedDisplayID ?? displayControl?.displays.first(where: \.isActive)?.id
        do {
            try await engine.start(displayID: desiredDisplay, quality: quality) { [weak self] jpeg, width, height in
                var packet = Data(capacity: jpeg.count + 5)
                packet.append(0x01)
                packet.append(UInt8((width >> 8) & 0xFF))
                packet.append(UInt8(width & 0xFF))
                packet.append(UInt8((height >> 8) & 0xFF))
                packet.append(UInt8(height & 0xFF))
                packet.append(jpeg)
                Task { @MainActor [weak self] in
                    guard let self, self.captureRequest == request else { return }
                    for client in self.clients.values where client.authenticated {
                        client.sendBinaryFrameIfIdle(packet)
                    }
                }
            }
            guard captureRequest == request else { return }
            selectedDisplayID = engine.activeDisplayID
        } catch {
            guard captureRequest == request else { return }
            stopCapture()
            for client in clients.values where client.authenticated {
                client.sendTextJSON(["type": "error",
                                     "message": tr("Screen capture unavailable. Check Screen Recording permission.",
                                                   "无法采集屏幕，请检查 Mac「屏幕录制」权限。")])
            }
        }
    }
}
