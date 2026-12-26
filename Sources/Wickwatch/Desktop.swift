import AppKit
import SwiftUI

@MainActor
final class LampPanel: NSPanel {
    let prefs: UserDefaults
    var onTap: (() -> Void)?
    var openControls: (() -> Void)?
    private let model: LampState
    private var toolbarPanel: NSPanel?
    private var overLamp = false
    private var overToolbar = false
    private var hideTask: Task<Void, Never>?
    private var downPoint = NSPoint.zero
    private var downOrigin = NSPoint.zero
    private var pressed = false
    private var dragged = false

    init(model: LampState) {
        self.model = model
        prefs = model.prefs
        let size = LanternSize.saved(in: model.prefs)
        super.init(contentRect: CGRect(origin: .zero, size: size.dimensions),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let lamp = HoverHostingView(rootView: DeskLamp(model: model) { [weak self] in self?.openControls?() })
        lamp.sizingOptions = []
        lamp.hoverChanged = { [weak self] inside in self?.setLampHover(inside) }
        contentView = lamp

        NotificationCenter.default.addObserver(self, selector: #selector(toolbarPlacementDidChange(_:)),
                                               name: .wickwatchToolbarMoved, object: prefs)
        NotificationCenter.default.addObserver(self, selector: #selector(lanternSizeDidChange),
                                               name: .wickwatchLanternResized, object: prefs)
        guard let main = NSScreen.main else { return }
        let mainBounds = main.visibleFrame
        var initial = CGRect(x: mainBounds.maxX - size.points - 27, y: mainBounds.minY + 26,
                             width: size.points, height: size.points)
        var target = main
        var migratedOrigin = false
        if let coord = prefs.string(forKey: "origin") {
            let saved = NSPointFromString(coord)
            if saved.x.isFinite && saved.y.isFinite {
                // Earlier versions saved the origin of an 83-point square without a size key.
                migratedOrigin = prefs.object(forKey: LanternSize.preference) == nil
                let previousSize = migratedOrigin ? LanternSize.original : size
                initial = CGRect(origin: saved, size: previousSize.dimensions)
                let center = CGPoint(x: initial.midX, y: initial.midY)
                target = NSScreen.screens.first { $0.frame.contains(center) } ?? main
            }
        }
        setFrame(size.frame(resizing: initial, in: target.visibleFrame), display: false)
        if migratedOrigin {
            prefs.set(NSStringFromPoint(frame.origin), forKey: "origin")
            prefs.set(size.rawValue, forKey: LanternSize.preference)
        }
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
        let buttons = HoverHostingView(rootView: LanternToolbar(model: model) { [weak self] in self?.openControls?() })
        buttons.sizingOptions = []
        buttons.hoverChanged = { [weak self] inside in
            self?.overToolbar = inside
            self?.updateHover()
        }
        toolbarPanel.contentView = buttons
        return toolbarPanel
    }

    private var lampScreen: NSScreen? {
        let center = NSPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.first { $0.frame.contains(center) } ?? screen ?? NSScreen.main
    }
    var toolbarFrame: CGRect? { toolbarPanel?.isVisible == true ? toolbarPanel?.frame : nil }

    func setLampHover(_ inside: Bool) {
        overLamp = inside
        updateHover()
    }

    func fitScreen() {
        guard let bounds = lampScreen?.visibleFrame else { return }
        setFrameOrigin(NSPoint(x: max(bounds.minX, min(frame.minX, bounds.maxX - frame.width)),
                               y: max(bounds.minY, min(frame.minY, bounds.maxY - frame.height))))
        if let toolbarPanel, toolbarPanel.isVisible { repositionToolbar(toolbarPanel) }
    }

    @objc private func lanternSizeDidChange() {
        guard let bounds = lampScreen?.visibleFrame else { return }
        let next = LanternSize.saved(in: prefs).frame(resizing: frame, in: bounds)
        let previousOrigin = frame.origin
        setFrame(next, display: true)
        if pressed {
            downOrigin.x += frame.minX - previousOrigin.x
            downOrigin.y += frame.minY - previousOrigin.y
        }
        prefs.set(NSStringFromPoint(frame.origin), forKey: "origin")
        if let toolbarPanel, toolbarPanel.isVisible { repositionToolbar(toolbarPanel) }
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
        if overLamp || overToolbar {
            guard isVisible, !pressed, toolbarPanel?.isVisible != true, NSEvent.pressedMouseButtons == 0 else { return }
            let panel = toolbarPanel ?? makeToolbar()
            toolbarPanel = panel
            repositionToolbar(panel)
            panel.orderFrontRegardless()
        } else if toolbarPanel?.isVisible == true {
            hideTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(180))
                if !Task.isCancelled { self?.dismissToolbar() }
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

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            pressed = true
            dismissToolbar()
            downPoint = NSEvent.mouseLocation
            downOrigin = frame.origin
            dragged = false
        case .leftMouseDragged:
            let point = NSEvent.mouseLocation
            let dx = point.x - downPoint.x, dy = point.y - downPoint.y
            if hypot(dx, dy) >= 3 { dragged = true }
            if dragged { setFrameOrigin(NSPoint(x: downOrigin.x + dx, y: downOrigin.y + dy)) }
        case .leftMouseUp:
            pressed = false
            if dragged {
                fitScreen()
                prefs.set(LanternSize.saved(in: prefs).rawValue, forKey: LanternSize.preference)
                prefs.set(NSStringFromPoint(frame.origin), forKey: "origin")
                overLamp = frame.contains(NSEvent.mouseLocation)
                updateHover()
            }
            else { onTap?() }
        default: super.sendEvent(event)
        }
    }
}

struct DeskLamp: View {
    @ObservedObject var model: LampState
    let openControls: () -> Void
    var body: some View {
        ZStack { Lantern(lit: model.active) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Wickwatch · " + model.headline))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { openControls() }
            .help(tr("Hover for quick actions. Click for controls. Drag to move.", "悬停显示快捷操作，单击打开控制面板，拖动可移动。"))
    }
}

@MainActor
func menuGlyph(lit: Bool) -> NSImage {
    let image = NSImage(size: .init(width: 20, height: 18), flipped: true) { _ in
        NSColor.black.setStroke()
        let path = NSBezierPath()
        path.lineWidth = 1.5
        path.lineCapStyle = .round
        path.move(to: .init(x: 6, y: 6))
        path.curve(to: .init(x: 14, y: 6), controlPoint1: .init(x: 7,y: -0.5), controlPoint2: .init(x: 13,y: -0.5))
        for y: CGFloat in [6, 15.8] {
            path.move(to: .init(x: 4.5, y: y)); path.line(to: .init(x: 15.5, y: y))
        }
        path.appendRoundedRect(.init(x: 6.3,y: 6.2,width: 7.4,height: 9), xRadius: 2, yRadius: 2)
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

    init(model: LampState, form: PanelInputs, bounds: CGRect) {
        self.form = form
        let style: NSWindow.StyleMask = [.titled, .closable, .utilityWindow]
        let available = NSWindow.contentRect(forFrameRect: bounds, styleMask: style)
        let size = CGSize(width: min(412, available.width), height: min(480, available.height))
        super.init(contentRect: CGRect(origin: .zero, size: size), styleMask: style, backing: .buffered, defer: false)
        title = "Wickwatch"
        isReleasedWhenClosed = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let controller = NSHostingController(rootView: ControlPanel(model: model, form: form))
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
    let smoke: Bool
    private var item: NSStatusItem!
    private var lantern: LampPanel?
    private var hotCorners: HotCornerMonitor?
    private var panel: ControlsWindow?
    private var outsideClickMonitor: Any?
    private lazy var form = PanelInputs(prefs: model.prefs)
    var previewPath: String?
    private var shownState: Bool?

    init(model: LampState, smoke: Bool) { self.model = model; self.smoke = smoke }
    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        model.companionChanged = { [weak self] in self?.syncLantern() }
        model.appearanceChanged = { [weak self] in self?.syncStatus() }
        syncLantern()
        hotCorners = HotCornerMonitor(prefs: model.prefs) { [weak self] action in
            guard let self else { return }
            switch action {
            case .none: break
            case .toggleManual: model.toggleManualSession()
            case .toggleAgents: model.toggleAgentWatch()
            case .showPanel: showControls(fromLantern: model.companion, toggle: false)
            }
        }
        hotCorners?.start()
        model.launch()
        if smoke { Task { @MainActor in await checkInterface() } }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showControls(fromLantern: false, toggle: false)
        return true
    }

    func applicationDidResignActive(_ notification: Notification) { panel?.close() }
    func applicationDidChangeScreenParameters(_ notification: Notification) { lantern?.fitScreen() }
    func applicationWillTerminate(_ notification: Notification) {
        panel?.close()
        hotCorners?.stop()
        lantern?.closeLantern()
        model.stop()
    }

    private func syncLantern() {
        if model.companion {
            if lantern == nil {
                let lamp = LampPanel(model: model)
                lamp.onTap = { [weak self] in self?.showControls(fromLantern: true) }
                lamp.openControls = { [weak self] in self?.showControls(fromLantern: true, toggle: false) }
                lantern = lamp
            }
            lantern?.orderFrontRegardless()
        } else {
            lantern?.closeLantern()
            lantern = nil
        }
    }

    private func syncStatus() {
        if shownState != model.active {
            shownState = model.active
            item.button?.image = menuGlyph(lit: model.active)
        }
        item.button?.toolTip = "Wickwatch · " + model.headline + "\n" + model.detail
        item.button?.setAccessibilityLabel("Wickwatch · " + model.headline)
    }

    @objc func togglePanel() { showControls(fromLantern: false) }

    private func showControls(fromLantern: Bool, toggle: Bool = true) {
        lantern?.dismissToolbar()
        if toggle, let panel, panel.isVisible { panel.close(); return }
        let anchor = (fromLantern ? lantern?.frame : item.button?.window?.frame) ?? lantern?.frame
        let screen = anchor.flatMap { rect in NSScreen.screens.first { $0.frame.intersects(rect) } } ?? NSScreen.main
        guard let bounds = screen?.visibleFrame else { return }
        let panel = self.panel ?? ControlsWindow(model: model, form: form, bounds: bounds)
        self.panel = panel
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
            // A nonactivating window (or the desktop) may receive a click without an app switch.
            // Global mouse monitors exclude our own events, so edits, menus and child popovers
            // keep normal AppKit tracking. No keyboard events or Accessibility permission needed.
            outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self, weak panel] event in
                guard let self, let panel, self.panel === panel else { return }
                self.handleOutsideClick(at: HotCornerMonitor.screenPoint(for: event), in: panel)
            }
        }
    }

    private func handleOutsideClick(at point: NSPoint, in panel: ControlsWindow) {
        // The menu bar host can forward a status-item click to this process. Let its button
        // finish toggling the existing panel instead of closing it early on mouse-down.
        if let button = item.button, let window = button.window,
           window.convertToScreen(button.convert(button.bounds, to: nil)).contains(point) { return }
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
    }

    private func checkToolbar() -> Bool {
        guard let lamp = lantern, let bounds = lamp.screen?.visibleFrame else { return false }
        guard lamp.frame.size == LanternSize.small.dimensions else { return false }
        lamp.setLampHover(true)
        for size in LanternSize.allCases {
            model.prefs.set(size.rawValue, forKey: LanternSize.preference)
            let expectedLamp = size.frame(resizing: lamp.frame, in: bounds)
            NotificationCenter.default.post(name: .wickwatchLanternResized, object: model.prefs)
            guard lamp.frame.size == size.dimensions, bounds.contains(lamp.frame),
                  abs(lamp.frame.midX - expectedLamp.midX) <= 1, abs(lamp.frame.midY - expectedLamp.midY) <= 1,
                  lamp.contentView?.bounds.size == size.dimensions, lamp.toolbarFrame != nil else {
                print("Lantern size \(size.rawValue): expected \(expectedLamp), actual \(lamp.frame)")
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

    private func checkInterface() async {
        guard panel == nil else { print("UI check failed: controls visible on launch"); exit(1) }
        model.toggleManualSession()
        guard model.active else { print("UI check failed: manual power assertion"); exit(1) }
        guard checkToolbar(), let window = panel, item.button?.image != nil, model.active else {
            print("UI check failed: live lantern size, toolbar placement, visibility, menu icon, reopen or session continuity")
            exit(1)
        }
        for page in [PanelPage.agents, .connect, .shortcuts, .session] {
            let digit = String(page.rawValue)
            guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                                               windowNumber: window.windowNumber, context: nil, characters: digit,
                                               charactersIgnoringModifiers: digit, isARepeat: false, keyCode: 0),
                  window.performKeyEquivalent(with: event), form.page == page else {
                print("UI check failed: Command-\(digit)")
                exit(1)
            }
            try? await Task.sleep(for: .milliseconds(180))
            guard let view = window.contentView, view.bounds.width > 0, view.bounds.height > 0 else {
                print("UI check failed: no content for \(page)")
                exit(1)
            }
            view.layoutSubtreeIfNeeded()
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                print("UI check failed: render \(page)")
                exit(1)
            }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            if page == .session, let previewPath {
                guard let png = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
                do { try png.write(to: URL(fileURLWithPath: previewPath)) }
                catch { print("UI check failed: \(error)"); exit(1) }
            }
        }
        form.page = .agents
        form.extra = "unsaved-ui-check"
        if let button = item.button, let itemWindow = button.window {
            let frame = itemWindow.convertToScreen(button.convert(button.bounds, to: nil))
            handleOutsideClick(at: CGPoint(x: frame.midX, y: frame.midY), in: window)
            guard panel === window else { print("UI check failed: early dismissal on status item"); exit(1) }
        }
        // Exercise the global mouse callback without posting a system-wide input event.
        handleOutsideClick(at: .init(x: window.frame.midX, y: window.frame.minY - 5), in: window)
        guard panel == nil, outsideClickMonitor == nil, window.contentViewController == nil, model.active else {
            print("UI check failed: outside-click dismissal or cleanup"); exit(1)
        }
        togglePanel()
        guard let reopened = panel, reopened.isVisible, form.page == .agents, form.extra == "unsaved-ui-check" else {
            print("UI check failed: reopen with selected tab and draft"); exit(1)
        }
        // Local window focus changes also happen while editing inside a popover.
        let child = NSPanel(contentRect: .init(x: 0, y: 0, width: 80, height: 48), styleMask: .titled,
                            backing: .buffered, defer: false)
        reopened.addChildWindow(child, ordered: .above)
        child.makeKeyAndOrderFront(nil)
        guard panel === reopened, reopened.isVisible else { print("UI check failed: child interaction"); exit(1) }
        reopened.removeChildWindow(child)
        child.close()
        // Self-deactivation can leave an accessory app in front with no key window.
        // Exercise the same delegate entry point that AppKit delivers on a real app switch.
        applicationDidResignActive(Notification(name: NSApplication.didResignActiveNotification, object: NSApp))
        guard panel == nil, !reopened.isVisible, outsideClickMonitor == nil, model.active else {
            print("UI check failed: application deactivation or session continuity"); exit(1)
        }
        model.cancel()
        guard !model.active else { print("UI check failed: assertion release"); exit(1) }
        print("UI check: four live lantern sizes, toolbar placement, hidden lantern recovery, four page shortcuts and renders, outside click, child interaction, deactivation callback, reopen with draft, assertion release: OK")
        NSApp.terminate(nil)
    }
}
