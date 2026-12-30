import SwiftUI

enum SessionDestination: Hashable {
    case deadline, reasons, followApp

    var title: String {
        switch self {
        case .deadline: return tr("Set end time…", "设置截止时刻…")
        case .reasons: return tr("Why is my Mac awake?", "为什么在守候？")
        case .followApp: return tr("Follow an app this time…", "仅本次跟随应用…")
        }
    }
}

extension SessionScene {
    var statusTitle: String {
        switch self {
        case .presentation: return tr("Presentation", "演示守候")
        case .background: return tr("Background task", "后台任务守候")
        }
    }
}

extension LampState {
    var sceneEffects: String {
        let display = effectiveKeepDisplay ? tr("Display stays on", "屏幕常亮") : tr("Display can sleep", "屏幕可休眠")
        let lantern = effectiveCompanion ? tr("Lantern visible", "提灯显示") : tr("Lantern hidden", "提灯隐藏")
        return display + " · " + lantern
    }

    var afterManualSummary: String {
        let reasons = automaticReasons
        if reasons.isEmpty {
            return tr("Ending the manual session releases Wickwatch’s sleep request.",
                      "结束手动守候后，Wickwatch 将释放唤醒请求。")
        }
        return tr("Still active after ending the manual session: ", "结束手动守候后，仍会继续守候：")
            + reasons.joined(separator: " · ")
    }

    func marksDurationPreset(_ preset: SessionLength) -> Bool {
        guard sessionLength == preset else { return false }
        guard let end else { return true }
        guard scene == nil else { return false }
        if end == .distantFuture { return preset == .unlimited }
        guard let manualStarted, let selectedMinutes else { return false }
        return abs(end.timeIntervalSince(manualStarted) - Double(selectedMinutes) * 60) < 1
    }
}

func sessionDateLabel(_ date: Date, locale: Locale) -> String {
    date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale))
}

func parseSessionTime(_ input: String) -> DateComponents? {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        .folding(options: .widthInsensitive, locale: nil)
    let digits = text.replacingOccurrences(of: ":", with: "")
    guard (3...4).contains(digits.count),
          digits.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
    let hours = digits.dropLast(2), minutes = digits.suffix(2)
    guard text == digits || text == "\(hours):\(minutes)",
          let hour = Int(hours), hour < 24, let minute = Int(minutes), minute < 60 else { return nil }
    return DateComponents(hour: hour, minute: minute, second: 0)
}

enum SessionDeadlineDay: CaseIterable {
    case next, tomorrow

    var title: String {
        switch self {
        case .next: return tr("Next occurrence", "最近一次")
        case .tomorrow: return tr("Tomorrow", "明天")
        }
    }

    func deadline(clock: DateComponents, after now: Date, calendar: Calendar = .current) -> Date? {
        // Search civil time so "tomorrow" and repeated hours work across daylight-saving changes.
        let today = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return nil }
        func occurrence(on day: Date) -> Date? {
            let start = day.addingTimeInterval(-1)
            for repeated in [Calendar.RepeatedTimePolicy.first, .last] {
                if let date = calendar.nextDate(after: start, matching: clock, matchingPolicy: .strict,
                                                repeatedTimePolicy: repeated, direction: .forward),
                   calendar.isDate(date, inSameDayAs: day), date > now { return date }
            }
            return nil
        }
        if self == .next, let date = occurrence(on: today) { return date }
        return occurrence(on: tomorrow)
    }
}

enum AutomaticPauseLength: Int, CaseIterable {
    case fifteenMinutes = 15, oneHour = 60, twoHours = 120

    var title: String {
        switch self {
        case .fifteenMinutes: return tr("15 minutes", "15 分钟")
        case .oneHour: return tr("1 hour", "1 小时")
        case .twoHours: return tr("2 hours", "2 小时")
        }
    }

    var deadline: Date { Date().addingTimeInterval(Double(rawValue) * 60) }
}

struct SessionOptionsView: View {
    @ObservedObject var model: LampState
    let form: PanelInputs
    @Environment(\.locale) private var locale
    @Environment(\.panelPalette) private var palette

    var body: some View {
        PanelCard {
            HStack {
                ForEach(SessionScene.allCases, id: \.self) { scene in
                    Button(scene.title) { model.startScene(scene) }
                        .frame(maxWidth: .infinity)
                        .help(scene == .presentation
                              ? tr("Keep the display on and hide the desktop lantern.", "保持屏幕常亮，暂时隐藏桌面提灯。")
                              : tr("Keep the Mac awake while allowing the display to sleep.", "保持 Mac 唤醒，允许屏幕按时休眠。"))
                }
            }
            .controlSize(.small)
            Divider()
            if let until = model.automaticPausedUntil {
                HStack {
                    Text(tr("Auto watch paused until ", "自动守候暂停至 ") + sessionDateLabel(until, locale: locale))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button(tr("Resume now", "立即恢复")) { model.pauseAutomatic(until: nil) }
                }
            } else {
                HStack {
                    Label(tr("Automatic watch", "自动守候"), systemImage: "pause.circle")
                    Spacer()
                    Menu(tr("Pause for…", "暂停…")) {
                        ForEach(AutomaticPauseLength.allCases, id: \.self) { length in
                            Button(length.title) { model.pauseAutomatic(until: length.deadline) }
                        }
                    }
                    .fixedSize()
                }
            }
            Button { form.openSession(.followApp) } label: {
                Label(SessionDestination.followApp.title, systemImage: "app.dashed")
            }
            .buttonStyle(.link)
            Divider()
            Toggle(tr("Remind me 5 minutes before the end", "结束前 5 分钟通知我"),
                   isOn: Binding(get: { model.remindersEnabled }, set: model.setRemindersEnabled))
                .toggleStyle(.switch)
                .controlSize(.small)
            Text(tr("Choose “Extend 15 minutes” in the notification.", "可在通知中选择「延长 15 分钟」。"))
                .font(.caption).foregroundStyle(.secondary)
            if !model.reminderMessage.isEmpty {
                Label(model.reminderMessage, systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(palette.caution)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct SessionOptionsDetail: View {
    @ObservedObject var model: LampState
    let form: PanelInputs
    let destination: SessionDestination
    @Environment(\.locale) private var locale

    var body: some View {
        Button { form.sessionDestination = nil } label: {
            Label(tr("Session", "守候"), systemImage: "chevron.backward")
        }
        .buttonStyle(.link)

        PanelCard {
            switch destination {
            case .deadline:
                DeadlineEditor { date in
                    model.start(until: date)
                    form.sessionDestination = nil
                }
            case .followApp:
                FollowAppPicker(triggers: model.triggers)
            case .reasons:
                Text(destination.title).font(.headline)
                if !model.error.isEmpty {
                    Text(model.error).foregroundStyle(.secondary)
                } else if model.watchReasons.isEmpty && (model.automaticPausedUntil == nil || model.waiting) {
                    Text(model.detail).foregroundStyle(.secondary)
                } else {
                    ForEach(Array(model.watchReasons.enumerated()), id: \.offset) { reason in
                        Label(reason.element, systemImage: "checkmark.circle")
                    }
                }
                if let until = model.automaticPausedUntil {
                    Text(tr("Auto watch paused until ", "自动守候暂停至 ") + sessionDateLabel(until, locale: locale))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if model.manual {
                    Divider()
                    Text(model.afterManualSummary).font(.callout)
                    Button(tr("End manual session", "结束手动守候")) { model.cancel() }
                }
            }
        }
    }
}

private struct DeadlineEditor: View {
    let apply: (Date) -> Void
    @ViewState private var day = SessionDeadlineDay.next
    @ViewState private var input = ""
    @ViewState private var reference = Date()
    @ViewState private var suggestedTime = Calendar.current.dateComponents([.hour, .minute], from: Date().addingTimeInterval(3_600))
    @FocusState private var editingTime: Bool
    @Environment(\.locale) private var locale
    @Environment(\.panelPalette) private var palette

    var body: some View {
        let suggestion = String(format: "%02d:%02d", suggestedTime.hour ?? 0, suggestedTime.minute ?? 0)
        let clock = parseSessionTime(input.isEmpty ? suggestion : input)
        let deadline = clock.flatMap { day.deadline(clock: $0, after: reference) }
        Text(tr("Keep awake until", "守候到指定时刻")).font(.headline)
        Picker(tr("Day", "日期"), selection: $day) {
            ForEach(SessionDeadlineDay.allCases, id: \.self) { option in Text(option.title).tag(option) }
        }
        .pickerStyle(.segmented)
        HStack {
            Text(tr("Local time (24h)", "本地时间（24 小时制）"))
            Spacer()
            TextField(tr("Local time", "本地时间"), text: $input, prompt: Text(verbatim: suggestion))
                .textFieldStyle(.roundedBorder)
                .font(.body.monospacedDigit())
                .frame(width: 90)
                .focused($editingTime)
                .accessibilityIdentifier("session-deadline-time")
                .help(tr("Enter 1537 or 15:37, then press Return.", "输入 1537 或 15:37，按回车确认。"))
                .onSubmit { submit(clock, preview: deadline) }
        }
        if let deadline {
            let today = Calendar.current.isDate(deadline, inSameDayAs: reference)
            Text((today ? tr("Today · ", "今天 · ") : tr("Tomorrow · ", "明天 · "))
                 + sessionDateLabel(deadline, locale: locale))
                .font(.callout).monospacedDigit()
        } else if clock == nil {
            Text(tr("Enter a 24-hour time, such as 1537 or 15:37.", "请输入 24 小时制时间，例如 1537 或 15:37。"))
                .font(.callout).foregroundStyle(.secondary)
        } else {
            Text(tr("This local time does not occur on that day. Choose another time.",
                    "当地当日没有这个时刻，请选择其他时间。"))
                .font(.callout).foregroundStyle(palette.caution)
        }
        Button(tr("Start until this time", "守候至此时")) {
            submit(clock, preview: deadline)
        }
        .disabled(deadline == nil)
        .modifier(PanelActionStyle(palette: palette))
        .onAppear { editingTime = true }
        .onChange(of: input) { reference = Date() }
        .onChange(of: day) { reference = Date() }
        .task(id: deadline) {
            guard let deadline else { return }
            do {
                try await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow)))
                reference = Date()
            } catch { }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in reference = Date() }
    }

    private func submit(_ clock: DateComponents?, preview: Date?) {
        let now = Date()
        reference = now
        // A midnight or minute rollover can change the date shown while the field is open.
        guard let clock, let preview, preview == day.deadline(clock: clock, after: now) else { return }
        apply(preview)
    }
}

private struct FollowAppPicker: View {
    @ObservedObject var triggers: SmartTriggerMonitor
    @ViewState private var choices: [RunningAppChoice] = []
    @ViewState private var unavailable = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { picker }
            .onAppear { reload() }
    }

    @ViewBuilder private var picker: some View {
        HStack {
            Text(tr("Follow until the app quits", "守候到应用退出")).font(.headline)
            Spacer()
            Button(tr("Refresh", "刷新")) { reload() }.controlSize(.small)
        }
        if let current = triggers.followedApp {
            HStack {
                Text(tr("Following ", "正在跟随 ") + current.name)
                    .lineLimit(2)
                Spacer()
                Button(tr("Stop following", "停止跟随")) {
                    triggers.endFollowingOnce()
                    reload()
                }
                .controlSize(.small)
            }
        }
        if !unavailable.isEmpty {
            Text(unavailable).font(.caption).foregroundStyle(.secondary)
        }
        if choices.isEmpty {
            Text(tr("No running apps available.", "没有可跟随的运行中应用。"))
                .foregroundStyle(.secondary)
        }
        ForEach(choices) { app in
            Button {
                triggers.followOnce(app)
                if triggers.followedApp != app {
                    reload()
                    unavailable = tr("\(app.name) is no longer running.", "\(app.name) 已退出。")
                } else {
                    unavailable = ""
                }
            } label: {
                HStack {
                    Image(systemName: triggers.followedApp == app ? "checkmark.circle.fill" : "app")
                    Text(app.name).lineLimit(1)
                    Spacer()
                    Text(verbatim: "PID \(app.pid)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(triggers.followedApp == app ? .isSelected : [])
        }
    }

    private func reload() {
        unavailable = ""
        choices = triggers.runningAppsForFollowing()
    }
}
