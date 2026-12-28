import AppKit
import Carbon.HIToolbox
import CoreGraphics
import CoreImage
import CoreMedia
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

enum WebRemoteQuality: String, CaseIterable, Identifiable {
    case fast, balanced, sharp

    var id: String { rawValue }

    var maxWidth: Int {
        switch self {
        case .fast: return 1120
        case .balanced: return 1440
        case .sharp: return 1920
        }
    }

    var fps: Int32 {
        switch self {
        case .fast: return 15
        case .balanced: return 22
        case .sharp: return 28
        }
    }

    var jpegQuality: CGFloat {
        switch self {
        case .fast: return 0.52
        case .balanced: return 0.68
        case .sharp: return 0.80
        }
    }
}

@MainActor
protocol SwitchableCaptureStream: AnyObject {
    func startCapture() async throws
    func stopCapture() async throws
}

extension SCStream: SwitchableCaptureStream {}

/// A display may disappear, or the final viewer may leave, at either ScreenCaptureKit await.
@MainActor
final class CaptureStreamLifecycle<Stream: SwitchableCaptureStream> {
    private var generation: UInt64 = 0
    private(set) var current: Stream?

    func invalidate() -> Stream? {
        generation &+= 1
        defer { current = nil }
        return current
    }

    func start(prepare: () async throws -> (Stream, CGDirectDisplayID),
               setOutput: (Stream?, CGDirectDisplayID?) -> Void) async throws {
        let previous = invalidate()
        let request = generation
        setOutput(nil, nil)
        if let previous { try? await previous.stopCapture() }
        try check(request)
        let (next, displayID) = try await prepare()
        try check(request)
        current = next
        setOutput(next, displayID)
        do {
            try await next.startCapture()
            try check(request)
        } catch {
            if generation == request {
                _ = invalidate()
                setOutput(nil, nil)
            }
            // A stop issued before startCapture returned may not have stopped the new stream.
            try? await next.stopCapture()
            throw error
        }
    }

    private func check(_ request: UInt64) throws {
        if request != generation || Task.isCancelled { throw CancellationError() }
    }
}

/// Hardware-accelerated ScreenCaptureKit stream that encodes dirty frames to JPEG
/// with strict backpressure and zero intermediate GPU cache growth.
final class ScreenCaptureEngine: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let captureQueue = DispatchQueue(label: "io.github.spongege.wickwatch.webcapture", qos: .userInitiated)
    private let ciContext = CIContext(options: [.cacheIntermediates: false, .useSoftwareRenderer: false])
    @MainActor private lazy var lifecycle = CaptureStreamLifecycle<SCStream>()
    private var stream: SCStream?
    private var encoding = false
    private var currentQuality: WebRemoteQuality = .balanced
    private var targetDisplayID: CGDirectDisplayID = CGMainDisplayID()
    private var onFrame: ((Data, Int, Int) -> Void)?

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    @MainActor
    func start(displayID: CGDirectDisplayID?, quality: WebRemoteQuality,
               onFrame: @escaping (Data, Int, Int) -> Void) async throws {
        try await lifecycle.start {
            try await prepareStream(displayID: displayID, quality: quality)
        } setOutput: { stream, chosen in
            withLock {
                self.stream = stream
                self.onFrame = stream == nil ? nil : onFrame
                if let chosen { self.targetDisplayID = chosen }
                self.currentQuality = quality
                self.encoding = false
            }
        }
    }

    private func prepareStream(displayID: CGDirectDisplayID?, quality: WebRemoteQuality) async throws -> (SCStream, CGDirectDisplayID) {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        let chosen: SCDisplay
        if let displayID, let exact = content.displays.first(where: { $0.displayID == displayID }) {
            chosen = exact
        } else if let first = content.displays.first {
            chosen = first
        } else {
            throw CocoaError(.fileNoSuchFile)
        }

        let scale = min(1.0, Double(quality.maxWidth) / Double(max(1, chosen.width)))
        let width = max(320, (Int(Double(chosen.width) * scale) / 2) * 2)
        let height = max(240, (Int(Double(chosen.height) * scale) / 2) * 2)

        let config = SCStreamConfiguration()
        config.width = width
        config.height = height
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = true
        config.queueDepth = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: quality.fps)

        let filter = SCContentFilter(display: chosen, excludingWindows: [])
        let newStream = SCStream(filter: filter, configuration: config, delegate: self)
        try newStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: captureQueue)

        return (newStream, chosen.displayID)
    }

    @MainActor
    func stop() {
        let previous = lifecycle.invalidate()
        withLock {
            stream = nil
            onFrame = nil
            encoding = false
        }
        if let previous { Task { try? await previous.stopCapture() } }
    }

    var activeDisplayID: CGDirectDisplayID {
        lock.lock()
        defer { lock.unlock() }
        return targetDisplayID
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        lock.lock()
        guard self.stream === stream, !encoding, let callback = onFrame else {
            lock.unlock()
            return
        }
        encoding = true
        let quality = currentQuality
        lock.unlock()

        defer {
            lock.lock()
            if self.stream === stream { encoding = false }
            lock.unlock()
        }

        autoreleasepool {
            let width = CVPixelBufferGetWidth(pixelBuffer)
            let height = CVPixelBufferGetHeight(pixelBuffer)
            let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
            guard let cgImage = ciContext.createCGImage(ciImage, from: CGRect(x: 0, y: 0, width: width, height: height)) else {
                return
            }
            let data = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
                return
            }
            let props = [kCGImageDestinationLossyCompressionQuality: quality.jpegQuality] as CFDictionary
            CGImageDestinationAddImage(dest, cgImage, props)
            guard CGImageDestinationFinalize(dest) else { return }
            callback(data as Data, width, height)
        }
    }
}

/// Injects normalized browser pointer, scroll, and Unicode/shortcut keyboard events into macOS.
enum RemoteInputInjector {
    private static let specialKeyCodes: [String: CGKeyCode] = [
        "Return": CGKeyCode(kVK_Return),
        "Enter": CGKeyCode(kVK_Return),
        "Tab": CGKeyCode(kVK_Tab),
        "Space": CGKeyCode(kVK_Space),
        " ": CGKeyCode(kVK_Space),
        "Delete": CGKeyCode(kVK_Delete),
        "Backspace": CGKeyCode(kVK_Delete),
        "ForwardDelete": CGKeyCode(kVK_ForwardDelete),
        "Escape": CGKeyCode(kVK_Escape),
        "ArrowLeft": CGKeyCode(kVK_LeftArrow),
        "ArrowRight": CGKeyCode(kVK_RightArrow),
        "ArrowUp": CGKeyCode(kVK_UpArrow),
        "ArrowDown": CGKeyCode(kVK_DownArrow),
        "Home": CGKeyCode(kVK_Home),
        "End": CGKeyCode(kVK_End),
        "PageUp": CGKeyCode(kVK_PageUp),
        "PageDown": CGKeyCode(kVK_PageDown),
    ]

    private static let letterKeyCodes: [String: CGKeyCode] = [
        "a": CGKeyCode(kVK_ANSI_A), "b": CGKeyCode(kVK_ANSI_B), "c": CGKeyCode(kVK_ANSI_C),
        "d": CGKeyCode(kVK_ANSI_D), "e": CGKeyCode(kVK_ANSI_E), "f": CGKeyCode(kVK_ANSI_F),
        "g": CGKeyCode(kVK_ANSI_G), "h": CGKeyCode(kVK_ANSI_H), "i": CGKeyCode(kVK_ANSI_I),
        "j": CGKeyCode(kVK_ANSI_J), "k": CGKeyCode(kVK_ANSI_K), "l": CGKeyCode(kVK_ANSI_L),
        "m": CGKeyCode(kVK_ANSI_M), "n": CGKeyCode(kVK_ANSI_N), "o": CGKeyCode(kVK_ANSI_O),
        "p": CGKeyCode(kVK_ANSI_P), "q": CGKeyCode(kVK_ANSI_Q), "r": CGKeyCode(kVK_ANSI_R),
        "s": CGKeyCode(kVK_ANSI_S), "t": CGKeyCode(kVK_ANSI_T), "u": CGKeyCode(kVK_ANSI_U),
        "v": CGKeyCode(kVK_ANSI_V), "w": CGKeyCode(kVK_ANSI_W), "x": CGKeyCode(kVK_ANSI_X),
        "y": CGKeyCode(kVK_ANSI_Y), "z": CGKeyCode(kVK_ANSI_Z),
        "0": CGKeyCode(kVK_ANSI_0), "1": CGKeyCode(kVK_ANSI_1), "2": CGKeyCode(kVK_ANSI_2),
        "3": CGKeyCode(kVK_ANSI_3), "4": CGKeyCode(kVK_ANSI_4), "5": CGKeyCode(kVK_ANSI_5),
        "6": CGKeyCode(kVK_ANSI_6), "7": CGKeyCode(kVK_ANSI_7), "8": CGKeyCode(kVK_ANSI_8),
        "9": CGKeyCode(kVK_ANSI_9),
    ]

    static func point(normalizedX: Double, normalizedY: Double, on displayID: CGDirectDisplayID) -> CGPoint {
        let bounds = CGDisplayBounds(displayID)
        let nx = max(0, min(1, normalizedX))
        let ny = max(0, min(1, normalizedY))
        return CGPoint(x: bounds.origin.x + nx * bounds.width,
                       y: bounds.origin.y + ny * bounds.height)
    }

    static func move(x: Double, y: Double, on displayID: CGDirectDisplayID, dragging: Bool = false) {
        let pt = point(normalizedX: x, normalizedY: y, on: displayID)
        let type: CGEventType = dragging ? .leftMouseDragged : .mouseMoved
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: pt, mouseButton: .left)?.post(tap: .cghidEventTap)
    }

    static func mouseButton(down: Bool, button: Int, x: Double, y: Double, on displayID: CGDirectDisplayID, clickCount: Int64 = 1) {
        let pt = point(normalizedX: x, normalizedY: y, on: displayID)
        let (type, cgButton): (CGEventType, CGMouseButton) = {
            if button == 2 {
                return (down ? .rightMouseDown : .rightMouseUp, .right)
            }
            if button == 1 {
                return (down ? .otherMouseDown : .otherMouseUp, .center)
            }
            return (down ? .leftMouseDown : .leftMouseUp, .left)
        }()
        guard let ev = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: pt, mouseButton: cgButton) else { return }
        ev.setIntegerValueField(.mouseEventClickState, value: clickCount)
        ev.post(tap: .cghidEventTap)
    }

    static func click(x: Double, y: Double, on displayID: CGDirectDisplayID, right: Bool = false, double: Bool = false) {
        let btn = right ? 2 : 0
        mouseButton(down: true, button: btn, x: x, y: y, on: displayID, clickCount: 1)
        mouseButton(down: false, button: btn, x: x, y: y, on: displayID, clickCount: 1)
        if double && !right {
            mouseButton(down: true, button: 0, x: x, y: y, on: displayID, clickCount: 2)
            mouseButton(down: false, button: 0, x: x, y: y, on: displayID, clickCount: 2)
        }
    }

    static func scroll(x: Double, y: Double, dx: Int32, dy: Int32, on displayID: CGDirectDisplayID) {
        move(x: x, y: y, on: displayID)
        guard let ev = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                               wheel1: dy, wheel2: dx, wheel3: 0) else { return }
        ev.post(tap: .cghidEventTap)
    }

    static func typeText(_ text: String) {
        guard !text.isEmpty else { return }
        let scalars = Array(text.utf16)
        // Chunk into <=20 UTF-16 code units per event so macOS reliably delivers long Chinese/English strings.
        var offset = 0
        while offset < scalars.count {
            let end = min(offset + 20, scalars.count)
            var slice = Array(scalars[offset..<end])
            if let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
               let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) {
                down.keyboardSetUnicodeString(stringLength: slice.count, unicodeString: &slice)
                up.keyboardSetUnicodeString(stringLength: slice.count, unicodeString: &slice)
                down.post(tap: .cghidEventTap)
                up.post(tap: .cghidEventTap)
            }
            offset = end
        }
    }

    static func pressKey(_ key: String, modifiers: [String]) {
        guard let code = specialKeyCodes[key] ?? letterKeyCodes[key.lowercased()] else {
            if key.count == 1 && modifiers.isEmpty { typeText(key) }
            return
        }
        var flags: CGEventFlags = []
        for mod in modifiers {
            switch mod.lowercased() {
            case "command", "meta": flags.insert(.maskCommand)
            case "option", "alt": flags.insert(.maskAlternate)
            case "control", "ctrl": flags.insert(.maskControl)
            case "shift": flags.insert(.maskShift)
            default: break
            }
        }
        if let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
           let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false) {
            down.flags = flags
            up.flags = flags
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }
}
