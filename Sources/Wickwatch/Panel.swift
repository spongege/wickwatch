import AppKit
import Observation
import SwiftUI

// Use the State property wrapper on SDKs whose standalone CLT omits the State macro plugin.
typealias ViewState<Value> = SwiftUI.State<Value>

enum PanelPage: Int, CaseIterable {
    case session = 1, agents, connect, shortcuts

    var title: String {
        switch self {
        case .session: return tr("Session", "守候")
        case .agents: return tr("Agents", "Agent")
        case .connect: return tr("Connect", "连接")
        case .shortcuts: return tr("Shortcuts", "快捷")
        }
    }

    var symbol: String {
        switch self {
        case .session: return "timer"
        case .agents: return "terminal"
        case .connect: return "network"
        case .shortcuts: return "command"
        }
    }
}

@Observable final class PanelInputs {
    var page: PanelPage = .session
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

// Use system surfaces for the controls and keep the copper lantern visible in both appearances.
struct PanelCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(13)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 11))
            .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5) }
    }
}

struct ControlPanel: View {
    let model: LampState
    @Bindable var form: PanelInputs
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            PanelStatus(model: model)
            HStack(spacing: 2) {
                ForEach(PanelPage.allCases, id: \.self) { page in
                    let selected = page == form.page
                    Button { form.page = page } label: {
                        Label(page.title, systemImage: page.symbol)
                            .font(.system(size: 12, weight: selected ? .semibold : .regular))
                            .lineLimit(1).fixedSize().frame(maxWidth: .infinity).padding(.vertical, 7)
                            .foregroundStyle(selected ? Color.primary : Color.secondary)
                            .background(selected ? Color(nsColor: .controlBackgroundColor) : .clear,
                                        in: RoundedRectangle(cornerRadius: 7))
                            .overlay {
                                if selected { RoundedRectangle(cornerRadius: 7).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5) }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .help("\(page.title) (⌘\(page.rawValue))")
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: form.page)
            .padding(.horizontal, 12).padding(.vertical, 8)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch form.page {
                    case .session: SessionControls(model: model)
                    case .agents: AgentControls(model: model, form: form)
                    case .connect: ConnectView(form: form, prefs: model.prefs)
                    case .shortcuts:
                        PanelCard { ToolbarSettings(prefs: model.prefs) }
                        PanelCard { HotCornerSettings(prefs: model.prefs) }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
            }.id(form.page)
            Divider()
            PanelFooter(model: model)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(colorScheme == .dark ? Color(red: 0.47, green: 0.79, blue: 0.73) : Color(red: 0.12, green: 0.40, blue: 0.36))
    }
}

private struct PanelStatus: View {
    @ObservedObject var model: LampState

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Circle().fill(model.active ? Color(red: 1, green: 0.76, blue: 0.42) : .white.opacity(0.55))
                        .frame(width: 6, height: 6)
                    Text(verbatim: "WICKWATCH").font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .tracking(1.8).foregroundStyle(.white.opacity(0.82))
                }
                Text(model.headline).font(.system(size: 23, weight: .semibold, design: .rounded))
                HStack(spacing: 6) {
                    if model.active, let end = model.end, end != .distantFuture {
                        // Control windows release their hosting controller when closed. Only the visible
                        // countdown updates, once per minute, aligned to this session's deadline.
                        TimelineView(.periodic(from: end.addingTimeInterval(-ceil(end.timeIntervalSinceNow / 60) * 60), by: 60)) { tick in
                            let minutes = max(0, Int(ceil(end.timeIntervalSince(tick.date) / 60)))
                            Text(tr("\(minutes) min left", "剩余 \(minutes) 分钟")).monospacedDigit()
                        }
                        Text(verbatim: "·").accessibilityHidden(true)
                    }
                    Text(model.detail).lineLimit(2).help(model.detail)
                }.font(.caption).foregroundStyle(.white.opacity(0.88))
            }.frame(maxWidth: .infinity, alignment: .leading)
            Lantern(lit: model.active).frame(width: 76, height: 76)
        }
        .foregroundStyle(.white).padding(.leading, 19).padding(.trailing, 12)
        .frame(maxWidth: .infinity).frame(height: 99)
        .background(LinearGradient(colors: [Color(red: 0.07, green: 0.16, blue: 0.18), Color(red: 0.13, green: 0.28, blue: 0.27)],
                                   startPoint: .leading, endPoint: .trailing))
    }
}

private struct SessionControls: View {
    @ObservedObject var model: LampState
    @ViewState private var commandCopied = false

    var body: some View {
        PanelCard {
            Text(tr("Session duration", "守候时长")).font(.headline)
            Picker(tr("Session duration", "守候时长"), selection: $model.sessionLength) {
                Text(tr("25 min", "25 分钟")).tag(SessionLength.short)
                Text(tr("60 min", "60 分钟")).tag(SessionLength.hour)
                Text(tr("Unlimited", "不限时")).tag(SessionLength.unlimited)
                Text(tr("Custom", "自定")).tag(SessionLength.custom)
            }.pickerStyle(.segmented).labelsHidden().disabled(model.manual)
            if model.sessionLength == .custom {
                HStack {
                    Text(tr("Minutes", "分钟"))
                    Spacer()
                    TextField(tr("Minutes", "分钟"), value: $model.customMinutes, format: .number)
                        .textFieldStyle(.roundedBorder).frame(width: 60)
                    Stepper(tr("Adjust minutes", "调整分钟数"), value: $model.customMinutes, in: 1...720).labelsHidden()
                }.disabled(model.manual)
                if model.selectedMinutes == nil {
                    Text(tr("Enter 1–720 minutes.", "请输入 1–720 分钟。")).font(.caption)
                }
            }
            Divider()
            Toggle(isOn: $model.keepDisplay) { Label(tr("Keep the display on", "保持屏幕常亮"), systemImage: "display") }
            Toggle(isOn: $model.startWhenIdle) {
                Label(tr("Start after 5 minutes without input", "空闲 5 分钟后再开始"), systemImage: "hourglass")
            }.disabled(model.manual)
        }.toggleStyle(.switch).controlSize(.small)
        HStack(spacing: 8) {
            Button(action: model.toggleManualSession) {
                Label(model.manual ? tr("End manual session", "结束手动守候") :
                        (model.startWhenIdle ? tr("Arm session", "等待空闲") : tr("Light the lantern", "点亮守候灯")),
                      systemImage: model.manual ? "stop.fill" : "flame.fill").frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).disabled(!model.manual && model.selectedMinutes == nil)
            if model.canExtend {
                Button(tr("+15 min", "+15 分钟"), action: model.addQuarterHour)
                    .accessibilityLabel(tr("Extend session by 15 minutes", "守候延长 15 分钟"))
            }
        }.controlSize(.large)
        HStack {
            Menu {
                Button(tr("Run a command", "随命令守候")) { copyExample("--run swift test") }
                Button(tr("Watch an existing process", "守候已有进程")) { copyExample("--wait-pid 12345") }
                Button(tr("Keep awake for 25 minutes", "守候 25 分钟")) { copyExample("--for 25m") }
            } label: {
                Label(commandCopied ? tr("Command copied", "已复制命令") : tr("Copy CLI example", "复制命令行示例"),
                      systemImage: commandCopied ? "checkmark" : "terminal")
            } primaryAction: {
                copyExample("--run swift test")
            }.menuStyle(.borderlessButton).fixedSize()
            Spacer()
            if let previous = model.lastSession {
                let minutes = max(1, Int(ceil(previous / 60)))
                Label(tr("Last watch · \(minutes) min", "上次守候 · \(minutes) 分钟"), systemImage: "clock.arrow.circlepath")
                    .foregroundStyle(.secondary)
            }
        }.font(.caption).padding(.horizontal, 3)
        .task(id: commandCopied) {
            guard commandCopied else { return }
            do { try await Task.sleep(for: .seconds(2)); commandCopied = false } catch { }
        }
    }

    private func copyExample(_ arguments: String) {
        guard let executable = Bundle.main.executableURL?.path else { return }
        let quoted = "'" + executable.replacingOccurrences(of: "'", with: "'\\''") + "'"
        NSPasteboard.general.clearContents()
        commandCopied = NSPasteboard.general.setString(quoted + " " + arguments, forType: .string)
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

private struct PanelFooter: View {
    @ObservedObject var model: LampState

    var body: some View {
        HStack {
            Toggle(tr("Desktop lantern", "桌面提灯"), isOn: $model.companion).toggleStyle(.switch).controlSize(.mini)
            Spacer()
            Button(tr("Quit", "退出")) { NSApp.terminate(nil) }.buttonStyle(.borderless)
        }.font(.caption).padding(.horizontal, 16).padding(.vertical, 9)
    }
}
