import AppKit
import SwiftUI

enum CornerAction: String, CaseIterable {
    case none, toggleManual, toggleDisplayPrivacy, toggleAgents, showPanel

    var title: String {
        switch self {
        case .none: return tr("None", "无")
        case .toggleManual: return tr("Toggle manual session", "切换手动守候")
        case .toggleDisplayPrivacy: return tr("Toggle physical display disconnect", "切换断开物理屏")
        case .toggleAgents: return tr("Toggle Agent watch", "切换 Agent 守候")
        case .showPanel: return tr("Open controls", "打开控制面板")
        }
    }
}

enum ScreenCorner: String, CaseIterable {
    case topLeft = "tl", topRight = "tr", bottomLeft = "bl", bottomRight = "br"

    var title: String {
        switch self {
        case .topLeft: return tr("Top left", "左上角")
        case .topRight: return tr("Top right", "右上角")
        case .bottomLeft: return tr("Bottom left", "左下角")
        case .bottomRight: return tr("Bottom right", "右下角")
        }
    }

    var preferenceKey: String { "hotCorner." + rawValue }

    func action(in prefs: UserDefaults) -> CornerAction {
        CornerAction(rawValue: prefs.string(forKey: preferenceKey) ?? "") ?? .none
    }

    func isReserved(dockValue: Int?) -> Bool {
        // The Dock uses 0/1 for unused corners. Without an explicit preference,
        // macOS assigns Quick Note to the bottom-right corner.
        guard let dockValue else { return self == .bottomRight }
        return dockValue != 0 && dockValue != 1
    }

    static func systemReservations() -> Set<Self> {
        let domain = "com.apple.dock" as CFString
        CFPreferencesAppSynchronize(domain)
        return Set(allCases.filter { corner in
            let key = "wvous-" + corner.rawValue + "-corner"
            let value = CFPreferencesCopyAppValue(key as CFString, domain)
            return corner.isReserved(dockValue: (value as? NSNumber)?.intValue)
        })
    }
}

struct CornerHit: Equatable {
    let frame: CGRect
    let corner: ScreenCorner

    static func at(_ point: CGPoint, on screens: [CGRect]) -> Self? {
        // AppKit mouse coordinates include the left/top pixel of each display.
        // Resolve shared boundaries before measuring distance to a corner.
        let frame = screens.first {
            point.x >= $0.minX && point.x < $0.maxX && point.y > $0.minY && point.y <= $0.maxY
        } ?? screens.first {
            point.x >= $0.minX && point.x <= $0.maxX && point.y >= $0.minY && point.y <= $0.maxY
        }
        guard let frame else { return nil }
        let left = point.x - frame.minX < 4
        let right = frame.maxX - point.x <= 4
        let top = frame.maxY - point.y < 4
        let bottom = point.y - frame.minY <= 4
        if top && left { return Self(frame: frame, corner: .topLeft) }
        if top && right { return Self(frame: frame, corner: .topRight) }
        if bottom && left { return Self(frame: frame, corner: .bottomLeft) }
        if bottom && right { return Self(frame: frame, corner: .bottomRight) }
        return nil
    }
}

struct CornerDwell {
    private var location: CornerHit?
    private var latestEvent: TimeInterval = -.infinity
    private(set) var deadline: TimeInterval?

    mutating func record(_ hit: CornerHit?, buttonEvent: Bool, timestamp: TimeInterval) {
        guard timestamp >= latestEvent else { return }
        latestEvent = timestamp
        if hit != location {
            location = hit
            deadline = hit == nil ? nil : timestamp + 0.5
        }
        if buttonEvent { deadline = nil }
    }

    mutating func confirm(_ liveHit: CornerHit?, buttonDown: Bool, uptime: TimeInterval,
                          lastPointerEvent: TimeInterval) -> ScreenCorner? {
        if liveHit != location || buttonDown {
            record(liveHit, buttonEvent: buttonDown, timestamp: uptime)
            return nil
        }
        guard let deadline, uptime >= deadline else { return nil }
        // Mouse monitors are asynchronous. A leave and re-entry can already
        // have reached WindowServer while both callbacks are still queued.
        if lastPointerEvent > latestEvent && uptime < lastPointerEvent + 0.5 {
            self.deadline = lastPointerEvent + 0.5
            return nil
        }
        self.deadline = nil
        latestEvent = uptime
        return location?.corner
    }
}

@MainActor
final class HotCornerMonitor: NSObject {
    private let prefs: UserDefaults
    private let perform: (CornerAction) -> Void
    private var actions = [ScreenCorner: CornerAction]()
    private var screens = [CGRect]()
    private var monitors = [Any]()
    private var dwell = CornerDwell()
    private var timer: Timer?

    init(prefs: UserDefaults, perform: @escaping (CornerAction) -> Void) {
        self.prefs = prefs
        self.perform = perform
    }

    func start() {
        stop()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(reloadActions),
                           name: UserDefaults.didChangeNotification, object: prefs)
        center.addObserver(self, selector: #selector(reloadScreens),
                           name: NSApplication.didChangeScreenParametersNotification, object: nil)
        reloadScreens()
        reloadActions()
    }

    func stop() {
        NotificationCenter.default.removeObserver(self)
        removeMonitors()
        actions.removeAll()
    }

    private func removeMonitors() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        timer?.invalidate()
        timer = nil
        dwell = CornerDwell()
    }

    @objc private func reloadScreens() {
        screens = NSScreen.screens.map(\.frame)
        timer?.invalidate()
        timer = nil
        dwell = CornerDwell()
    }

    @objc private func reloadActions() {
        var next = [ScreenCorner: CornerAction]()
        for corner in ScreenCorner.allCases {
            let action = corner.action(in: prefs)
            if action != .none { next[corner] = action }
        }
        guard next != actions else { return }
        removeMonitors()
        actions = next
        guard !actions.isEmpty else { return }

        // Mouse events only. Leave normal event delivery and keyboard input alone.
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
                                          .leftMouseDown, .rightMouseDown, .otherMouseDown,
                                          .leftMouseUp, .rightMouseUp, .otherMouseUp]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.observe(event)
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.observe(event)
            return event
        }) { monitors.append(local) }
    }

    // Both local and global monitors can supply a Quartz event. Its unflipped
    // location is relative to the bottom left of the primary screen, just like NSScreen.
    static func screenPoint(for event: NSEvent) -> CGPoint {
        if let event = event.cgEvent { return event.unflippedLocation }
        return event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
    }

    private func configuredHit(at point: CGPoint) -> CornerHit? {
        guard let hit = CornerHit.at(point, on: screens), actions[hit.corner] != nil else { return nil }
        return hit
    }

    private func observe(_ event: NSEvent) {
        let previous = dwell.deadline
        dwell.record(configuredHit(at: Self.screenPoint(for: event)), buttonEvent: event.type != .mouseMoved,
                     timestamp: event.timestamp)
        if previous != dwell.deadline { scheduleTimer() }
    }

    private func scheduleTimer() {
        timer?.invalidate()
        timer = nil
        guard let deadline = dwell.deadline else { return }
        let delay = max(0, deadline - ProcessInfo.processInfo.systemUptime)
        let next = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkPointer() }
        }
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    private func checkPointer() {
        // Query only at a scheduled deadline. Keyboard input does not affect dwell.
        let pointerTypes: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
                                           .leftMouseDown, .rightMouseDown, .otherMouseDown,
                                           .leftMouseUp, .rightMouseUp, .otherMouseUp]
        let now = ProcessInfo.processInfo.systemUptime
        let latest = pointerTypes.reduce(-TimeInterval.infinity) { latest, type in
            let age = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type)
            return max(latest, now - age)
        }
        let hit = configuredHit(at: NSEvent.mouseLocation)
        let corner = dwell.confirm(hit, buttonDown: NSEvent.pressedMouseButtons != 0, uptime: now,
                                   lastPointerEvent: latest)
        scheduleTimer()
        if let corner, let action = actions[corner], !ScreenCorner.systemReservations().contains(corner) {
            perform(action)
        }
    }
}

private final class SystemCorners: ObservableObject {
    @Published var reserved = Set<ScreenCorner>()

    func refresh() {
        reserved = ScreenCorner.systemReservations()
    }
}

struct HotCornerSettings: View {
    let prefs: UserDefaults
    @StateObject private var system = SystemCorners()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("Hot corners", "触发角")).font(.headline)
            Text(tr("Rest the pointer in a corner for half a second on any display.",
                    "在任意显示器的角落停留半秒即可触发。")).font(.caption).foregroundStyle(.secondary)
            ForEach(ScreenCorner.allCases, id: \.self) { corner in
                if system.reserved.contains(corner) {
                    HStack {
                        Text(corner.title)
                        Spacer()
                        Text(tr("Used by macOS", "macOS 已占用")).foregroundStyle(.secondary)
                    }
                } else {
                    CornerPicker(corner: corner, prefs: prefs)
                }
            }
        }
        .onAppear(perform: system.refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in system.refresh() }
    }
}

private struct CornerPicker: View {
    let corner: ScreenCorner
    @AppStorage private var action: CornerAction

    init(corner: ScreenCorner, prefs: UserDefaults) {
        self.corner = corner
        _action = AppStorage(wrappedValue: .none, corner.preferenceKey, store: prefs)
    }

    var body: some View {
        Picker(corner.title, selection: $action) {
            ForEach(CornerAction.allCases, id: \.self) { Text($0.title).tag($0) }
        }.pickerStyle(.menu)
    }
}
