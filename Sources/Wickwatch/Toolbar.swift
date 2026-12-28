import AppKit
import SwiftUI

enum LanternSize: Int, CaseIterable {
    case compact = 40, small = 64, original = 83, large = 104

    static let preference = "lanternSize"
    static let opacityPreference = "lanternOpacity"
    static let minPoints: Int = 28
    static let maxPoints: Int = 120
    static let minOpacity: Double = 0.20
    static let maxOpacity: Double = 1.00

    var points: CGFloat { CGFloat(rawValue) }
    var dimensions: CGSize { CGSize(width: points, height: points) }

    static func saved(in prefs: UserDefaults) -> Self {
        guard let raw = prefs.object(forKey: preference) as? Int, let size = Self(rawValue: raw) else { return .compact }
        return size
    }

    static func savedPoints(in prefs: UserDefaults) -> CGFloat {
        guard let raw = prefs.object(forKey: preference) as? Int,
              (minPoints...maxPoints).contains(raw) else { return Self.compact.points }
        return CGFloat(raw)
    }

    static func savedOpacity(in prefs: UserDefaults) -> Double {
        guard let raw = prefs.object(forKey: opacityPreference) as? Double, raw.isFinite else { return 1.0 }
        return max(minOpacity, min(maxOpacity, raw))
    }

    var title: String {
        let name: String
        switch self {
        case .compact: name = tr("Compact", "紧凑")
        case .small: name = tr("Small", "小号")
        case .original: name = tr("Original", "原始")
        case .large: name = tr("Large", "大号")
        }
        return name + " · \(rawValue) pt"
    }

    var shortName: String {
        switch self {
        case .compact: return tr("Compact", "紧凑")
        case .small: return tr("Small", "小号")
        case .original: return tr("Medium", "标准")
        case .large: return tr("Large", "大号")
        }
    }

    static func frame(points: CGFloat, resizing previous: CGRect, in visible: CGRect) -> CGRect {
        // Keep a docked edge when shrinking as well as growing. In the interior, keep the center.
        func origin(minimum: CGFloat, maximum: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
            if minimum <= lower { return lower }
            if maximum >= upper { return max(lower, upper - points) }
            return max(lower, min((minimum + maximum - points) / 2, upper - points))
        }
        return CGRect(x: origin(minimum: previous.minX, maximum: previous.maxX, lower: visible.minX, upper: visible.maxX),
                      y: origin(minimum: previous.minY, maximum: previous.maxY, lower: visible.minY, upper: visible.maxY),
                      width: points, height: points)
    }

    func frame(resizing previous: CGRect, in visible: CGRect) -> CGRect {
        Self.frame(points: points, resizing: previous, in: visible)
    }
}

enum LanternDockEdge: String {
    case left, right

    static let enabledKey = "lanternDocking"
    static let edgeKey = "lanternDockEdge"
    static let tabWidth: CGFloat = 14

    func origin(for lamp: CGRect, in visible: CGRect) -> CGPoint {
        CGPoint(x: self == .left ? visible.minX : visible.maxX - lamp.width,
                y: max(visible.minY, min(lamp.minY, visible.maxY - lamp.height)))
    }

    // Restore a previously docked lamp against today's display edge. Only new drags
    // must already be close to the edge; an existing right edge moves when width changes.
    func restoredFrame(for anchor: CGRect, display: CGRect, visible: CGRect, otherDisplays: [CGRect]) -> CGRect? {
        let candidate = CGRect(origin: origin(for: anchor, in: visible), size: anchor.size)
        guard Self.snapped(frame: candidate, display: display, visible: visible, otherDisplays: otherDisplays) == self
        else { return nil }
        return candidate
    }

    static func snapped(frame: CGRect, display: CGRect, visible: CGRect, otherDisplays: [CGRect]) -> Self? {
        // Use the physical display edge for adjacency, even if the macOS Dock insets visibleFrame.
        let left = abs(frame.minX - visible.minX), right = abs(frame.maxX - visible.maxX)
        guard min(left, right) <= 12 else { return nil }
        let edge: Self = left <= right ? .left : .right
        let outside = CGRect(x: edge == .left ? display.minX - 1 : display.maxX,
                             y: frame.minY, width: 1, height: frame.height)
        // Touching at a corner is fine. Do not dock on a span that leads to another screen.
        guard !otherDisplays.contains(where: { !$0.intersection(outside).isEmpty }) else { return nil }
        return edge
    }
}

enum ToolbarPlacement: String, CaseIterable {
    case below, left, right

    static let preference = "toolbarPlacement"
    // Four 30-point buttons, with 2 points between buttons and 5 points around them.
    var size: CGSize { self == .below ? CGSize(width: 136, height: 40) : CGSize(width: 40, height: 136) }

    func frame(nextTo lamp: CGRect, in visible: CGRect) -> CGRect {
        var x = lamp.midX - size.width / 2
        var y = lamp.midY - size.height / 2
        switch self {
        case .below:
            y = lamp.minY - size.height >= visible.minY ? lamp.minY - size.height : lamp.maxY
        case .left:
            x = lamp.minX - size.width >= visible.minX ? lamp.minX - size.width : lamp.maxX
        case .right:
            x = lamp.maxX + size.width <= visible.maxX ? lamp.maxX : lamp.minX - size.width
        }
        x = max(visible.minX, min(x, visible.maxX - size.width))
        y = max(visible.minY, min(y, visible.maxY - size.height))
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    var title: String {
        switch self {
        case .below: return tr("Below", "下方")
        case .left: return tr("Left", "左侧")
        case .right: return tr("Right", "右侧")
        }
    }
}

extension Notification.Name {
    static let wickwatchDockingChanged = Notification.Name("WickwatchDockingChanged")
    static let wickwatchLanternResized = Notification.Name("WickwatchLanternResized")
    static let wickwatchLanternOpacityChanged = Notification.Name("WickwatchLanternOpacityChanged")
    static let wickwatchToolbarMoved = Notification.Name("WickwatchToolbarMoved")
}

struct ToolbarSettings: View {
    @Environment(\.panelPalette) private var palette
    private let prefs: UserDefaults
    @ObservedObject var model: LampState
    @AppStorage private var placement: ToolbarPlacement
    @AppStorage private var docking: Bool
    @ViewState private var sizePoints: Double
    @ViewState private var opacity: Double

    init(prefs: UserDefaults, model: LampState) {
        self.prefs = prefs
        self.model = model
        _docking = AppStorage(wrappedValue: false, LanternDockEdge.enabledKey, store: prefs)
        _placement = AppStorage(wrappedValue: .below, ToolbarPlacement.preference, store: prefs)
        _sizePoints = ViewState(initialValue: Double(LanternSize.savedPoints(in: prefs)))
        _opacity = ViewState(initialValue: LanternSize.savedOpacity(in: prefs))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tr("Desktop lantern size", "桌面提灯大小")).font(.headline)
                Spacer()
                Text("\(Int(sizePoints.rounded())) pt")
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 5) {
                ForEach(LanternSize.allCases, id: \.self) { preset in
                    let selected = Int(sizePoints.rounded()) == preset.rawValue
                    Button {
                        applySize(Double(preset.rawValue))
                    } label: {
                        Text("\(preset.shortName) \(preset.rawValue)")
                            .font(.system(size: 11, weight: selected ? .semibold : .regular))
                            .monospacedDigit()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .foregroundStyle(selected && palette.theme != .classic ? palette.accent : Color.primary)
                            .background(selected ? (palette.theme == .classic ? Color.primary.opacity(0.14) : palette.selection)
                                                 : Color.primary.opacity(0.05),
                                        in: RoundedRectangle(cornerRadius: palette.controlRadius))
                            .overlay {
                                RoundedRectangle(cornerRadius: palette.controlRadius)
                                    .strokeBorder(selected && palette.theme != .classic ? palette.accent : palette.border,
                                                  lineWidth: 0.6)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Slider(
                value: Binding(get: { sizePoints }, set: { applySize($0) }),
                in: Double(LanternSize.minPoints)...Double(LanternSize.maxPoints),
                step: 1
            )

            HStack {
                Text(tr("Desktop lantern opacity", "桌面提灯透明度"))
                Spacer()
                Text("\(Int((opacity * 100).rounded()))%")
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: Binding(get: { opacity }, set: { applyOpacity($0) }),
                in: LanternSize.minOpacity...LanternSize.maxOpacity,
                step: 0.05
            )
        }
        Divider()
        Toggle(tr("Tuck the lantern at screen edges", "将提灯收在屏幕边缘"), isOn: $docking)
            .onChange(of: docking) {
                NotificationCenter.default.post(name: .wickwatchDockingChanged, object: prefs)
            }
            .help(tr("Drag to an outer left or right edge. Hover over the tab to reveal the lantern.",
                     "拖到屏幕最外侧的左边或右边，悬停在边缘标签上即可展开提灯。"))
        Toggle(tr("Show remaining time in menu bar", "在菜单栏显示倒计时"), isOn: $model.showMenuCountdown)
            .help(tr("Shows compact minutes beside the menu bar icon during timed sessions. Unlimited sessions always show ♾️.",
                     "限时守候期间在菜单栏图标旁显示精简剩余时间。不限时守候始终显示 ♾️。"))
        Divider()
        Picker(tr("Lantern toolbar", "提灯操作栏位置"), selection: $placement) {
            ForEach(ToolbarPlacement.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .onChange(of: placement) {
            NotificationCenter.default.post(name: .wickwatchToolbarMoved, object: prefs)
        }
    }

    private func applySize(_ value: Double) {
        let clamped = max(LanternSize.minPoints, min(LanternSize.maxPoints, Int(value.rounded())))
        sizePoints = Double(clamped)
        prefs.set(clamped, forKey: LanternSize.preference)
        NotificationCenter.default.post(name: .wickwatchLanternResized, object: prefs)
    }

    private func applyOpacity(_ value: Double) {
        let clamped = max(LanternSize.minOpacity, min(LanternSize.maxOpacity, value))
        opacity = clamped
        prefs.set(clamped, forKey: LanternSize.opacityPreference)
        NotificationCenter.default.post(name: .wickwatchLanternOpacityChanged, object: prefs)
    }
}

extension LampState {
    func toggleAgentWatch() {
        if mode == .off {
            let previous = prefs.string(forKey: "lastWatchMode")
            mode = previous == WatchMode.presence.rawValue ? .presence : .activity
        } else {
            mode = .off
        }
    }
}

struct LanternToolbar: View {
    @ObservedObject var model: LampState
    @ObservedObject var displayControl: DisplayController
    let theme: WickwatchTheme
    let openPanel: () -> Void
    @Environment(\.colorScheme) private var scheme
    @AppStorage private var placement: ToolbarPlacement

    init(model: LampState, displayControl: DisplayController, theme: WickwatchTheme, openPanel: @escaping () -> Void) {
        self.model = model
        self.displayControl = displayControl
        self.theme = theme
        self.openPanel = openPanel
        _placement = AppStorage(wrappedValue: .below, ToolbarPlacement.preference, store: model.prefs)
    }

    var body: some View {
        let palette = PanelPalette(theme: theme, scheme: scheme)
        let shape = RoundedRectangle(cornerRadius: theme == .classic ? 12 : palette.cardRadius)
        let layout = placement == .below ? AnyLayout(HStackLayout(spacing: 2)) : AnyLayout(VStackLayout(spacing: 2))
        layout {
            ToolbarAction("power", model.manual ? tr("End manual session", "结束手动守候") : tr("Start manual session", "开始手动守候"),
                   selected: model.manual, perform: model.toggleManualSession)
                .disabled(!model.manual && model.selectedMinutes == nil)
            ToolbarAction(displayControl.hasDisconnectedDisplays ? "eye" : "eye.slash",
                   displayControl.hasDisconnectedDisplays
                       ? tr("Restore physical display", "恢复物理显示器")
                       : tr("Disconnect physical display", "断开物理屏"),
                   selected: displayControl.hasDisconnectedDisplays,
                   perform: displayControl.togglePrivacyBlackout)
                .disabled(!displayControl.hasDisconnectedDisplays && (!displayControl.supportsPhysicalDisconnect || !displayControl.supportsVirtualDisplay))
            ToolbarAction("terminal", model.mode == .off ? tr("Turn on agent watch", "开启 Agent 守候") : tr("Turn off agent watch", "关闭 Agent 守候"),
                   selected: model.mode != .off, perform: model.toggleAgentWatch)
            ToolbarAction("slider.horizontal.3", tr("Open controls", "打开控制面板"), perform: openPanel)
        }
        .padding(5)
        .environment(\.panelPalette, palette)
        .background {
            if theme == .classic { shape.fill(.regularMaterial) } else { shape.fill(palette.chrome) }
        }
        .overlay { shape.strokeBorder(theme == .classic ? Color(nsColor: .separatorColor) : palette.border, lineWidth: 0.75) }
        .accessibilityElement(children: .contain)
    }
}

private struct ToolbarAction: View {
    let symbol: String
    let label: String
    let selected: Bool
    let perform: () -> Void
    @ViewState private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.panelPalette) private var palette

    init(_ symbol: String, _ label: String, selected: Bool = false, perform: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.selected = selected
        self.perform = perform
    }

    var body: some View {
        let ink = palette.theme == .classic ? Color.primary : palette.accent
        let selection = palette.theme == .classic ? Color.accentColor.opacity(0.24) : palette.selection
        Button(action: perform) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                .foregroundStyle(ink)
                .frame(width: 30, height: 30)
                .background(selected ? selection : ink.opacity(hovered ? 0.10 : 0),
                            in: RoundedRectangle(cornerRadius: palette.theme == .classic ? 7 : palette.controlRadius))
                .overlay(alignment: .bottom) {
                    if selected { Capsule().fill(ink).frame(width: 8, height: 2).padding(.bottom, 3) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// Active tracking also works while another application is in front. Both windows
// report enter/exit so moving directly from the lantern to a button keeps it open.
final class HoverHostingView<Content: View>: NSHostingView<Content> {
    var hoverChanged: ((Bool) -> Void)?
    private var hoverArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard hoverArea == nil else { return }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseEnteredAndExited],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        if event.trackingArea === hoverArea { hoverChanged?(true) }
    }
    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if event.trackingArea === hoverArea { hoverChanged?(false) }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
