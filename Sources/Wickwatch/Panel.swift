import AppKit
import SwiftUI

private let forest = Color(red: 0.065, green: 0.16, blue: 0.17)
private let honey = Color(red: 1.0, green: 0.76, blue: 0.40)

final class PanelInputs: ObservableObject {
    @Published var page = 0
    @Published var extra = ""
    @Published var host = ""
    @Published var sharingAddresses = SharingAddresses()
    @Published var qr = false
    @Published var copied = false
    @Published var failed = false
    @Published var commandCopied = false
}

private struct Choices<Value: Hashable>: View {
    let labels: [String]
    let values: [Value]
    @Binding var selection: Value
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(zip(values, labels)), id: \.0) { value, title in
                Button { selection = value } label: {
                    Text(title).font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity).padding(.vertical, 5)
                        .foregroundStyle(selection == value ? Color.white : Color.primary)
                        .background(RoundedRectangle(cornerRadius: 5).fill(selection == value ? forest : Color.clear))
                }.buttonStyle(.plain)
                 .accessibilityAddTraits(selection == value ? .isSelected : [])
            }
        }.padding(3).background(RoundedRectangle(cornerRadius: 7).fill(Color.secondary.opacity(0.12)))
         .opacity(enabled ? 1 : 0.72)
    }
}

struct ControlPanel: View {
    @ObservedObject var model: LampState
    @StateObject private var form = PanelInputs()

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .leading) {
                LinearGradient(colors: [forest, Color(red: 0.13, green: 0.26, blue: 0.24)], startPoint: .leading, endPoint: .trailing)
                HStack(spacing: 12) {
                    Lantern(lit: model.active).frame(width: 71, height: 82)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("WICKWATCH").font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(2).foregroundStyle(honey)
                        Text(model.headline).font(.system(size: 22, weight: .medium, design: .serif))
                        Text(model.detail).font(.caption).foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer(minLength: 0)
                }.foregroundStyle(.white).padding(.horizontal, 12)
            }.frame(height: 100)
            Choices(labels: [tr("Session", "守候"), tr("Agents", "Agent"), tr("Connect", "连接"), tr("Shortcuts", "快捷")],
                    values: [0, 1, 2, 3], selection: $form.page)
                .padding([.horizontal, .top], 16)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch form.page {
                    case 0: session
                    case 1: watch
                    case 2: ConnectView(form: form, prefs: model.prefs)
                    default:
                        ToolbarSettings(prefs: model.prefs)
                        Divider()
                        HotCornerSettings(prefs: model.prefs)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
            }.frame(height: 247)
            Divider()
            HStack {
                Toggle(tr("Desktop lantern", "桌面提灯"), isOn: $model.companion)
                    .toggleStyle(.switch).controlSize(.mini)
                Spacer()
                Button(tr("Quit", "退出")) { NSApp.terminate(nil) }.buttonStyle(.link)
            }.font(.caption).padding(.horizontal, 16).padding(.vertical, 9)
        }.frame(width: 365).background(Color(nsColor: .windowBackgroundColor))
         .onAppear {
            form.extra = model.extra
            if form.host.isEmpty { form.host = model.prefs.string(forKey: "lastHost") ?? "" }
         }
    }

    @ViewBuilder private var session: some View {
        Choices(labels: [tr("25 min", "25 分钟"), tr("60 min", "60 分钟"), "∞", tr("Custom", "自定")],
                values: [.short, .hour, .unlimited, .custom], selection: $model.sessionLength).disabled(model.manual)
        if model.sessionLength == .custom {
            Stepper(value: $model.customMinutes, in: 1...720) {
                Text(tr("Minutes", "分钟"))
                TextField(tr("Minutes", "分钟"), value: $model.customMinutes, format: .number)
                    .labelsHidden().frame(width: 50)
            }.disabled(model.manual)
        }
        Toggle(tr("Also keep the display on", "同时保持屏幕常亮"), isOn: $model.keepDisplay)
        Toggle(tr("Start after 5 minutes of inactivity", "空闲 5 分钟后再开始"), isOn: $model.startWhenIdle).disabled(model.manual)
        HStack {
            Button(action: model.toggleManualSession) {
                Label(model.manual ? tr("End manual session", "结束手动守候") :
                        (model.startWhenIdle ? tr("Arm session", "等待空闲") : tr("Light the lantern", "点亮守候灯")),
                      systemImage: model.manual ? "stop.fill" : "flame.fill").frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).tint(forest).controlSize(.large)
             .disabled(!model.manual && model.selectedMinutes == nil)
            if model.canExtend {
                Button(tr("+15 min", "+15 分钟"), action: model.addQuarterHour)
                    .controlSize(.large)
                    .accessibilityLabel(tr("Extend session by 15 minutes", "守候延长 15 分钟"))
            }
        }
        Button(form.commandCopied ? tr("Command example copied", "已复制命令示例") : tr("Copy a one-command session", "复制「随命令守候」用法")) {
            guard let executable = Bundle.main.executableURL?.path else { return }
            let quoted = "'" + executable.replacingOccurrences(of: "'", with: "'\\''") + "'"
            NSPasteboard.general.clearContents()
            form.commandCopied = NSPasteboard.general.setString(quoted + " --run swift test", forType: .string)
        }.buttonStyle(.link).font(.caption)
        if let previous = model.lastSession {
            let count = max(1, Int(ceil(previous / 60)))
            Label(tr("Last watch · ", "上次守候 · ") + "\(count) min", systemImage: "clock.arrow.circlepath")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var watch: some View {
        Choices(labels: [tr("Off", "关闭"), tr("CPU activity", "CPU 活动"), tr("Presence", "进程存在")],
                values: [.off, .activity, .presence], selection: $model.mode)
        Text(tr("Activity includes child processes. After the last signal the lamp stays lit for 90 seconds.",
                "活动模式包含子进程。最后一次信号消失后，提灯会再亮 90 秒。")).font(.caption).foregroundStyle(.secondary)
        TextField(tr("Extra executable names, comma-separated", "自定义进程名，用英文逗号隔开"), text: $form.extra)
            .textFieldStyle(.roundedBorder).onSubmit { model.extra = form.extra }
        HStack {
            Text(tr("Built-ins", "内置")) + Text(" · Claude, Codex, Gemini +4")
            Spacer()
            Button(tr("Save", "保存")) { model.extra = form.extra }.disabled(form.extra == model.extra)
        }.font(.caption)
        Toggle(tr("Pause automatic watch on low battery or heat", "低电量或高温时暂停自动守候"), isOn: $model.protect)
        if model.scanFailed { Text(tr("Process scan unavailable. Retrying.", "无法读取进程，将自动重试。")).font(.caption).foregroundStyle(.secondary) }
    }
}
