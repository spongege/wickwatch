import AppKit
import SwiftUI

@MainActor
final class LampPanel: NSPanel {
    let prefs: UserDefaults
    var onTap: (() -> Void)?
    private var downPoint = NSPoint.zero
    private var downOrigin = NSPoint.zero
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
        contentView = NSHostingView(rootView: DeskLamp(model: model))
        let area = NSScreen.main?.visibleFrame ?? .zero
        var origin = CGPoint(x: area.maxX - 110, y: area.minY + 26)
        if let coord = prefs.string(forKey: "origin") { origin = NSPointFromString(coord) }
        setFrameOrigin(origin)
        fitScreen()
    }
    func fitScreen() {
        let center = NSPoint(x: frame.midX, y: frame.midY)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? NSScreen.main else { return }
        let bounds = screen.visibleFrame
        setFrameOrigin(NSPoint(x: max(bounds.minX, min(frame.minX, bounds.maxX - frame.width)),
                               y: max(bounds.minY, min(frame.minY, bounds.maxY - frame.height))))
    }
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            downPoint = NSEvent.mouseLocation
            downOrigin = frame.origin
            dragged = false
        case .leftMouseDragged:
            let point = NSEvent.mouseLocation
            let dx = point.x - downPoint.x, dy = point.y - downPoint.y
            if hypot(dx, dy) >= 3 { dragged = true }
            if dragged { setFrameOrigin(NSPoint(x: downOrigin.x + dx, y: downOrigin.y + dy)) }
        case .leftMouseUp:
            if dragged { fitScreen(); prefs.set(NSStringFromPoint(frame.origin), forKey: "origin") }
            else { onTap?() }
        default: super.sendEvent(event)
        }
    }
}

struct DeskLamp: View {
    @ObservedObject var model: LampState
    var body: some View {
        Lantern(lit: model.active)
            .accessibilityElement().accessibilityLabel(Text("Wickwatch · " + model.headline))
            .help(tr("Click for controls. Drag to move.", "单击打开控制面板，拖动可移动。"))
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
        model.companionChanged = { [weak self] in self?.syncLantern() }
        model.appearanceChanged = { [weak self] in self?.syncStatus() }
        syncLantern()
        model.launch()
        if smoke {
            model.start(minutes: 1, delayed: false)
            showControls(fromLantern: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [self] in
                print("UI check: panel=\(panel.isVisible) lantern=\(lantern.isVisible) icon=\(item.button?.image != nil) awake=\(model.active)")
                let ok = panel.isVisible && lantern.isVisible && item.button?.image != nil && model.active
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
    func applicationDidChangeScreenParameters(_ notification: Notification) { lantern?.fitScreen() }
    func applicationWillTerminate(_ notification: Notification) { model.stop() }
    private func syncLantern() {
        if model.companion { lantern.orderFrontRegardless() } else { lantern.orderOut(nil) }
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

    private func showControls(fromLantern: Bool) {
        if panel.isVisible { panel.orderOut(nil); return }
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
