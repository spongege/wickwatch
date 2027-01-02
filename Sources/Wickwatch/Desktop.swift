import AppKit
import Darwin
import SwiftUI

@MainActor
final class LampPanel: NSPanel {
    let prefs: UserDefaults
    var onPress: ((NSEvent) -> Void)?
    var onTap: (() -> Void)?
    var openControls: (() -> Void)?
    var showContextMenu: ((NSEvent, NSView) -> Void)?
    private let model: LampState
    private let displayControl: DisplayController
    private var theme: WickwatchTheme
    private var toolbarPanel: NSPanel?
    private var overLamp = false
    private var overToolbar = false
    private var hideTask: Task<Void, Never>?
    private var downPoint = NSPoint.zero
    private var downOrigin = NSPoint.zero
    private var pressed = false
    private var dragged = false
    private var dockEdge: LanternDockEdge?
    private var dockedFrame: CGRect?
    private var tucked = false
    private var showingMenu = false
    private var showingControls = false

    init(model: LampState, displayControl: DisplayController, theme: WickwatchTheme = .classic) {
        self.model = model
        self.displayControl = displayControl
        self.theme = theme
        prefs = model.prefs
        let points = LanternSize.savedPoints(in: model.prefs)
        let dimensions = CGSize(width: points, height: points)
        super.init(contentRect: CGRect(origin: .zero, size: dimensions),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        alphaValue = CGFloat(LanternSize.savedOpacity(in: model.prefs))
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let lamp = HoverHostingView(rootView: lampContent)
        lamp.sizingOptions = []
        lamp.hoverChanged = { [weak self] inside in self?.setLampHover(inside) }
        contentView = lamp

        NotificationCenter.default.addObserver(self, selector: #selector(toolbarPlacementDidChange(_:)),
                                               name: .wickwatchToolbarMoved, object: prefs)
        NotificationCenter.default.addObserver(self, selector: #selector(lanternSizeDidChange),
                                               name: .wickwatchLanternResized, object: prefs)
        NotificationCenter.default.addObserver(self, selector: #selector(lanternOpacityDidChange),
                                               name: .wickwatchLanternOpacityChanged, object: prefs)
        NotificationCenter.default.addObserver(self, selector: #selector(dockingDidChange),
                                               name: .wickwatchDockingChanged, object: prefs)
        guard let main = NSScreen.main else { return }
        let mainBounds = main.visibleFrame
        var initial = CGRect(x: mainBounds.maxX - points - 27, y: mainBounds.minY + 26,
                             width: points, height: points)
        var target = main
        var migratedOrigin = false
        if let coord = prefs.string(forKey: "origin") {
            let saved = NSPointFromString(coord)
            if saved.x.isFinite && saved.y.isFinite {
                // Earlier versions saved the origin of an 83-point square without a size key.
                migratedOrigin = prefs.object(forKey: LanternSize.preference) == nil
                let previousSize = migratedOrigin ? LanternSize.original.dimensions : dimensions
                initial = CGRect(origin: saved, size: previousSize)
                let center = CGPoint(x: initial.midX, y: initial.midY)
                target = NSScreen.screens.first { $0.frame.contains(center) } ?? main
            }
        }
        setFrame(LanternSize.frame(points: points, resizing: initial, in: target.visibleFrame), display: false)
        if migratedOrigin {
            prefs.set(NSStringFromPoint(frame.origin), forKey: "origin")
            prefs.set(Int(points.rounded()), forKey: LanternSize.preference)
        }
        if prefs.bool(forKey: LanternDockEdge.enabledKey),
           let saved = prefs.string(forKey: LanternDockEdge.edgeKey).flatMap(LanternDockEdge.init(rawValue:)) {
            restoreDock(saved, on: target, tuck: true)
        }
    }

    private func availableDockEdge(on display: NSScreen) -> LanternDockEdge? {
        LanternDockEdge.snapped(frame: dockedFrame ?? frame, display: display.frame, visible: display.visibleFrame,
                                otherDisplays: NSScreen.screens.filter { $0 != display }.map(\.frame))
    }

    private func restoreDock(_ edge: LanternDockEdge, on display: NSScreen, tuck: Bool) {
        guard let expanded = edge.restoredFrame(for: frame, display: display.frame, visible: display.visibleFrame,
                                                otherDisplays: NSScreen.screens.filter { $0 != display }.map(\.frame))
        else { undock(); return }
        setFrameOrigin(expanded.origin)
        dockEdge = edge
        dockedFrame = expanded
        let origin = NSStringFromPoint(expanded.origin)
        if prefs.string(forKey: "origin") != origin { prefs.set(origin, forKey: "origin") }
        setTucked(tuck)
    }

    private func setTucked(_ value: Bool) {
        guard tucked != value, let dockEdge, let expanded = dockedFrame,
              let host = contentView as? HoverHostingView<DeskLamp> else { return }
        tucked = value
        var next = expanded
        if value {
            next.size.width = LanternDockEdge.tabWidth
            if dockEdge == .right { next.origin.x = expanded.maxX - next.width }
        }
        // The tab is a smaller in-bounds window; hidden lamp pixels cannot intercept clicks
        // on an adjacent display. Reveal restores the exact square and the normal hit targets.
        setFrame(next, display: true)
        host.rootView = lampContent
    }

    private var lampContent: DeskLamp {
        DeskLamp(model: model, displayControl: displayControl, theme: theme, edge: tucked ? dockEdge : nil) { [weak self] in
            self?.openControls?()
        }
    }

    private var toolbarContent: LanternToolbar {
        LanternToolbar(model: model, displayControl: displayControl, theme: theme) { [weak self] in
            self?.openControls?()
        }
    }

    func setTheme(_ selected: WickwatchTheme) {
        guard theme != selected else { return }
        theme = selected
        (contentView as? HoverHostingView<DeskLamp>)?.rootView = lampContent
        (toolbarPanel?.contentView as? HoverHostingView<LanternToolbar>)?.rootView = toolbarContent
    }

    func holdOpenForMenu(_ open: Bool) {
        showingMenu = open
        if open {
            setTucked(false)
            dismissToolbar()
        }
        else { refreshPointer() }
    }

    func holdOpenForControls(_ open: Bool) {
        showingControls = open
        if !open { refreshPointer() }
    }

    private func refreshPointer() {
        overLamp = isVisible && frame.contains(NSEvent.mouseLocation)
        overToolbar = toolbarFrame?.contains(NSEvent.mouseLocation) == true
        updateHover()
    }

    @objc private func dockingDidChange() {
        if !prefs.bool(forKey: LanternDockEdge.enabledKey) { undock() }
    }

    fileprivate func undock() {
        setTucked(false)
        dockEdge = nil
        dockedFrame = nil
        if prefs.object(forKey: LanternDockEdge.edgeKey) != nil { prefs.removeObject(forKey: LanternDockEdge.edgeKey) }
    }

    // Called only at the end of a drag. Keep the full-size origin as the persistent position.
    func finishDrag() {
        fitScreen()
        if prefs.bool(forKey: LanternDockEdge.enabledKey), let display = lampScreen,
           let edge = availableDockEdge(on: display) {
            setFrameOrigin(edge.origin(for: frame, in: display.visibleFrame))
            dockEdge = edge
            dockedFrame = frame
            prefs.set(edge.rawValue, forKey: LanternDockEdge.edgeKey)
        }
        prefs.set(Int(LanternSize.savedPoints(in: prefs).rounded()), forKey: LanternSize.preference)
        prefs.set(NSStringFromPoint(frame.origin), forKey: "origin")
        refreshPointer()
    }

    private func makeToolbar() -> NSPanel {
        let toolbarPanel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered, defer: false)
        toolbarPanel.backgroundColor = .clear
        toolbarPanel.isOpaque = false
        toolbarPanel.level = level
        toolbarPanel.hidesOnDeactivate = false
        toolbarPanel.becomesKeyOnlyIfNeeded = true
        toolbarPanel.isReleasedWhenClosed = false
        toolbarPanel.collectionBehavior = collectionBehavior
        let buttons = HoverHostingView(rootView: toolbarContent)
        buttons.sizingOptions = []
        buttons.hoverChanged = { [weak self] inside in
            self?.overToolbar = inside
            self?.updateHover()
        }
        toolbarPanel.contentView = buttons
        return toolbarPanel
    }

    private var lampScreen: NSScreen? {
        let expanded = dockedFrame ?? frame
        let center = NSPoint(x: expanded.midX, y: expanded.midY)
        return NSScreen.screens.first { $0.frame.contains(center) } ?? screen ?? NSScreen.main
    }
    var toolbarFrame: CGRect? { toolbarPanel?.isVisible == true ? toolbarPanel?.frame : nil }

    func setLampHover(_ inside: Bool) {
        overLamp = inside
        updateHover()
    }

    func fitScreen() {
        guard let display = lampScreen else { return }
        let wasTucked = tucked
        setTucked(false)
        let bounds = display.visibleFrame
        setFrameOrigin(NSPoint(x: max(bounds.minX, min(frame.minX, bounds.maxX - frame.width)),
                               y: max(bounds.minY, min(frame.minY, bounds.maxY - frame.height))))
        if let dockEdge { restoreDock(dockEdge, on: display, tuck: wasTucked) }
        if let toolbarPanel, toolbarPanel.isVisible { repositionToolbar(toolbarPanel) }
    }

    @objc private func lanternSizeDidChange() {
        guard let bounds = lampScreen?.visibleFrame else { return }
        let wasTucked = tucked
        setTucked(false)
        let points = LanternSize.savedPoints(in: prefs)
        let next = LanternSize.frame(points: points, resizing: frame, in: bounds)
        let previousOrigin = frame.origin
        setFrame(next, display: true)
        if pressed {
            downOrigin.x += frame.minX - previousOrigin.x
            downOrigin.y += frame.minY - previousOrigin.y
        }
        if let dockEdge {
            dockedFrame = frame
            // A larger lantern can extend into the vertical span of a neighboring screen.
            if let display = lampScreen, availableDockEdge(on: display) == dockEdge {
                setTucked(wasTucked)
            } else { undock() }
        }
        prefs.set(NSStringFromPoint((dockedFrame ?? frame).origin), forKey: "origin")
        if let toolbarPanel, toolbarPanel.isVisible { repositionToolbar(toolbarPanel) }
    }

    @objc private func lanternOpacityDidChange() {
        alphaValue = CGFloat(LanternSize.savedOpacity(in: prefs))
    }

    @objc private func toolbarPlacementDidChange(_ notification: Notification) {
        if let toolbarPanel, toolbarPanel.isVisible { repositionToolbar(toolbarPanel) }
    }

    private func repositionToolbar(_ toolbarPanel: NSPanel) {
        guard let bounds = lampScreen?.visibleFrame else { return }
        let placement = ToolbarPlacement(rawValue: prefs.string(forKey: ToolbarPlacement.preference) ?? "") ?? .below
        toolbarPanel.setFrame(placement.frame(nextTo: frame, in: bounds), display: true)
    }

    private func updateHover() {
        hideTask?.cancel()
        hideTask = nil
        guard !pressed, !showingMenu else { return }
        if overLamp || overToolbar {
            guard isVisible, NSEvent.pressedMouseButtons == 0 else { return }
            setTucked(false)
            guard toolbarPanel?.isVisible != true else { return }
            let panel = toolbarPanel ?? makeToolbar()
            toolbarPanel = panel
            repositionToolbar(panel)
            panel.orderFrontRegardless()
        } else if toolbarPanel?.isVisible == true || (dockEdge != nil && !tucked && !showingControls) {
            hideTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled, let self else { return }
                self.dismissToolbar()
                if !self.showingControls { self.setTucked(true) }
            }
        }
    }

    func dismissToolbar() {
        hideTask?.cancel()
        hideTask = nil
        overToolbar = false
        overLamp = false
        toolbarPanel?.orderOut(nil)
    }

    func closeLantern() {
        NotificationCenter.default.removeObserver(self)
        dismissToolbar()
        toolbarPanel?.close()
        toolbarPanel?.contentView = nil
        toolbarPanel = nil
        close()
        contentView = nil
    }

    private func presentContextMenu(for event: NSEvent) {
        // The tracking loop may consume mouse-up. A control-click must never become a tap.
        pressed = false
        dismissToolbar()
        if let view = contentView { showContextMenu?(event, view) }
    }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .rightMouseDown:
            presentContextMenu(for: event)
        case .leftMouseDown where event.modifierFlags.contains(.control):
            presentContextMenu(for: event)
        case .leftMouseDown:
            pressed = true
            // Expanding a right tab moves the window underneath this event.
            downPoint = convertPoint(toScreen: event.locationInWindow)
            onPress?(event)
            setTucked(false)
            dismissToolbar()
            downOrigin = frame.origin
            dragged = false
        case .leftMouseDragged:
            guard pressed else { return }
            let point = convertPoint(toScreen: event.locationInWindow)
            let dx = point.x - downPoint.x, dy = point.y - downPoint.y
            if !dragged && hypot(dx, dy) >= 3 {
                dragged = true
                undock()
            }
            if dragged { setFrameOrigin(NSPoint(x: downOrigin.x + dx, y: downOrigin.y + dy)) }
        case .leftMouseUp:
            guard pressed else { return }
            pressed = false
            if dragged { finishDrag() }
            else { onTap?() }
        default: super.sendEvent(event)
        }
    }
}

private let unlimitedMarker = "♾️"
private let privacyMarker = "◐"

private extension LampState {
    var showsUnlimitedMarker: Bool { active && hold == .manual && end == .distantFuture }
    var lampAccessibilityLabel: String {
        let label = "Wickwatch · " + headline
        return showsUnlimitedMarker ? label + tr(" · Unlimited manual session", " · 手动不限时守候") : label
    }
}

struct DeskLamp: View {
    @ObservedObject var model: LampState
    @ObservedObject var displayControl: DisplayController
    let theme: WickwatchTheme
    let edge: LanternDockEdge?
    @Environment(\.colorScheme) private var scheme
    let openControls: () -> Void
    var body: some View {
        Group {
            if let edge {
                let palette = PanelPalette(theme: theme, scheme: scheme)
                let shape = RoundedRectangle(cornerRadius: min(5, palette.controlRadius))
                Image(systemName: edge == .left ? "chevron.right" : "chevron.left")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(displayControl.hasDisconnectedDisplays ? Color.indigo :
                                        (theme == .classic ? (model.active ? Color.orange : Color.primary) : palette.accent))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if theme == .classic { shape.fill(.regularMaterial) } else { shape.fill(palette.chrome) }
                    }
            } else {
                Lantern(lit: model.active, privacy: displayControl.hasDisconnectedDisplays, theme: theme)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if edge == nil, model.showsUnlimitedMarker {
                GeometryReader { geo in
                    Text(verbatim: unlimitedMarker)
                        .font(.system(size: max(8.5, min(13, geo.size.width * 0.24))))
                        .fixedSize()
                        .padding(1.5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .allowsHitTesting(false)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(model.lampAccessibilityLabel))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { openControls() }
        .help(tr("Click for controls. Right-click for the session menu. Hover for shortcuts or drag to move.",
                 "单击打开面板，右键查看守候菜单。悬停显示快捷操作，拖动可移动。"))
    }
}

@MainActor
func menuGlyph(lit: Bool, theme: WickwatchTheme = .classic) -> NSImage {
    let image = NSImage(size: .init(width: 20, height: 18), flipped: true) { _ in
        if theme != .classic, let context = NSGraphicsContext.current?.cgContext {
            ThemeEmblem.drawMenuGlyph(in: context, theme: theme, lit: lit)
            return true
        }
        NSColor.black.setStroke()
        let path = NSBezierPath()
        path.lineWidth = 1.5
        path.lineCapStyle = .round
        path.move(to: .init(x: 6, y: 6))
        path.curve(to: .init(x: 14, y: 6), controlPoint1: .init(x: 7, y: -0.5), controlPoint2: .init(x: 13, y: -0.5))
        for y: CGFloat in [6, 15.8] {
            path.move(to: .init(x: 4.5, y: y)); path.line(to: .init(x: 15.5, y: y))
        }
        path.appendRoundedRect(.init(x: 6.3, y: 6.2, width: 7.4, height: 9), xRadius: 2, yRadius: 2)
        path.stroke()
        if lit {
            NSColor.black.setFill()
            NSBezierPath(ovalIn: .init(x: 8.3, y: 9, width: 3.4, height: 4.5)).fill()
        }
        return true
    }
    image.isTemplate = true
    return image
}

@MainActor
private final class ControlsWindow: NSPanel {
    private let form: PanelInputs

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    init(model: LampState, displayControl: DisplayController, webRemote: WebRemoteController, form: PanelInputs,
         globalShortcuts: GlobalShortcuts, general: GeneralSettingsModel, bounds: CGRect) {
        self.form = form
        let style: NSWindow.StyleMask = [.borderless]
        let size = CGSize(width: min(436, bounds.width), height: min(548, bounds.height))
        super.init(contentRect: CGRect(origin: .zero, size: size), styleMask: style, backing: .buffered, defer: false)
        title = "Wickwatch"
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isReleasedWhenClosed = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let controller = NSHostingController(rootView: ControlPanel(
            model: model,
            displayControl: displayControl,
            webRemote: webRemote,
            form: form,
            globalShortcuts: globalShortcuts,
            general: general
        ))
        controller.sizingOptions = []
        contentViewController = controller
        setContentSize(size)
    }

    // Intercept local Command-number shortcuts even when a text field has keyboard focus.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if modifiers == .command, let digits = event.charactersIgnoringModifiers,
           let number = Int(digits), let page = PanelPage(rawValue: number) {
            form.page = page
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) { close() }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model: LampState
    let displayControl: DisplayController
    let webRemote: WebRemoteController
    let smoke: Bool
    private var item: NSStatusItem!
    private var lantern: LampPanel?
    private var hotCorners: HotCornerMonitor?
    private var panel: ControlsWindow?
    private var outsideClickMonitor: Any?
    private var menuCountdownTimer: Timer?
    private var signalSources = [DispatchSourceSignal]()
    private let general: GeneralSettingsModel
    private let managesUserSettings: Bool
    private lazy var globalShortcuts = GlobalShortcuts(prefs: model.prefs) { [weak self] action in
        guard let self else { return }
        switch action {
        case .manual: model.toggleManualSession()
        case .displayPrivacy: displayControl.togglePrivacyBlackout()
        case .agents: model.toggleAgentWatch()
        case .controls: showControls(fromLantern: false, toggle: false)
        }
    }
    private lazy var form = PanelInputs(prefs: model.prefs)
    private lazy var sessionMenu = SessionMenu(model: model, displayControl: displayControl, general: general, form: form) { [weak self] in
        self?.showControls(fromLantern: false, toggle: false)
    }
    var previewPath: String?
    private var shownState: Bool?
    private var shownTheme: WickwatchTheme?

    private struct IconPress {
        let began: TimeInterval
        let closesPanel: Bool
        let togglesManual: Bool
    }
    private var lampPress: IconPress?
    private var statusPress: IconPress?
    private var lastPanelDismissal: TimeInterval?

    init(model: LampState, smoke: Bool, managesUserSettings: Bool) {
        self.model = model
        let dc = DisplayController(prefs: model.prefs)
        self.displayControl = dc
        self.webRemote = WebRemoteController(prefs: model.prefs, displayControl: dc)
        self.smoke = smoke
        self.managesUserSettings = managesUserSettings
        general = GeneralSettingsModel(prefs: model.prefs)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(statusButtonPressed(_:))
        _ = item.button?.sendAction(on: [.leftMouseDown, .leftMouseUp, .rightMouseUp])
        model.companionChanged = { [weak self] in self?.syncLantern() }
        model.appearanceChanged = { [weak self] in self?.syncStatus() }
        model.onSessionEnded = { [weak self] in self?.displayControl.handleSessionEnded() }
        displayControl.onStateChanged = { [weak self] in
            self?.syncStatus()
            self?.webRemote.displayTopologyChanged()
        }
        general.onThemeChange = { [weak self] selected in
            guard let self else { return }
            lantern?.setTheme(selected)
            webRemote.setTheme(selected)
            syncStatus()
        }
        syncLantern()
        hotCorners = HotCornerMonitor(prefs: model.prefs) { [weak self] action in
            guard let self else { return }
            switch action {
            case .none: break
            case .toggleManual: model.toggleManualSession()
            case .toggleDisplayPrivacy: displayControl.togglePrivacyBlackout()
            case .toggleAgents: model.toggleAgentWatch()
            case .showPanel: showControls(fromLantern: model.effectiveCompanion, toggle: false)
            }
        }
        hotCorners?.start()
        if managesUserSettings {
            displayControl.start()
            installTerminationSignals()
            model.prepareSessionReminders()
        }
        model.launch()
        if managesUserSettings {
            general.start()
            globalShortcuts.start()
        }
        if smoke { Task { @MainActor in await checkInterface() } }
    }

    private func installTerminationSignals() {
        for sig in [SIGTERM, SIGINT] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                MainActor.assumeIsolated {
                    NSApp.terminate(nil)
                }
            }
            source.resume()
            signalSources.append(source)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showControls(fromLantern: false, toggle: false)
        return true
    }

    func applicationDidResignActive(_ notification: Notification) {
        if panel?.isVisible == true { lastPanelDismissal = ProcessInfo.processInfo.systemUptime }
        panel?.close()
    }
    func applicationDidChangeScreenParameters(_ notification: Notification) {
        lantern?.fitScreen()
        displayControl.refreshDisplays()
    }
    func applicationWillTerminate(_ notification: Notification) {
        menuCountdownTimer?.invalidate()
        menuCountdownTimer = nil
        signalSources.forEach { $0.cancel() }
        signalSources.removeAll()
        webRemote.stop()
        panel?.close()
        hotCorners?.stop()
        if managesUserSettings {
            globalShortcuts.stop()
            general.stop()
            displayControl.stop()
        }
        lantern?.closeLantern()
        model.stop()
    }

    private func syncLantern() {
        if model.effectiveCompanion {
            if lantern == nil {
                let lamp = LampPanel(model: model, displayControl: displayControl, theme: general.theme)
                if panel?.isVisible == true { lamp.holdOpenForControls(true) }
                lamp.onPress = { [weak self] event in
                    guard let self else { return }
                    lampPress = iconPress(for: event)
                }
                lamp.onTap = { [weak self] in
                    guard let self else { return }
                    finishIconPress(lampPress, fromLantern: true)
                    lampPress = nil
                }
                lamp.openControls = { [weak self] in self?.showControls(fromLantern: true, toggle: false) }
                lamp.showContextMenu = { [weak self] event, view in self?.showSessionMenu(for: event, in: view) }
                lantern = lamp
            }
            lantern?.orderFrontRegardless()
        } else {
            lantern?.closeLantern()
            lantern = nil
        }
    }

    static func compactMenuCountdown(_ remaining: TimeInterval) -> String {
        let minutes = max(1, Int(ceil(remaining / 60)))
        if minutes >= 60 {
            let h = minutes / 60
            let m = minutes % 60
            return m == 0 ? "\(h)h" : String(format: "%dh%02d", h, m)
        }
        return "\(minutes)m"
    }

    private func syncStatus() {
        if shownState != model.active || shownTheme != general.theme {
            shownState = model.active
            shownTheme = general.theme
            item.button?.image = menuGlyph(lit: model.active, theme: general.theme)
        }
        let marker: String
        var nextMenuTick: Date?
        if model.showsUnlimitedMarker {
            marker = unlimitedMarker
        } else if model.showMenuCountdown, model.active, model.hold == .manual,
                  let end = model.end, end != .distantFuture {
            let remaining = end.timeIntervalSinceNow
            if remaining > 0 {
                marker = " " + Self.compactMenuCountdown(remaining)
                let minutes = max(1, Int(ceil(remaining / 60)))
                // Schedule next refresh right when the displayed ceiling minute drops by 1.
                let nextDrop = end.addingTimeInterval(-TimeInterval((minutes - 1) * 60))
                nextMenuTick = max(Date().addingTimeInterval(1), nextDrop)
            } else {
                marker = ""
            }
        } else if displayControl.hasDisconnectedDisplays {
            marker = " " + privacyMarker
        } else {
            marker = ""
        }

        if let button = item.button, button.title != marker {
            button.title = marker
            button.imagePosition = marker.isEmpty ? .imageOnly : .imageLeft
            item.length = marker.isEmpty ? NSStatusItem.squareLength : NSStatusItem.variableLength
        }
        scheduleMenuCountdown(nextMenuTick)

        var tooltip = "Wickwatch · " + model.headline + "\n" + model.detail
        if displayControl.hasDisconnectedDisplays {
            tooltip += "\n" + tr("Physical display disconnected (virtual screen active)", "物理屏已断开（虚拟屏接管中）")
        }
        item.button?.toolTip = tooltip
        item.button?.setAccessibilityLabel(model.lampAccessibilityLabel)
    }

    private func scheduleMenuCountdown(_ deadline: Date?) {
        if menuCountdownTimer?.fireDate == deadline { return }
        menuCountdownTimer?.invalidate()
        menuCountdownTimer = nil
        guard let deadline else { return }
        let timer = Timer(fire: deadline, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.menuCountdownTimer = nil
                self?.syncStatus()
            }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        menuCountdownTimer = timer
    }

    @objc private func statusButtonPressed(_ sender: NSStatusBarButton) {
        handleStatusButton(sender, event: NSApp.currentEvent)
    }

    private func iconPress(for event: NSEvent) -> IconPress {
        let modifiers = event.modifierFlags.intersection([.option, .command, .control, .shift])
        return IconPress(began: event.timestamp, closesPanel: panel?.isVisible == true,
                         togglesManual: modifiers == .option)
    }

    private func finishIconPress(_ press: IconPress?, fromLantern: Bool) {
        if let press, press.togglesManual {
            if let lastPanelDismissal, lastPanelDismissal >= press.began { return }
            model.toggleManualSession()
            return
        }
        // Snapshot the intended direction on mouse-down. If AppKit has already dismissed the
        // panel during this very press, mouse-up completes the close instead of reopening it.
        if let press, press.closesPanel || (lastPanelDismissal.map { $0 >= press.began } ?? false) {
            lantern?.dismissToolbar()
            panel?.close()
        } else {
            showControls(fromLantern: fromLantern)
        }
    }

    private func handleStatusButton(_ button: NSStatusBarButton, event: NSEvent?) {
        guard let event else { togglePanel(); return }
        switch event.type {
        case .leftMouseDown:
            statusPress = iconPress(for: event)
        case .rightMouseUp:
            statusPress = nil
            showSessionMenu(for: event, in: button)
        case .leftMouseUp:
            let press = statusPress
            statusPress = nil
            if event.modifierFlags.contains(.control) {
                showSessionMenu(for: event, in: button)
            } else {
                finishIconPress(press, fromLantern: false)
            }
        default: togglePanel()
        }
    }

    private func showSessionMenu(for event: NSEvent, in view: NSView) {
        // An edge tab can expand and move its window, so capture the click's screen position first.
        let screenPoint = event.window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
        let lamp = lantern
        lamp?.holdOpenForMenu(true)
        defer { lamp?.holdOpenForMenu(false) }
        guard let window = view.window else { return }
        let point = view.convert(window.convertPoint(fromScreen: screenPoint), from: nil)
        sessionMenu.menu.popUp(positioning: nil, at: point, in: view)
    }

    @objc func togglePanel() { showControls(fromLantern: false) }

    private func showControls(fromLantern: Bool, toggle: Bool = true) {
        lantern?.dismissToolbar()
        if toggle, let panel, panel.isVisible { panel.close(); return }
        let anchor = (fromLantern ? lantern?.frame : item.button?.window?.frame) ?? lantern?.frame
        let screen = anchor.flatMap { rect in NSScreen.screens.first { $0.frame.intersects(rect) } } ?? NSScreen.main
        guard let bounds = screen?.visibleFrame else { return }
        let panel = self.panel ?? ControlsWindow(
            model: model,
            displayControl: displayControl,
            webRemote: webRemote,
            form: form,
            globalShortcuts: globalShortcuts,
            general: general,
            bounds: bounds
        )
        self.panel = panel
        lantern?.holdOpenForControls(true)
        panel.delegate = self
        let anchorRect = anchor ?? CGRect(x: bounds.midX, y: bounds.maxY, width: 0, height: 0)
        let size = panel.frame.size
        let x = max(bounds.minX, min(bounds.maxX - size.width, anchorRect.midX - size.width / 2))
        let lower = anchorRect.minY - size.height - 5
        let y = lower >= bounds.minY ? lower : min(bounds.maxY - size.height, anchorRect.maxY + 5)
        panel.setFrameOrigin(.init(x: x, y: max(bounds.minY, y)))
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        if outsideClickMonitor == nil {
            outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self, weak panel] event in
                guard let self, let panel, self.panel === panel else { return }
                self.handleOutsideClick(at: HotCornerMonitor.screenPoint(for: event), in: panel)
            }
        }
    }

    private func handleOutsideClick(at point: NSPoint, in panel: ControlsWindow) {
        if let button = item.button, let window = button.window,
           window.convertToScreen(button.convert(button.bounds, to: nil)).contains(point) { return }
        if let lamp = lantern, lamp.isVisible, lamp.frame.contains(point) { return }
        lastPanelDismissal = ProcessInfo.processInfo.systemUptime
        panel.close()
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? ControlsWindow, closing === panel else { return }
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
        // Keep drafts and the selected page. Drop the hidden SwiftUI tree, its tasks and observers.
        closing.contentViewController = nil
        form.qr = false
        form.copied = false
        panel = nil
        lantern?.holdOpenForControls(false)
    }

    private func checkToolbar() -> Bool {
        guard let lamp = lantern, let bounds = lamp.screen?.visibleFrame else { return false }
        guard lamp.frame.size == LanternSize.compact.dimensions else { return false }
        lamp.setLampHover(true)
        // Exercise all presets plus custom slider sizes and opacity updates.
        for points in [LanternSize.compact.rawValue, 32, LanternSize.small.rawValue, 76, LanternSize.original.rawValue, LanternSize.large.rawValue] {
            model.prefs.set(points, forKey: LanternSize.preference)
            let expectedLamp = LanternSize.frame(points: CGFloat(points), resizing: lamp.frame, in: bounds)
            NotificationCenter.default.post(name: .wickwatchLanternResized, object: model.prefs)
            guard lamp.frame.size == CGSize(width: points, height: points), bounds.contains(lamp.frame),
                  abs(lamp.frame.midX - expectedLamp.midX) <= 1, abs(lamp.frame.midY - expectedLamp.midY) <= 1,
                  lamp.contentView?.bounds.size == CGSize(width: points, height: points), lamp.toolbarFrame != nil else {
                print("Lantern size \(points): expected \(expectedLamp), actual \(lamp.frame)")
                return false
            }
            for placement in ToolbarPlacement.allCases {
                model.prefs.set(placement.rawValue, forKey: ToolbarPlacement.preference)
                NotificationCenter.default.post(name: .wickwatchToolbarMoved, object: model.prefs)
                let expected = placement.frame(nextTo: lamp.frame, in: bounds)
                guard let actual = lamp.toolbarFrame, bounds.contains(actual),
                      abs(actual.minX - expected.minX) <= 1, abs(actual.minY - expected.minY) <= 1,
                      actual.size == expected.size else {
                    print("Toolbar \(placement.rawValue): expected \(expected), actual \(String(describing: lamp.toolbarFrame))")
                    return false
                }
            }
        }
        model.prefs.set(0.55, forKey: LanternSize.opacityPreference)
        NotificationCenter.default.post(name: .wickwatchLanternOpacityChanged, object: model.prefs)
        guard abs(lamp.alphaValue - 0.55) < 0.01 else { return false }
        model.prefs.set(1.0, forKey: LanternSize.opacityPreference)
        NotificationCenter.default.post(name: .wickwatchLanternOpacityChanged, object: model.prefs)
        guard abs(lamp.alphaValue - 1.0) < 0.01 else { return false }
        let savedFrame = lamp.frame
        model.companion = false
        guard lamp.toolbarFrame == nil, !lamp.isVisible, lantern == nil else { return false }
        _ = applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
        guard panel?.isVisible == true else { return false }
        model.companion = true
        guard let restored = lantern, restored.frame.size == savedFrame.size,
              abs(restored.frame.minX - savedFrame.minX) <= 1, abs(restored.frame.minY - savedFrame.minY) <= 1 else { return false }
        lantern?.setLampHover(true)
        lantern?.openControls?()
        return lantern?.isVisible == true && panel?.isVisible == true && lantern?.toolbarFrame == nil
    }

    private func checkMouse(_ type: NSEvent.EventType, _ window: NSWindow,
                            _ flags: NSEvent.ModifierFlags = [], at point: CGPoint? = nil) -> NSEvent? {
        guard let view = window.contentView else { return nil }
        let center = point ?? CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        return NSEvent.mouseEvent(with: type, location: view.convert(center, to: nil), modifierFlags: flags,
                                  timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                  context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
    }

    private func checkContextMenusAndIndicator() -> Bool {
        guard let lamp = lantern, let button = item.button, let buttonWindow = button.window,
              button.action == #selector(statusButtonPressed(_:)) else { return false }
        let initialFrame = lamp.frame
        let compact = NSStatusItem.squareLength
        guard button.title.isEmpty, item.length == compact else { return false }

        // Test live duration switching without extinguishing the lamp!
        model.start(minutes: 30, delayed: false)
        guard model.active, !model.showsUnlimitedMarker, button.title.isEmpty else { return false }
        model.selectDuration(.twoHours)
        guard model.active, let twoHourEnd = model.end, twoHourEnd.timeIntervalSinceNow > 115 * 60 else { return false }
        model.selectDuration(.unlimited)
        guard model.active, model.showsUnlimitedMarker, button.title == unlimitedMarker,
              button.imagePosition == .imageLeft, item.length == NSStatusItem.variableLength,
              lamp.frame == initialFrame else { return false }
        model.selectDuration(.thirty)
        guard model.active, !model.showsUnlimitedMarker, button.title.isEmpty,
              button.imagePosition == .imageOnly, item.length == compact else { return false }

        // Exercise optional menu bar countdown and verify its timer releases when turned off.
        model.showMenuCountdown = true
        guard (button.title.contains("30m") || button.title.contains("29m")), menuCountdownTimer != nil else { return false }
        model.showMenuCountdown = false
        guard button.title.isEmpty, menuCountdownTimer == nil else { return false }

        // Drive both entry points with local AppKit events, never global input.
        let originalTheme = general.theme
        let sessionDeadline = model.end
        defer { general.theme = originalTheme }
        func tracks(selecting selected: WickwatchTheme, _ activate: () -> Void) -> Bool {
            var appliedSelection = false
            let dismiss = Timer(timeInterval: 0.18, repeats: false) { _ in
                MainActor.assumeIsolated {
                    let root = self.sessionMenu.menu
                    defer { root.cancelTracking() }
                    guard self.sessionMenu.countdownTimer?.isValid == true,
                          let choices = root.item(withTitle: tr("Interface theme", "界面主题"))?.submenu,
                          let target = choices.item(withTitle: selected.title) else { return }
                    choices.performActionForItem(at: choices.index(of: target))
                    appliedSelection = self.general.theme == selected && self.model.active
                        && self.model.hold == .manual && self.model.end == sessionDeadline
                        && WickwatchTheme.load(from: self.model.prefs) == selected
                        && choices.items.filter { $0.state == .on }.map(\.title) == [selected.title]
                }
            }
            RunLoop.main.add(dismiss, forMode: .common)
            RunLoop.main.add(dismiss, forMode: .eventTracking)
            defer { dismiss.invalidate() }
            activate()
            return appliedSelection && sessionMenu.countdownTimer == nil
        }
        guard let lampRight = checkMouse(.rightMouseDown, lamp), let lampControl = checkMouse(.leftMouseDown, lamp, .control),
              let lampUp = checkMouse(.leftMouseUp, lamp),
              let statusRight = checkMouse(.rightMouseUp, buttonWindow), let statusControl = checkMouse(.leftMouseUp, buttonWindow, .control) else { return false }
        for theme in WickwatchTheme.allCases {
            guard tracks(selecting: theme, { lamp.sendEvent(lampRight) }) else { return false }
        }
        guard tracks(selecting: originalTheme, { lamp.sendEvent(lampControl) }) else { return false }
        lamp.sendEvent(lampUp)
        guard panel == nil, lamp.frame == initialFrame else { return false }
        for theme in WickwatchTheme.allCases {
            guard tracks(selecting: theme, { handleStatusButton(button, event: statusRight) }) else { return false }
        }
        guard tracks(selecting: originalTheme, { handleStatusButton(button, event: statusControl) }),
              panel == nil, sessionMenu.countdownTimer == nil else { return false }
        func clickLamp() {
            guard let down = checkMouse(.leftMouseDown, lamp), let up = checkMouse(.leftMouseUp, lamp) else { return }
            lamp.sendEvent(down)
            lamp.sendEvent(up)
        }
        func clickStatus(dismissDuringPress: Bool = false) {
            guard let down = checkMouse(.leftMouseDown, buttonWindow), let up = checkMouse(.leftMouseUp, buttonWindow) else { return }
            handleStatusButton(button, event: down)
            if dismissDuringPress {
                applicationDidResignActive(Notification(name: NSApplication.didResignActiveNotification, object: NSApp))
            }
            handleStatusButton(button, event: up)
        }
        clickLamp()
        guard panel?.isVisible == true else { print("UI check failed: left-click lantern did not open"); return false }
        clickLamp()
        guard panel == nil else { print("UI check failed: second lantern click did not close"); return false }
        clickStatus()
        guard panel?.isVisible == true else { print("UI check failed: left-click status item did not open"); return false }
        clickStatus()
        guard panel == nil else { print("UI check failed: second status item click did not close"); return false }
        clickLamp()
        clickStatus(dismissDuringPress: true)
        guard panel == nil else { print("UI check failed: status mouse-up reopened a dismissed panel"); return false }
        clickStatus()
        guard let closingDown = checkMouse(.leftMouseDown, lamp) else { return false }
        lamp.sendEvent(closingDown)
        applicationDidResignActive(Notification(name: NSApplication.didResignActiveNotification, object: NSApp))
        lamp.sendEvent(lampUp)
        guard panel == nil else { print("UI check failed: lantern mouse-up reopened a dismissed panel"); return false }
        _ = applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
        clickLamp()
        guard panel == nil, model.active else { print("UI check failed: lantern click after Finder reopen"); return false }
        guard let down = checkMouse(.leftMouseDown, lamp),
              let drag = checkMouse(.leftMouseDragged, lamp, at: CGPoint(x: lamp.frame.width / 2 - 12, y: lamp.frame.height / 2)) else { return false }
        lamp.sendEvent(down)
        lamp.sendEvent(drag)
        lamp.sendEvent(lampUp)
        guard panel == nil, lamp.frame.origin != initialFrame.origin else {
            print("UI check failed: drag or drag mouse-up incorrectly opened controls")
            return false
        }
        lamp.setFrameOrigin(initialFrame.origin)
        model.prefs.set(NSStringFromPoint(initialFrame.origin), forKey: "origin")
        model.cancel()
        guard let optionDown = checkMouse(.leftMouseDown, lamp, .option),
              let optionUp = checkMouse(.leftMouseUp, lamp, .option),
              let menuDown = checkMouse(.leftMouseDown, buttonWindow, .option),
              let menuUp = checkMouse(.leftMouseUp, buttonWindow, .option) else { return false }
        lamp.sendEvent(optionDown)
        lamp.sendEvent(optionUp)
        guard model.manual, panel == nil else { print("UI check failed: Option-click on the lantern"); return false }
        handleStatusButton(button, event: menuDown)
        handleStatusButton(button, event: menuUp)
        guard !model.manual, panel == nil else { print("UI check failed: Option-click on the status item"); return false }
        return !model.showsUnlimitedMarker && button.title.isEmpty && item.length == compact
    }

    private func checkDocking() async -> Bool {
        guard let lamp = lantern, !NSScreen.screens.isEmpty else { return false }
        let size = lamp.frame.size
        let origin = lamp.frame.origin
        let prefs = model.prefs
        guard !prefs.bool(forKey: LanternDockEdge.enabledKey) else { return false }
        prefs.set(true, forKey: LanternDockEdge.enabledKey)
        defer {
            prefs.removeObject(forKey: LanternDockEdge.enabledKey)
            NotificationCenter.default.post(name: .wickwatchDockingChanged, object: prefs)
            lamp.setFrameOrigin(origin)
            prefs.set(NSStringFromPoint(origin), forKey: "origin")
            lamp.dismissToolbar()
        }
        for edge in [LanternDockEdge.left, .right] {
            let displays = NSScreen.screens
            let target = edge == .left ? displays.min(by: { $0.frame.minX < $1.frame.minX })
                                       : displays.max(by: { $0.frame.maxX < $1.frame.maxX })
            guard let display = target else { return false }
            let bounds = display.visibleFrame
            lamp.setLampHover(true)
            lamp.undock()
            let expanded = CGRect(origin: .init(x: bounds.minX, y: bounds.midY), size: size)
            lamp.setFrameOrigin(edge.origin(for: expanded, in: bounds))
            lamp.finishDrag()
            lamp.setLampHover(false)
            try? await Task.sleep(for: .milliseconds(320))
            guard lamp.frame.width == LanternDockEdge.tabWidth, bounds.contains(lamp.frame),
                  prefs.string(forKey: LanternDockEdge.edgeKey) == edge.rawValue else { return false }
            let restored = LampPanel(model: model, displayControl: displayControl)
            let restoredTab = restored.frame == lamp.frame
            restored.closeLantern()
            guard restoredTab else { return false }
            guard let down = checkMouse(.leftMouseDown, lamp), let up = checkMouse(.leftMouseUp, lamp) else { return false }
            lamp.sendEvent(down)
            lamp.sendEvent(up)
            guard panel?.isVisible == true, lamp.frame.size == size else {
                print("UI check failed: clicking the compact edge tab did not reveal and open controls")
                return false
            }
            guard let secondDown = checkMouse(.leftMouseDown, lamp), let secondUp = checkMouse(.leftMouseUp, lamp) else { return false }
            lamp.sendEvent(secondDown)
            lamp.sendEvent(secondUp)
            guard panel == nil else { print("UI check failed: clicking the revealed edge lamp did not close controls"); return false }
            lamp.setLampHover(true)
            guard lamp.frame.size == size, lamp.toolbarFrame != nil else { return false }
            lamp.holdOpenForMenu(true)
            lamp.setLampHover(false)
            try? await Task.sleep(for: .milliseconds(250))
            guard lamp.frame.size == size, lamp.toolbarFrame == nil else { return false }
            lamp.holdOpenForMenu(false)
        }
        return true
    }

    private func capturePanel(_ view: NSView, to destinations: [URL]) throws {
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard !destinations.isEmpty else { return }
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        for url in destinations { try png.write(to: url, options: .atomic) }
    }

    private func captureSessionPreview(themeName: String) async throws {
        guard let theme = WickwatchTheme(rawValue: themeName), let previewPath else {
            throw NSError(domain: "Wickwatch.UI", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "WICKWATCH_DOC_THEME needs a valid theme and --ui-check PNG"
            ])
        }
        general.setAppearance(.light)
        general.theme = theme
        model.activateOrSwitchDuration(.thirty)
        showControls(fromLantern: false, toggle: false)
        // Give the hosting view a display cycle for its initial SwiftUI layout and onAppear updates.
        try await Task.sleep(for: .milliseconds(300))
        guard let panel, panel.isVisible, let view = panel.contentView, view.window === panel, !view.bounds.isEmpty,
              form.page == .session, model.active, let command = model.currentWatchCommand,
              command.argumentsText == "--for 30m" else {
            throw NSError(domain: "Wickwatch.UI", code: 4, userInfo: [
                NSLocalizedDescriptionKey: "The Session panel or its 30-minute command is unavailable"
            ])
        }
        try capturePanel(view, to: [URL(fileURLWithPath: previewPath)])
        print("Session preview: \(general.launchLanguage.rawValue) / \(theme.rawValue) / \(command.argumentsText)")
    }

    private func checkThemePages(in window: ControlsWindow) async throws {
        let originalTheme = general.theme
        let originalAppearance = general.appearance
        let output = ProcessInfo.processInfo.environment["WICKWATCH_UI_SNAPSHOTS"].map {
            URL(fileURLWithPath: $0, isDirectory: true)
        }
        defer {
            general.theme = originalTheme
            general.setAppearance(originalAppearance)
        }
        for appearance in [InterfaceAppearance.light, .dark] {
            general.setAppearance(appearance)
            for theme in WickwatchTheme.allCases {
                general.theme = theme
                for page in PanelPage.allCases {
                    let digit = String(page.rawValue)
                    guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                                                       windowNumber: window.windowNumber, context: nil, characters: digit,
                                                       charactersIgnoringModifiers: digit, isARepeat: false, keyCode: 0),
                          window.performKeyEquivalent(with: event), form.page == page else {
                        throw NSError(domain: "Wickwatch.UI", code: 1, userInfo: [NSLocalizedDescriptionKey: "Command-\(digit) failed to select \(page) in \(theme) / \(appearance)"])
                    }
                    try await Task.sleep(for: .milliseconds(220))
                    guard panel === window, model.active, general.theme == theme,
                          let view = window.contentView, !view.bounds.isEmpty else {
                        let state = "same window: \(panel === window), application active: \(NSApp.isActive), session active: \(model.active), theme: \(general.theme)"
                        throw NSError(domain: "Wickwatch.UI", code: 2, userInfo: [NSLocalizedDescriptionKey: "Lost \(page) in \(theme) / \(appearance) (\(state))"])
                    }
                    var destinations: [URL] = []
                    if let output {
                        destinations.append(output.appendingPathComponent("\(theme.rawValue)-\(appearance.rawValue)-\(page).png"))
                    }
                    if theme == .classic, appearance == .light, page == .session, let previewPath {
                        destinations.append(URL(fileURLWithPath: previewPath))
                    }
                    try capturePanel(view, to: destinations)
                }
                print("UI check: \(theme.rawValue) / \(appearance.rawValue), five panel pages rendered with the session active")
            }
        }
    }

    private func checkInterface() async {
        if let theme = ProcessInfo.processInfo.environment["WICKWATCH_DOC_THEME"] {
            do { try await captureSessionPreview(themeName: theme) }
            catch { print("Session preview failed: \(error.localizedDescription)"); exit(1) }
            NSApp.terminate(nil)
            return
        }
        guard panel == nil else { print("UI check failed: controls visible on launch"); exit(1) }
        guard await checkDocking() else { print("UI check failed: outside-edge docking, reveal, restart or menu lifetime"); exit(1) }
        guard checkContextMenusAndIndicator() else {
            print("UI check failed: lamp/status context menus, ordinary click, live duration switch or unlimited marker"); exit(1)
        }
        model.toggleManualSession()
        guard model.active else { print("UI check failed: manual power assertion"); exit(1) }
        guard checkToolbar(), let window = panel, item.button?.image != nil, model.active else {
            print("UI check failed: live lantern size, toolbar placement, visibility, menu icon, reopen or session continuity")
            exit(1)
        }
        do { try await checkThemePages(in: window) }
        catch { print("UI check failed: \(error)"); exit(1) }
        form.page = .agents
        form.extra = "unsaved-ui-check"
        if let button = item.button, let itemWindow = button.window {
            let frame = itemWindow.convertToScreen(button.convert(button.bounds, to: nil))
            handleOutsideClick(at: CGPoint(x: frame.midX, y: frame.midY), in: window)
            guard panel === window else { print("UI check failed: early dismissal on status item"); exit(1) }
        }
        handleOutsideClick(at: .init(x: window.frame.midX, y: window.frame.minY - 5), in: window)
        guard panel == nil, outsideClickMonitor == nil, window.contentViewController == nil, model.active else {
            print("UI check failed: outside-click dismissal or cleanup"); exit(1)
        }
        togglePanel()
        guard let reopened = panel, reopened.isVisible, form.page == .agents, form.extra == "unsaved-ui-check" else {
            print("UI check failed: reopen with selected tab and draft"); exit(1)
        }
        let child = NSPanel(contentRect: .init(x: 0, y: 0, width: 80, height: 48), styleMask: .titled,
                            backing: .buffered, defer: false)
        reopened.addChildWindow(child, ordered: .above)
        child.makeKeyAndOrderFront(nil)
        guard panel === reopened, reopened.isVisible else { print("UI check failed: child interaction"); exit(1) }
        reopened.removeChildWindow(child)
        child.close()
        applicationDidResignActive(Notification(name: NSApplication.didResignActiveNotification, object: NSApp))
        guard panel == nil, !reopened.isVisible, outsideClickMonitor == nil, model.active else {
            print("UI check failed: application deactivation or session continuity"); exit(1)
        }
        model.cancel()
        guard !model.active else { print("UI check failed: assertion release"); exit(1) }
        // Screenshot runs exercise panel rendering. Run each countdown case separately so the
        // real desktop never sees a cancelled window immediately replaced by a fresh countdown.
        let environment = ProcessInfo.processInfo.environment
        let mode = environment["WICKWATCH_UI_COUNTDOWN_MODE"] ?? (environment["WICKWATCH_UI_SNAPSHOTS"] == nil ? "cancel" : "skip")
        switch mode {
        case "cancel":
            guard await DisconnectConfirmation.checkKeyboardCancellation(theme: general.theme) else {
                print("UI check failed: local keyboard did not cancel display countdown"); exit(1)
            }
        case "full":
            guard await DisconnectConfirmation.checkFullCountdown(theme: general.theme) else {
                print("UI check failed: display countdown did not finish in one stable window"); exit(1)
            }
        case "skip": break
        default:
            print("UI check failed: unknown countdown verification mode"); exit(1)
        }
        print("UI check: edge docking, native lamp/status context menus, live duration switch, menu countdown, unlimited marker, 4-button toolbar, 5 page shortcuts and renders, outside click, child interaction, deactivation, reopen with draft, assertion release: OK")
        NSApp.terminate(nil)
    }
}
