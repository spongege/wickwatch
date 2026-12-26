import AppKit
import SwiftUI

@MainActor
final class LampPanel: NSPanel {
    let prefs: UserDefaults
    var onTap: (() -> Void)?
    var openControls: (() -> Void)?
    private let toolbarPanel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                       backing: .buffered, defer: false)
    private var overLamp = false
    private var overToolbar = false
    private var hideTask: Task<Void, Never>?
    private var downPoint = NSPoint.zero
    private var downOrigin = NSPoint.zero
    private var pressed = false
    private var dragged = false

    init(model: LampState) {
        prefs = model.prefs
        super.init(contentRect: NSRect(x: 0, y: 0, width: 83, height: 83),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let lamp = HoverHostingView(rootView: DeskLamp(model: model) { [weak self] in self?.openControls?() })
        lamp.hoverChanged = { [weak self] inside in self?.setLampHover(inside) }
        contentView = lamp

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
        NotificationCenter.default.addObserver(self, selector: #selector(toolbarPlacementDidChange(_:)),
                                               name: .wickwatchToolbarMoved, object: prefs)
        let area = NSScreen.main?.visibleFrame ?? .zero
        var origin = CGPoint(x: area.maxX - 110, y: area.minY + 26)
        if let coord = prefs.string(forKey: "origin") { origin = NSPointFromString(coord) }
        setFrameOrigin(origin)
        fitScreen()
    }
    private var lampScreen: NSScreen? {
        let center = NSPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.first { $0.frame.contains(center) } ?? screen ?? NSScreen.main
    }
    var toolbarFrame: CGRect? { toolbarPanel.isVisible ? toolbarPanel.frame : nil }

    func setLampHover(_ inside: Bool) {
        overLamp = inside
        updateHover()
    }

    func fitScreen() {
        guard let bounds = lampScreen?.visibleFrame else { return }
        setFrameOrigin(NSPoint(x: max(bounds.minX, min(frame.minX, bounds.maxX - frame.width)),
                               y: max(bounds.minY, min(frame.minY, bounds.maxY - frame.height))))
        if toolbarPanel.isVisible { repositionToolbar() }
    }

    @objc private func toolbarPlacementDidChange(_ notification: Notification) {
        if toolbarPanel.isVisible { repositionToolbar() }
    }

    private func repositionToolbar() {
        guard let bounds = lampScreen?.visibleFrame else { return }
        let placement = ToolbarPlacement(rawValue: prefs.string(forKey: ToolbarPlacement.preference) ?? "") ?? .below
        toolbarPanel.setFrame(placement.frame(nextTo: frame, in: bounds), display: true)
    }

    private func updateHover() {
        hideTask?.cancel()
        if overLamp || overToolbar {
            guard isVisible, !pressed, !toolbarPanel.isVisible, NSEvent.pressedMouseButtons == 0 else { return }
            repositionToolbar()
            toolbarPanel.orderFrontRegardless()
        } else if toolbarPanel.isVisible {
            hideTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(180))
                if !Task.isCancelled { self?.dismissToolbar() }
            }
        }
    }

    func dismissToolbar() {
        hideTask?.cancel()
        overToolbar = false
        overLamp = false
        toolbarPanel.orderOut(nil)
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
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model: LampState
    let smoke: Bool
    private var item: NSStatusItem!
    private var lantern: LampPanel!
    private var hotCorners: HotCornerMonitor?
    private let panel = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .utilityWindow],
                                backing: .buffered, defer: false)
    var previewPath: String?
    private var shownState: Bool?

    init(model: LampState, smoke: Bool) { self.model = model; self.smoke = smoke }
    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        panel.title = "Wickwatch"
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.contentViewController = NSHostingController(rootView: ControlPanel(model: model))
        lantern = LampPanel(model: model)
        lantern.onTap = { [weak self] in self?.showControls(fromLantern: true) }
        lantern.openControls = { [weak self] in self?.showControls(fromLantern: true, toggle: false) }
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
        if smoke {
            let toolbarOK = checkToolbar()
            model.start(minutes: 1, delayed: false)
            lantern.openControls?()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [self] in
                print("UI check: panel=\(panel.isVisible) lantern=\(lantern.isVisible) icon=\(item.button?.image != nil) awake=\(model.active)")
                let ok = toolbarOK && panel.isVisible && lantern.isVisible && item.button?.image != nil && model.active
                var captured = true
                if let previewPath, let view = panel.contentView {
                    view.layoutSubtreeIfNeeded()
                    if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                        view.cacheDisplay(in: view.bounds, to: bitmap)
                        do { try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: previewPath)) }
                        catch { captured = false }
                    } else { captured = false }
                }
                model.cancel()
                print("Panel, desktop lantern, menu icon, power assertion: \(ok && !model.active ? "OK" : "FAILED")")
                if !ok || !captured || model.active { exit(1) }
                NSApp.terminate(nil)
            }
        }
    }
    private func checkToolbar() -> Bool {
        guard let bounds = lantern.screen?.visibleFrame else { return false }
        var ok = true
        for placement in ToolbarPlacement.allCases {
            model.prefs.set(placement.rawValue, forKey: ToolbarPlacement.preference)
            NotificationCenter.default.post(name: .wickwatchToolbarMoved, object: model.prefs)
            lantern.setLampHover(true)
            let expected = placement.frame(nextTo: lantern.frame, in: bounds)
            guard let actual = lantern.toolbarFrame, bounds.contains(actual),
                  abs(actual.minX - expected.minX) <= 1, abs(actual.minY - expected.minY) <= 1,
                  actual.size == expected.size else {
                print("Toolbar \(placement.rawValue): expected \(expected), actual \(String(describing: lantern.toolbarFrame))")
                ok = false
                continue
            }
        }
        model.companion = false
        ok = ok && lantern.toolbarFrame == nil && !lantern.isVisible
        model.companion = true
        lantern.setLampHover(true)
        lantern.openControls?()
        ok = ok && panel.isVisible && lantern.toolbarFrame == nil
        print("Lantern toolbar: three placements, screen bounds, hide lantern, open controls: \(ok ? "OK" : "FAILED")")
        return ok
    }
    func applicationDidChangeScreenParameters(_ notification: Notification) { lantern?.fitScreen() }
    func applicationWillTerminate(_ notification: Notification) { hotCorners?.stop(); model.stop() }
    private func syncLantern() {
        if model.companion { lantern.orderFrontRegardless() }
        else { lantern.dismissToolbar(); lantern.orderOut(nil) }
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
        lantern.dismissToolbar()
        if toggle && panel.isVisible { panel.orderOut(nil); return }
        let buttonWindow = item.button?.window
        let anchor = fromLantern ? lantern.frame : (buttonWindow?.frame ?? lantern.frame)
        let screen = NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main
        if let bounds = screen?.visibleFrame, let content = panel.contentViewController?.view {
            let size = panel.frameRect(forContentRect: .init(origin: .zero, size: content.fittingSize)).size
            let x = min(bounds.maxX - size.width, max(bounds.minX, anchor.midX - size.width / 2))
            let lower = anchor.minY - size.height - 5
            let y = lower >= bounds.minY ? lower : min(bounds.maxY - size.height, anchor.maxY + 5)
            panel.setFrame(.init(origin: .init(x: x, y: max(bounds.minY, y)), size: size), display: true)
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }
}
