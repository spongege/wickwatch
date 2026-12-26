import AppKit
import SwiftUI

enum ToolbarPlacement: String, CaseIterable {
    case below, left, right

    static let preference = "toolbarPlacement"
    // Three 30-point buttons, with 2 points between buttons and 5 points around them.
    var size: CGSize { self == .below ? CGSize(width: 104, height: 40) : CGSize(width: 40, height: 104) }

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
    static let wickwatchToolbarMoved = Notification.Name("WickwatchToolbarMoved")
}

struct ToolbarSettings: View {
    private let prefs: UserDefaults
    @AppStorage private var placement: ToolbarPlacement

    init(prefs: UserDefaults) {
        self.prefs = prefs
        _placement = AppStorage(wrappedValue: .below, ToolbarPlacement.preference, store: prefs)
    }

    var body: some View {
        Picker(tr("Lantern toolbar", "提灯操作栏位置"), selection: $placement) {
            ForEach(ToolbarPlacement.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .onChange(of: placement) {
            NotificationCenter.default.post(name: .wickwatchToolbarMoved, object: prefs)
        }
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
    let openPanel: () -> Void
    @AppStorage private var placement: ToolbarPlacement

    init(model: LampState, openPanel: @escaping () -> Void) {
        self.model = model
        self.openPanel = openPanel
        _placement = AppStorage(wrappedValue: .below, ToolbarPlacement.preference, store: model.prefs)
    }

    var body: some View {
        let layout = placement == .below ? AnyLayout(HStackLayout(spacing: 2)) : AnyLayout(VStackLayout(spacing: 2))
        layout {
            ToolbarAction("power", model.manual ? tr("End manual session", "结束手动守候") : tr("Start manual session", "开始手动守候"),
                   selected: model.manual, perform: model.toggleManualSession)
                .disabled(!model.manual && model.selectedMinutes == nil)
            ToolbarAction("terminal", model.mode == .off ? tr("Turn on agent watch", "开启 Agent 守候") : tr("Turn off agent watch", "关闭 Agent 守候"),
                   selected: model.mode != .off, perform: model.toggleAgentWatch)
            ToolbarAction("slider.horizontal.3", tr("Open controls", "打开控制面板"), perform: openPanel)
        }
        .padding(5)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5) }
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

    init(_ symbol: String, _ label: String, selected: Bool = false, perform: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.selected = selected
        self.perform = perform
    }

    var body: some View {
        Button(action: perform) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                .frame(width: 30, height: 30)
                .background(selected ? Color.accentColor.opacity(0.24) : Color.primary.opacity(hovered ? 0.10 : 0),
                            in: RoundedRectangle(cornerRadius: 7))
                .overlay(alignment: .bottom) {
                    if selected { Capsule().fill(.primary).frame(width: 8, height: 2).padding(.bottom, 3) }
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
