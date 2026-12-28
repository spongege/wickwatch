import AppKit
import Observation
import SwiftUI

// Use the State property wrapper on SDKs whose standalone CLT omits the State macro plugin.
typealias ViewState<Value> = SwiftUI.State<Value>

enum PanelPage: Int, CaseIterable {
    case session = 1, display, agents, connect, shortcuts

    var title: String {
        switch self {
        case .session: return tr("Session", "守候")
        case .display: return tr("Display", "屏幕")
        case .agents: return tr("Smart", "智能")
        case .connect: return tr("Connect", "连接")
        case .shortcuts: return tr("Settings", "设置")
        }
    }

    func symbol(for theme: WickwatchTheme) -> String {
        switch (self, theme) {
        case (.session, .onePiece): return "safari"
        case (.agents, .onePiece): return "binoculars"
        case (.connect, .onePiece): return "antenna.radiowaves.left.and.right"
        case (.session, .naruto): return "leaf"
        case (.agents, .naruto): return "scope"
        case (.connect, .naruto): return "dot.radiowaves.left.and.right"
        case (.session, .titan): return "shield.lefthalf.filled"
        case (.agents, .titan): return "binoculars"
        case (.connect, .titan): return "antenna.radiowaves.left.and.right"
        default: break
        }
        switch self {
        case .session: return "flame"
        case .display: return "display"
        case .agents: return "cpu"
        case .connect: return "network"
        case .shortcuts: return "slider.horizontal.3"
        }
    }
}

@Observable final class PanelInputs {
    var page: PanelPage = .session {
        didSet { if page != .session { sessionDestination = nil } }
    }
    var sessionDestination: SessionDestination?

    func openSession(_ destination: SessionDestination) {
        page = .session
        sessionDestination = destination
    }

    var extra: String
    var host: String
    var sharingAddresses = SharingAddresses()
    var qr = false
    var copied = false

    init(prefs: UserDefaults = .standard) {
        extra = prefs.string(forKey: "extra") ?? ""
        host = prefs.string(forKey: "lastHost") ?? ""
    }
}

struct PanelCard<Content: View>: View {
    @Environment(\.panelPalette) private var palette
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: palette.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(13)
            .background(palette.card, in: shape)
            .overlay {
                shape.strokeBorder(palette.border.opacity(0.85), lineWidth: 0.7)
            }
            .overlay(alignment: .topTrailing) {
                if palette.theme != .classic {
                    CardCornerMark(theme: palette.theme)
                        .stroke(palette.motif, style: StrokeStyle(lineWidth: 1, lineCap: .square))
                        .frame(width: 14, height: 8)
                        .padding(5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

struct ControlPanel: View {
    let model: LampState
    let displayControl: DisplayController
    let webRemote: WebRemoteController
    @Bindable var form: PanelInputs
    let globalShortcuts: GlobalShortcuts
    @ObservedObject var general: GeneralSettingsModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = PanelPalette(theme: general.theme, scheme: colorScheme)
        VStack(spacing: 0) {
            PanelStatus(model: model, displayControl: displayControl, form: form)
            HStack(spacing: 3) {
                ForEach(PanelPage.allCases, id: \.self) { page in
                    let selected = page == form.page
                    Button { form.page = page } label: {
                        HStack(spacing: 4) {
                            Image(systemName: page.symbol(for: general.theme))
                                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                            Text(page.title)
                                .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                                .lineLimit(1)
                        }
                        .fixedSize()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .foregroundStyle(selected ? (general.theme == .classic ? Color.primary : palette.accent) : Color.secondary)
                        .background(selected ? palette.selection : .clear,
                                    in: RoundedRectangle(cornerRadius: palette.controlRadius))
                        .overlay {
                            if selected {
                                RoundedRectangle(cornerRadius: palette.controlRadius)
                                    .strokeBorder(palette.border, lineWidth: 0.7)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .help("\(page.title) (⌘\(page.rawValue))")
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: form.page)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(palette.chrome)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch form.page {
                    case .session:
                        SessionControls(model: model, form: form)
                    case .display:
                        DisplayControls(displayControl: displayControl)
                    case .agents:
                        AgentControls(model: model, form: form)
                        SmartTriggerControls(triggers: model.triggers)
                    case .connect:
                        ConnectView(form: form, prefs: model.prefs, webRemote: webRemote)
                    case .shortcuts:
                        ThemeChooser(selection: $general.theme)
                        PanelCard { ToolbarSettings(prefs: model.prefs, model: model) }
                        PanelCard { GlobalShortcutSettings(shortcuts: globalShortcuts) }
                        PanelCard { HotCornerSettings(prefs: model.prefs) }
                        GeneralSettings(model: general)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }.id(form.page).id(form.sessionDestination)
            Divider()
            PanelFooter(model: model, displayControl: displayControl)
                .background(palette.chrome)
        }
        .environment(\.panelPalette, palette)
        .environment(\.locale, general.launchLanguage.locale)
        .background(palette.paper)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.12 : 0.45), lineWidth: 0.8)
        }
        .tint(palette.accent)
    }
}

private struct PanelStatus: View {
    @ObservedObject var model: LampState
    @ObservedObject var displayControl: DisplayController
    let form: PanelInputs
    @Environment(\.locale) private var locale
    @ViewState private var telemetry = SystemTelemetry.current()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.panelPalette) private var palette

    private var gradientColors: [Color] {
        if palette.theme != .classic { return [palette.headerStart, palette.headerEnd] }
        if displayControl.hasDisconnectedDisplays {
            return [Color(red: 0.08, green: 0.10, blue: 0.21), Color(red: 0.16, green: 0.20, blue: 0.38)]
        }
        switch model.hold {
        case .manual:
            return [Color(red: 0.08, green: 0.15, blue: 0.18), Color(red: 0.21, green: 0.17, blue: 0.11)]
        case .agents, .grace, .trigger:
            return [Color(red: 0.06, green: 0.15, blue: 0.17), Color(red: 0.10, green: 0.27, blue: 0.26)]
        case .none:
            return [Color(red: 0.07, green: 0.14, blue: 0.17), Color(red: 0.12, green: 0.24, blue: 0.25)]
        }
    }

    private var badgeText: String {
        if displayControl.hasDisconnectedDisplays { return tr("PRIVACY", "隐私熄屏") }
        switch model.hold {
        case .manual: return model.end == .distantFuture ? tr("INFINITY", "不限时") : tr("ACTIVE", "守候中")
        case .agents: return tr("AGENT", "AGENT")
        case .grace: return tr("GRACE", "收尾中")
        case .trigger: return tr("AUTO", "智能触发")
        case .none: return model.waiting ? tr("ARMED", "待机中") : tr("RESTING", "休息中")
        }
    }

    private var indicatorColor: Color {
        if displayControl.hasDisconnectedDisplays { return Color(red: 0.54, green: 0.68, blue: 1.0) }
        switch model.hold {
        case .manual: return Color(red: 1.0, green: 0.77, blue: 0.38)
        case .agents, .grace, .trigger: return Color(red: 0.38, green: 0.89, blue: 0.76)
        case .none: return .white.opacity(0.48)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Circle().fill(indicatorColor).frame(width: 6.5, height: 6.5)
                        Text(verbatim: "WICKWATCH")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .tracking(1.6)
                            .foregroundStyle(.white.opacity(0.78))
                        Text(badgeText)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(indicatorColor.opacity(0.16), in: Capsule())
                            .foregroundStyle(.white)
                    }
                    Button { form.openSession(.reasons) } label: {
                        HStack(spacing: 6) {
                            Text(model.active ? (model.scene?.statusTitle ?? model.headline) : model.headline)
                                .font(.system(size: 21, weight: .semibold, design: palette.titleDesign))
                            Image(systemName: "info.circle").font(.caption)
                        }
                    }
                    .buttonStyle(.plain)
                    .help(SessionDestination.reasons.title)
                    .accessibilityHint(SessionDestination.reasons.title)
                    HStack(spacing: 5) {
                        if model.active, let end = model.end, end != .distantFuture {
                            TimelineView(.periodic(from: end.addingTimeInterval(-ceil(end.timeIntervalSinceNow / 60) * 60), by: 60)) { tick in
                                let minutes = max(0, Int(ceil(end.timeIntervalSince(tick.date) / 60)))
                                Text(tr("\(minutes) min left", "剩余 \(minutes) 分钟")).monospacedDigit().fontWeight(.medium)
                            }
                            Text(verbatim: "·").accessibilityHidden(true)
                        }
                        Text(statusDetail).lineLimit(1).truncationMode(.tail).help(statusDetail)
                    }
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.88))

                    if model.scene != nil, model.active {
                        Text(model.sceneEffects).font(.caption).foregroundStyle(.white.opacity(0.88))
                    }

                    // Compact live hardware telemetry strip (sampled only while panel is visible)
                    HStack(spacing: 8) {
                        if let pct = telemetry.batteryPercent {
                            Label("\(pct)%", systemImage: telemetry.isOnAC ? "bolt.fill" : "battery.75")
                                .monospacedDigit()
                        } else {
                            Label(tr("AC", "外接电源"), systemImage: "bolt.fill")
                        }
                        Label(telemetry.thermalLabel, systemImage: telemetry.isHot ? "flame.fill" : "thermometer.medium")
                            .foregroundStyle(telemetry.isHot ? Color(red: 1, green: 0.64, blue: 0.44) : .white.opacity(0.70))
                        let activeCount = displayControl.displays.filter(\.isActive).count
                        Label(displayControl.hasDisconnectedDisplays
                              ? tr("Virtual", "虚拟屏")
                              : tr("\(activeCount) disp", "\(activeCount) 屏"),
                              systemImage: displayControl.hasDisconnectedDisplays ? "eye.slash" : "display")
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.70))
                    .padding(.top, 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Lantern(lit: model.active, privacy: displayControl.hasDisconnectedDisplays, theme: palette.theme)
                    .frame(width: 74, height: 74)
            }
            .foregroundStyle(.white)
            .padding(.leading, 18).padding(.trailing, 12)
            .padding(.vertical, 12)

            // Subtle remaining-time progress bar for timed manual sessions
            if model.active, let started = model.manualStarted, let end = model.end, end != .distantFuture {
                TimelineView(.periodic(from: Date(), by: 30)) { tick in
                    let total = max(1, end.timeIntervalSince(started))
                    let remaining = max(0, min(total, end.timeIntervalSince(tick.date)))
                    let fraction = CGFloat(remaining / total)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(.white.opacity(0.10))
                            Rectangle()
                                .fill(LinearGradient(colors: [indicatorColor.opacity(0.75), indicatorColor],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: geo.size.width * fraction)
                        }
                    }
                    .frame(height: 2.5)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                if palette.theme != .classic { HeaderIllustration(theme: palette.theme) }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: model.hold)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: displayControl.hasDisconnectedDisplays)
        .onAppear {
            telemetry = SystemTelemetry.current()
            displayControl.refreshDisplays()
        }
    }

    private var statusDetail: String {
        if model.active, let end = model.end, end != .distantFuture {
            return tr("Until ", "守候至 ") + sessionDateLabel(end, locale: locale)
        }
        if model.hold == .none, !model.waiting, model.error.isEmpty, let until = model.automaticPausedUntil {
            return tr("Auto watch paused until ", "自动守候暂停至 ") + sessionDateLabel(until, locale: locale)
        }
        return model.detail
    }
}

private struct AlignedToggleRow: View {
    let title: String
    let systemImage: String
    @Binding var isOn: Bool
    var disabled: Bool = false

    var body: some View {
        HStack {
            Label(title, systemImage: systemImage)
            Spacer()
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(disabled)
        }
        .opacity(disabled ? 0.55 : 1)
    }
}

private struct SessionControls: View {
    @ObservedObject var model: LampState
    let form: PanelInputs
    @ViewState private var commandCopied = false
    @ViewState private var showAssertions = false
    @ViewState private var assertions = [PowerAssertionEntry]()
    @Environment(\.panelPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let destination = form.sessionDestination {
            SessionOptionsDetail(model: model, form: form, destination: destination)
        } else {
            controls
        }
    }

    @ViewBuilder private var controls: some View {
        let accent = palette.accent
        PanelCard {
            HStack {
                Text(tr("Session duration", "守候时长")).font(.headline)
                Spacer()
                if model.manual {
                    Text(tr("Tap to switch live", "点选即时切换"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(accent.opacity(0.14), in: Capsule())
                }
            }

            // 5-chip interactive duration bar — remains fully interactive while lit!
            HStack(spacing: 5) {
                ForEach(SessionLength.allCases, id: \.self) { option in
                    let selected = model.marksDurationPreset(option)
                    Button {
                        model.selectDuration(option)
                    } label: {
                        Text(option.shortTitle)
                            .font(.system(size: 12, weight: selected ? .semibold : .medium,
                                          design: option == .unlimited ? .default : .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .foregroundStyle(selected ? palette.onAccent : Color.primary)
                            .background(selected ? accent : Color.primary.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: palette.controlRadius))
                            .overlay {
                                RoundedRectangle(cornerRadius: palette.controlRadius)
                                    .strokeBorder(selected ? accent : palette.border.opacity(0.7),
                                                  lineWidth: selected ? 1 : 0.5)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.menuTitle)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: model.sessionLength)

            if model.sessionLength == .custom {
                HStack(spacing: 8) {
                    Text(tr("Minutes", "分钟"))
                    Spacer()
                    TextField(tr("Minutes", "分钟"), value: $model.customMinutes, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 64)
                        .onSubmit { model.applyCustomMinutes(model.customMinutes) }
                    Stepper(tr("Adjust minutes", "调整分钟数"), value: Binding(
                        get: { model.customMinutes },
                        set: { value in
                            model.customMinutes = value
                            if model.manual { model.applyCustomMinutes(value) }
                        }
                    ), in: 1...720).labelsHidden()
                    if model.manual {
                        Button(tr("Apply", "应用")) {
                            model.applyCustomMinutes(model.customMinutes)
                        }
                        .controlSize(.small)
                        .disabled(model.selectedMinutes == nil)
                    }
                }
                if model.selectedMinutes == nil {
                    Text(tr("Enter 1–720 minutes.", "请输入 1–720 分钟。")).font(.caption).foregroundStyle(palette.caution)
                }
            }

            Divider()
            Button { form.openSession(.deadline) } label: {
                Label(SessionDestination.deadline.title, systemImage: "clock")
            }
            .buttonStyle(.link)
            AlignedToggleRow(title: model.scene == nil ? tr("Keep the display on", "保持屏幕常亮")
                             : tr("Keep display on by default", "平时保持屏幕常亮"),
                             systemImage: "display", isOn: $model.keepDisplay)
            AlignedToggleRow(title: tr("Start when idle", "空闲后再开始"),
                             systemImage: "hourglass", isOn: $model.startWhenIdle, disabled: model.manual)
            if model.startWhenIdle {
                Picker(tr("Time without input", "连续无输入时长"), selection: $model.idleMinutes) {
                    ForEach(LampState.idleChoices, id: \.self) { value in Text(tr("\(value) min", "\(value) 分钟")).tag(value) }
                }.pickerStyle(.menu).disabled(model.manual)
            }
        }

        HStack(spacing: 6) {
            Button(action: model.toggleManualSession) {
                Label(model.manual ? tr("End manual session", "结束手动守候") :
                        (model.startWhenIdle ? tr("Arm session", "等待空闲") : tr("Light the lantern", "点亮守候灯")),
                      systemImage: model.manual ? "stop.fill" : "flame.fill")
                    .frame(maxWidth: .infinity)
            }
            .modifier(PanelActionStyle(palette: palette))
            .disabled(!model.manual && model.selectedMinutes == nil)

            if model.canExtend {
                Button(tr("+15m", "+15分")) { model.extend(by: 15) }
                    .accessibilityLabel(tr("Extend session by 15 minutes", "守候延长 15 分钟"))
                Button(tr("+30m", "+30分")) { model.extend(by: 30) }
                    .accessibilityLabel(tr("Extend session by 30 minutes", "守候延长 30 分钟"))
            }
        }.controlSize(.large)

        if model.manual {
            Button { form.openSession(.reasons) } label: {
                Label(model.afterManualSummary, systemImage: "info.circle")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(.plain)
            .help(SessionDestination.reasons.title)
        }

        SessionOptionsView(model: model, form: form)

        // CLI copy + Today / Last Watch summary
        HStack {
            Menu {
                Button(tr("Run a command", "随命令守候")) { copyExample("--run swift test") }
                Button(tr("Watch an existing process", "守候已有进程")) { copyExample("--wait-pid 12345") }
                Button(tr("Keep awake for 30 minutes", "守候 30 分钟")) { copyExample("--for 30m") }
                Divider()
                Button(tr("Restore physical displays (SSH recovery)", "恢复物理显示器（SSH 应急）")) { copyExample("--restore-displays") }
            } label: {
                Label(commandCopied ? tr("Command copied", "已复制命令") : tr("Copy CLI", "复制命令行"),
                      systemImage: commandCopied ? "checkmark" : "terminal")
            } primaryAction: {
                copyExample("--run swift test")
            }.menuStyle(.borderlessButton).fixedSize()

            Spacer()

            if model.dailyStats.sessionCount > 0 {
                let mins = max(1, model.dailyStats.totalMinutes)
                Label(tr("Today · \(mins)m (\(model.dailyStats.sessionCount))",
                         "今日 · \(mins) 分钟（\(model.dailyStats.sessionCount) 次）"),
                      systemImage: "chart.bar.fill")
                    .foregroundStyle(.secondary)
            } else if let previous = model.lastSession {
                let minutes = max(1, Int(ceil(previous / 60)))
                Label(tr("Last watch · \(minutes) min", "上次守候 · \(minutes) 分钟"), systemImage: "clock.arrow.circlepath")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .padding(.horizontal, 3)
        .task(id: commandCopied) {
            guard commandCopied else { return }
            do { try await Task.sleep(for: .seconds(2)); commandCopied = false } catch { }
        }

        // On-demand System Wake Assertion Inspector (zero background polling!)
        PanelCard {
            HStack {
                Button {
                    showAssertions.toggle()
                    if showAssertions { assertions = PowerAssertionEntry.activeAssertions() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showAssertions ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Label(tr("System sleep blockers", "系统唤醒审计"), systemImage: "shield.lefthalf.filled")
                            .font(.subheadline.weight(.medium))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
                if showAssertions {
                    Button {
                        assertions = PowerAssertionEntry.activeAssertions()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.borderless)
                    .help(tr("Refresh active power assertions", "刷新当前系统唤醒请求"))
                }
            }
            if showAssertions {
                if assertions.isEmpty {
                    Text(tr("No active sleep blockers reported by macOS.", "当前无活跃的系统防休眠请求。"))
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(assertions.prefix(8)) { entry in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(entry.isWickwatch ? accent : palette.caution.opacity(0.85))
                                    .frame(width: 6, height: 6)
                                Text(entry.processName)
                                    .font(.caption.weight(entry.isWickwatch ? .semibold : .regular))
                                    .lineLimit(1)
                                Spacer()
                                Text(entry.shortType)
                                    .font(.system(size: 10, weight: .medium))
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.primary.opacity(0.07), in: Capsule())
                            }
                            .help("PID \(entry.pid) · \(entry.assertionType)\n\(entry.reason)")
                        }
                    }
                }
            }
        }
    }

    private func copyExample(_ arguments: String) {
        guard let executable = Bundle.main.executableURL?.path else { return }
        let quoted = "'" + executable.replacingOccurrences(of: "'", with: "'\\''") + "'"
        NSPasteboard.general.clearContents()
        commandCopied = NSPasteboard.general.setString(quoted + " " + arguments, forType: .string)
    }
}

private struct DisplayControls: View {
    @ObservedObject var displayControl: DisplayController
    @Environment(\.panelPalette) private var palette

    var body: some View {
        let accent = palette.accent
        PanelCard {
            HStack {
                Label(tr("Privacy blackout", "断开物理屏 · 虚拟隐私屏"), systemImage: "eye.slash.fill")
                    .font(.headline)
                Spacer()
                if displayControl.hasDisconnectedDisplays {
                    Text(tr("ACTIVE", "已断开"))
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(palette.privacy.opacity(0.18), in: Capsule())
                        .foregroundStyle(palette.privacy)
                }
            }
            Text(tr("Spawns a HiDPI virtual desktop and puts physical panel(s) into standby so remote Screen Sharing and GUI agents keep rendering privately.",
                    "创建虚拟 HiDPI 桌面并软断开物理显示器，让物理屏彻底黑屏省电防窥，同时远程屏幕共享与图形任务继续流畅运行。"))
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if displayControl.isBaseM3Chip {
                Label(tr("Base Apple M3 notice: reconnecting the built-in display on some firmware builds may require lid close/open or restart.",
                         "基础版 Apple M3 提示：部分固件上恢复内建屏可能需要合盖重开或重启。"),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(palette.caution)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                displayControl.togglePrivacyBlackout()
            } label: {
                Label(
                    displayControl.isTransitioning
                        ? tr("Switching displays…", "正在切换显示器…")
                        : (displayControl.hasDisconnectedDisplays
                            ? tr("Restore physical displays", "恢复物理显示器")
                            : tr("Disconnect physical display", "断开物理屏（虚拟屏接管）")),
                    systemImage: displayControl.hasDisconnectedDisplays ? "eye.fill" : "eye.slash.fill"
                )
                .frame(maxWidth: .infinity)
            }
            .modifier(PanelActionStyle(palette: palette))
            .controlSize(.large)
            .disabled(displayControl.isTransitioning ||
                      (!displayControl.hasDisconnectedDisplays &&
                       (!displayControl.supportsPhysicalDisconnect || !displayControl.supportsVirtualDisplay)))

            HStack(spacing: 5) {
                Image(systemName: "lock.display")
                    .font(.caption2).foregroundStyle(.secondary)
                Text(displayControl.restoreOnLock
                     ? tr("Lock Screen (⌃⌘Q or Apple menu) reconnects your display at the lock screen. Touch ID keyboards can also use the lock key.",
                          "按 ⌃⌘Q 或选苹果菜单「锁定屏幕」，物理屏会恢复并停在锁定界面。带触控 ID 的键盘也可按锁屏键。")
                     : tr("Use Restore physical displays or quit Wickwatch to reconnect.",
                          "点「恢复物理显示器」或退出 Wickwatch 即可恢复。"))
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            Picker(tr("Virtual resolution", "虚拟屏分辨率"), selection: $displayControl.virtualPreset) {
                ForEach(VirtualDisplayPreset.allCases) { preset in
                    Text(preset.title).tag(preset)
                }
            }.pickerStyle(.menu)

            Toggle(tr("Restore physical displays on system lock", "系统锁屏时恢复物理显示器"),
                   isOn: $displayControl.restoreOnLock)
            Toggle(tr("Restore physical display when session ends", "守候结束时自动恢复物理屏"),
                   isOn: $displayControl.restoreOnSessionEnd)
            Toggle(tr("Restore physical display on wake", "系统唤醒时自动恢复物理屏"),
                   isOn: $displayControl.restoreOnWake)

            if !displayControl.errorMessage.isEmpty {
                Label(displayControl.errorMessage, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(palette.caution)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !displayControl.statusMessage.isEmpty {
                Label(displayControl.statusMessage, systemImage: "checkmark.circle.fill")
                    .font(.caption).foregroundStyle(accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.switch).controlSize(.small)

        PanelCard {
            HStack {
                Text(tr("Displays", "显示器列表")).font(.headline)
                Spacer()
                Button {
                    displayControl.refreshDisplays()
                } label: {
                    Label(tr("Refresh", "刷新"), systemImage: "arrow.clockwise")
                }.buttonStyle(.borderless).controlSize(.small)
            }
            let activeTotal = displayControl.displays.filter(\.isActive).count
            ForEach(displayControl.displays) { item in
                HStack(spacing: 9) {
                    Image(systemName: item.isVirtual ? "sparkles.tv" : (item.isBuiltin ? "laptopcomputer" : "display"))
                        .font(.system(size: 14))
                        .foregroundStyle(item.isActive ? accent : Color.secondary)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(item.name).font(.subheadline.weight(.medium)).lineLimit(1)
                            if item.isVirtual {
                                Text(tr("Virtual", "虚拟"))
                                    .font(.system(size: 9, weight: .semibold))
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(palette.privacy.opacity(0.16), in: Capsule())
                                    .foregroundStyle(palette.privacy)
                            }
                        }
                        Text(item.isDisconnectedByApp
                             ? tr("Soft-disconnected by Wickwatch", "已由 Wickwatch 软断开")
                             : item.resolutionLabel)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !item.isVirtual {
                        let canTurnOff = activeTotal > 1 && displayControl.supportsPhysicalDisconnect
                        Toggle("", isOn: Binding(
                            get: { item.isActive && !item.isDisconnectedByApp },
                            set: { enabled in Task { await displayControl.setPhysicalDisplay(item.id, connected: enabled) } }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .disabled(item.isActive && !canTurnOff)
                        .help(item.isActive && !canTurnOff
                              ? tr("Connect another display or use Privacy Blackout above to disconnect the last screen.",
                                   "仅剩单个活跃屏时，请使用上方「断开物理屏（虚拟屏接管）」。")
                              : tr("Connect or soft-disconnect this physical display", "连接或软断开此物理显示器"))
                    }
                }
                .padding(.vertical, 2)
            }
        }

        PanelCard {
            Text(tr("Quick display actions", "快捷屏幕工具")).font(.headline)
            Toggle(tr("Standalone virtual HiDPI display", "独立虚拟 HiDPI 显示器"),
                   isOn: Binding(
                    get: { displayControl.standaloneVirtualActive },
                    set: { enabled in _ = displayControl.setStandaloneVirtualDisplay(enabled) }
                   ))
                .toggleStyle(.switch).controlSize(.small)
                .disabled(!displayControl.supportsVirtualDisplay)
            Text(tr("Adds a clean HiDPI virtual screen without turning off physical monitors — handy for headless remote sharing.",
                    "在不关闭物理屏的前提下添加一块独立 HiDPI 虚拟屏，适合远程桌面或干净录屏。"))
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            Button {
                displayControl.requestSleepDisplays()
            } label: {
                Label(tr("Sleep displays now (keep system awake)", "立即熄屏（保持系统运行）"), systemImage: "moon.zzz")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.regular)
        }
        .onAppear { displayControl.refreshDisplays() }
    }
}

private struct AgentControls: View {
    @ObservedObject var model: LampState
    @Bindable var form: PanelInputs

    var body: some View {
        PanelCard {
            Text(tr("Agent detection", "Agent 检测")).font(.headline)
            Picker(tr("Agent detection", "Agent 检测"), selection: $model.mode) {
                Text(tr("Off", "关闭")).tag(WatchMode.off)
                Text(tr("CPU activity", "CPU 活动")).tag(WatchMode.activity)
                Text(tr("Presence", "进程存在")).tag(WatchMode.presence)
            }.pickerStyle(.segmented).labelsHidden()
            Picker(tr("Keep awake after the last signal", "最后一次信号后继续守候"), selection: $model.agentGrace) {
                ForEach(AgentGrace.allCases, id: \.self) { Text($0.durationLabel).tag($0) }
            }.pickerStyle(.menu)
            Text(tr("CPU activity includes child processes.", "CPU 活动检测包含子进程。"))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider()
            Toggle(tr("Pause on low battery or high temperature", "低电量或高温时暂停自动守候"), isOn: $model.protect)
                .toggleStyle(.switch).controlSize(.small)
            if model.protect {
                Picker(tr("Pause at or below", "电量达到或低于此值时暂停"), selection: $model.batteryThreshold) {
                    ForEach(LampState.batteryChoices, id: \.self) { value in Text(verbatim: "\(value)%").tag(value) }
                }.pickerStyle(.menu)
            }
            if model.scanFailed {
                Label(tr("Process scan unavailable. Retrying.", "无法读取进程，将自动重试。"), systemImage: "exclamationmark.triangle")
                    .font(.caption)
            }
        }
        PanelCard {
            Text(tr("Executable names", "进程名称")).font(.headline)
            Text(tr("Built in: ", "内置：") + ProcessScanner.known.joined(separator: ", "))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                TextField(tr("Extra names, comma-separated", "其他名称，用英文逗号隔开"), text: $form.extra)
                    .textFieldStyle(.roundedBorder).onSubmit(saveNames)
                Button(tr("Save", "保存"), action: saveNames).disabled(form.extra == model.extra)
            }
        }
    }

    private func saveNames() { if model.extra != form.extra { model.extra = form.extra } }
}

private struct SmartTriggerControls: View {
    @Environment(\.panelPalette) private var palette
    @ObservedObject var triggers: SmartTriggerMonitor

    var body: some View {
        PanelCard {
            HStack {
                Label(tr("Smart triggers", "智能触发器"), systemImage: "bolt.badge.automatic")
                    .font(.headline)
                Spacer()
                Text(tr("Zero polling", "事件驱动"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }

            Toggle(tr("Stay awake while plugged into AC power", "接通电源时自动守候"), isOn: $triggers.keepAwakeOnAC)
            Toggle(tr("End manual session when unplugged", "拔掉电源时结束手动守候"), isOn: $triggers.endManualOnUnplug)

            Divider()
            HStack {
                Text(tr("Keep awake while apps run", "应用运行时自动守候")).font(.subheadline.weight(.medium))
                Spacer()
                Menu {
                    let candidates = triggers.runningUserApps()
                    if candidates.isEmpty {
                        Text(tr("No other running apps found", "未找到其他运行中的应用"))
                    } else {
                        ForEach(candidates) { app in
                            Button(app.name) { triggers.addWatchedApp(app) }
                        }
                    }
                } label: {
                    Label(tr("Add app", "添加应用"), systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .controlSize(.small)
            }

            if triggers.watchedApps.isEmpty {
                Text(tr("Pick any running app (e.g. Xcode, Docker, OBS). Uses macOS workspace events with zero background polling.",
                        "添加任意运行中的应用（如 Xcode、Docker、OBS），基于系统事件零轮询自动守候。"))
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(triggers.watchedApps) { app in
                        let running = triggers.activeAppNames.contains(app.name)
                        HStack(spacing: 6) {
                            Circle()
                                .fill(running ? palette.positive : Color.secondary.opacity(0.4))
                                .frame(width: 6, height: 6)
                            Text(app.name).font(.caption.weight(running ? .semibold : .regular))
                            Spacer()
                            if running {
                                Text(tr("Running", "运行中")).font(.caption2).foregroundStyle(palette.positive)
                            }
                            Button {
                                triggers.removeWatchedApp(bundleID: app.bundleID)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(tr("Remove ", "移除 ") + app.name)
                        }
                    }
                }
            }
        }
        .toggleStyle(.switch).controlSize(.small)
    }
}

private struct PanelFooter: View {
    @Environment(\.panelPalette) private var palette
    @ObservedObject var model: LampState
    @ObservedObject var displayControl: DisplayController

    var body: some View {
        HStack {
            Toggle(model.scene == .presentation ? tr("Lantern by default", "平时显示提灯") : tr("Desktop lantern", "桌面提灯"),
                   isOn: $model.companion).toggleStyle(.switch).controlSize(.mini)
            Spacer()
            if displayControl.hasDisconnectedDisplays {
                Button(tr("Restore screen", "恢复物理屏")) {
                    _ = displayControl.restoreAllPhysicalDisplays()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(palette.privacy)
            }
            Button(tr("Quit", "退出")) { NSApp.terminate(nil) }.buttonStyle(.borderless)
        }.font(.caption).padding(.horizontal, 16).padding(.vertical, 9)
    }
}
