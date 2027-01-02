import AppKit
import Combine

@MainActor
final class SessionMenu: NSObject, NSMenuDelegate {
    let menu = NSMenu(title: "Wickwatch")
    private let model: LampState
    private let displayControl: DisplayController
    private let general: GeneralSettingsModel
    private let form: PanelInputs
    private let openControls: () -> Void
    private let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let manual = NSMenuItem(title: "", action: #selector(toggleManual), keyEquivalent: "")
    private let durationMenuItem = NSMenuItem(title: tr("Duration", "守候时长"), action: nil, keyEquivalent: "")
    private let durationSubmenu = NSMenu(title: tr("Duration", "守候时长"))
    private var durationItems: [(SessionLength, NSMenuItem)] = []
    private let watchMenu = NSMenu(title: tr("Watch options", "守候选项"))
    private let copyCurrent = NSMenuItem(title: tr("Copy current command", "复制当前守候命令"), action: #selector(copyWatchCommand), keyEquivalent: "")
    private let pause = NSMenuItem(title: "", action: #selector(toggleAutomaticPause), keyEquivalent: "")
    private var sceneItems: [(SessionScene, NSMenuItem)] = []
    private let extend15 = NSMenuItem(title: tr("Extend by 15 minutes", "延长 15 分钟"), action: #selector(extendQuarterHour), keyEquivalent: "")
    private let extend30 = NSMenuItem(title: tr("Extend by 30 minutes", "延长 30 分钟"), action: #selector(extendHalfHour), keyEquivalent: "")
    private let privacyDisplay = NSMenuItem(title: "", action: #selector(togglePrivacyDisplay), keyEquivalent: "")
    private let sleepDisplay = NSMenuItem(title: tr("Sleep displays now", "立即熄屏"), action: #selector(sleepDisplays), keyEquivalent: "")
    private let agents = NSMenuItem(title: tr("Agent watch", "Agent 守候"), action: #selector(toggleAgents), keyEquivalent: "")
    private let display = NSMenuItem(title: tr("Keep display on", "保持屏幕常亮"), action: #selector(toggleDisplay), keyEquivalent: "")
    private let companion = NSMenuItem(title: tr("Desktop lantern", "桌面提灯"), action: #selector(toggleLantern), keyEquivalent: "")
    private let themeMenu = NSMenu(title: tr("Interface theme", "界面主题"))
    private var observation: AnyCancellable?
    private var displayObservation: AnyCancellable?
    private var themeObservation: AnyCancellable?
    private var pendingRefresh: Task<Void, Never>?
    private(set) var countdownTimer: Timer?
    private var drawnTheme: WickwatchTheme?
    private var drawnActiveState: Bool?

    init(model: LampState, displayControl: DisplayController? = nil,
         general: GeneralSettingsModel? = nil, form: PanelInputs? = nil, openControls: @escaping () -> Void) {
        self.model = model
        self.displayControl = displayControl ?? DisplayController(prefs: model.prefs)
        self.general = general ?? GeneralSettingsModel(prefs: model.prefs)
        self.form = form ?? PanelInputs(prefs: model.prefs)
        self.openControls = openControls
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        durationSubmenu.autoenablesItems = false
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        manual.target = self
        menu.addItem(manual)

        for preset in [SessionLength.thirty, .hour, .twoHours, .unlimited, .custom] {
            let item = NSMenuItem(title: preset.menuTitle, action: #selector(selectDurationPreset(_:)), keyEquivalent: "")
            item.tag = preset.rawValue
            item.target = self
            durationSubmenu.addItem(item)
            durationItems.append((preset, item))
        }
        durationMenuItem.submenu = durationSubmenu
        menu.addItem(durationMenuItem)
        menu.addItem(withTitle: SessionDestination.deadline.title, action: #selector(chooseDeadline), keyEquivalent: "").target = self

        for item in [extend15, extend30] {
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        for item in [privacyDisplay, sleepDisplay] {
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        for item in [agents, display, companion] {
            item.target = self
            menu.addItem(item)
        }
        watchMenu.autoenablesItems = false
        for scene in SessionScene.allCases {
            let item = watchMenu.addItem(withTitle: scene.title, action: #selector(startScene(_:)), keyEquivalent: "")
            item.target = self
            sceneItems.append((scene, item))
        }
        watchMenu.addItem(.separator())
        copyCurrent.target = self
        watchMenu.addItem(copyCurrent)
        pause.target = self
        watchMenu.addItem(pause)
        watchMenu.addItem(withTitle: SessionDestination.followApp.title, action: #selector(chooseApp), keyEquivalent: "").target = self
        watchMenu.addItem(withTitle: SessionDestination.reasons.title, action: #selector(showReasons), keyEquivalent: "").target = self
        watchMenu.addItem(withTitle: SessionDestination.history.title, action: #selector(showHistory), keyEquivalent: "").target = self
        menu.addItem(withTitle: watchMenu.title, action: nil, keyEquivalent: "").submenu = watchMenu
        menu.addItem(.separator())
        themeMenu.autoenablesItems = false
        for theme in WickwatchTheme.allCases {
            let item = themeMenu.addItem(withTitle: theme.title, action: #selector(selectTheme(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = theme.rawValue
            item.image = menuGlyph(lit: false, theme: theme)
            item.state = self.general.theme == theme ? .on : .off
        }
        menu.addItem(withTitle: themeMenu.title, action: nil, keyEquivalent: "").submenu = themeMenu
        menu.addItem(withTitle: tr("Open controls…", "打开控制面板…"),
                     action: #selector(showControls), keyEquivalent: "").target = self
        menu.addItem(withTitle: tr("Quit Wickwatch", "退出 Wickwatch"),
                     action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
    }

    // Populate before tracking. Leave the menu structure and highlighted item in place while open.
    func menuNeedsUpdate(_ menu: NSMenu) { refresh() }

    func menuWillOpen(_ menu: NSMenu) {
        guard observation == nil else { return }
        let scheduleCoalesced: () -> Void = { [weak self] in
            // @Published notifies before assignment. Coalesce mutations from one policy update.
            guard let self, self.pendingRefresh == nil else { return }
            self.pendingRefresh = Task { @MainActor [weak self] in
                guard !Task.isCancelled, let self else { return }
                self.pendingRefresh = nil
                self.refresh()
            }
        }
        observation = model.objectWillChange.sink { _ in scheduleCoalesced() }
        displayObservation = displayControl.objectWillChange.sink { _ in scheduleCoalesced() }
        themeObservation = general.$theme.sink { [weak self] selected in self?.refreshImages(for: selected) }
        scheduleCountdown()
    }

    func menuDidClose(_ menu: NSMenu) {
        observation = nil
        displayObservation = nil
        themeObservation = nil
        pendingRefresh?.cancel()
        pendingRefresh = nil
        countdownTimer?.invalidate()
        countdownTimer = nil
    }

    private func refresh() {
        refreshImages(for: general.theme)
        copyCurrent.toolTip = model.watchCommandUnavailableReason
        copyCurrent.isEnabled = copyCurrent.toolTip == nil
        let now = Date()
        var title: String
        if !model.error.isEmpty {
            title = model.headline
        } else if model.hold == .manual, let end = model.end {
            let session = model.scene?.statusTitle ?? tr("Manual session", "手动守候")
            if end == .distantFuture {
                title = session + tr(" · Unlimited", " · 不限时")
            } else {
                let clock = Self.countdown(end.timeIntervalSince(now))
                title = session + tr(" · " + clock + " left", " · 剩余 " + clock)
            }
        } else if model.waiting {
            title = tr("Manual session · Waiting for idle", "手动守候 · 等待空闲")
        } else {
            title = model.hold == .none && model.limited ? model.detail : model.headline
        }
        if model.scene != nil, model.active {
            title += " · " + model.sceneEffects
        }
        if displayControl.hasDisconnectedDisplays {
            title += tr(" · Screen off", " · 物理屏已断开")
        }
        if status.title != title { status.title = title }

        let manualTitle: String
        if model.waiting {
            manualTitle = tr("Cancel pending session", "取消等待中的守候")
        } else if model.manual {
            manualTitle = tr("End manual session", "结束手动守候")
        } else {
            manualTitle = tr("Start manual session", "开始手动守候")
        }
        if manual.title != manualTitle { manual.title = manualTitle }
        let canToggle = model.manual || model.selectedMinutes != nil
        if manual.isEnabled != canToggle { manual.isEnabled = canToggle }

        let durationHeader = model.manual
            ? tr("Switch duration", "切换守候时长")
            : tr("Start for duration", "按时长开始守候")
        if durationMenuItem.title != durationHeader { durationMenuItem.title = durationHeader }
        for (preset, item) in durationItems {
            if preset == .custom {
                let valid = (1...720).contains(model.customMinutes)
                let label = valid
                    ? tr("Custom (\(model.customMinutes) min)", "自定义（\(model.customMinutes) 分钟）")
                    : tr("Custom", "自定义")
                if item.title != label { item.title = label }
                if item.isEnabled != valid { item.isEnabled = valid }
            } else if !item.isEnabled {
                item.isEnabled = true
            }
            setChecked(item, model.marksDurationPreset(preset))
        }
        for (scene, item) in sceneItems { setChecked(item, model.scene == scene) }
        let pauseTitle: String
        if let deadline = model.automaticPausedUntil {
            pauseTitle = tr("Resume now · Paused until ", "立即恢复 · 自动守候暂停至 ")
                + sessionDateLabel(deadline, locale: general.launchLanguage.locale)
        } else {
            pauseTitle = tr("Pause auto watch for 1 hour", "暂停自动守候 1 小时")
        }
        if pause.title != pauseTitle { pause.title = pauseTitle }

        let canExtend = model.canExtend
        if extend15.isEnabled != canExtend { extend15.isEnabled = canExtend }
        if extend30.isEnabled != canExtend { extend30.isEnabled = canExtend }

        let disconnected = displayControl.hasDisconnectedDisplays
        let privacyTitle = disconnected
            ? tr("Restore physical display", "恢复物理显示器")
            : tr("Disconnect physical display", "断开物理屏（虚拟隐私屏）")
        if privacyDisplay.title != privacyTitle { privacyDisplay.title = privacyTitle }
        let privacyEnabled = disconnected || (displayControl.supportsPhysicalDisconnect && displayControl.supportsVirtualDisplay)
        if privacyDisplay.isEnabled != privacyEnabled { privacyDisplay.isEnabled = privacyEnabled }
        setChecked(privacyDisplay, disconnected)

        setChecked(agents, model.mode != .off)
        let displayTitle = model.scene == nil ? tr("Keep display on", "保持屏幕常亮")
            : tr("Keep display on by default", "平时保持屏幕常亮")
        let lanternTitle = model.scene == nil ? tr("Desktop lantern", "桌面提灯")
            : tr("Lantern by default", "平时显示提灯")
        if display.title != displayTitle { display.title = displayTitle }
        if companion.title != lanternTitle { companion.title = lanternTitle }
        setChecked(display, model.keepDisplay)
        setChecked(companion, model.companion)
        scheduleCountdown()
    }

    private func refreshImages(for selected: WickwatchTheme) {
        if selected != drawnTheme {
            for item in themeMenu.items {
                setChecked(item, (item.representedObject as? String) == selected.rawValue)
            }
            let voyage = selected == .onePiece
            let symbols: [(NSMenuItem, String)] = [
                (manual, voyage ? "sailboat" : "flame"),
                (durationMenuItem, "hourglass"),
                (privacyDisplay, "display.2"), (sleepDisplay, "moon.zzz"),
                (agents, voyage ? "safari" : "scope"),
                (display, "sun.max")
            ]
            for (item, symbol) in symbols {
                item.image = selected == .classic ? nil : NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            }
            companion.image = selected == .classic ? nil : menuGlyph(lit: false, theme: selected)
        }
        if selected != drawnTheme || model.active != drawnActiveState {
            status.image = selected == .classic ? nil : menuGlyph(lit: model.active, theme: selected)
            drawnTheme = selected
            drawnActiveState = model.active
        }
    }

    private func setChecked(_ item: NSMenuItem, _ checked: Bool) {
        let state: NSControl.StateValue = checked ? .on : .off
        if item.state != state { item.state = state }
    }

    private func scheduleCountdown() {
        guard observation != nil, model.active, let end = model.end, end != .distantFuture, end > Date() else {
            countdownTimer?.invalidate()
            countdownTimer = nil
            return
        }
        guard countdownTimer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                self.refresh()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .eventTracking)
        countdownTimer = timer
    }

    static func countdown(_ remaining: TimeInterval) -> String {
        let seconds = max(0, Int(ceil(remaining)))
        let minutes = seconds / 60
        if minutes >= 60 {
            return String(format: "%d:%02d:%02d", minutes / 60, minutes % 60, seconds % 60)
        }
        return String(format: "%02d:%02d", minutes, seconds % 60)
    }

    @objc private func toggleManual() { model.toggleManualSession() }
    @objc private func chooseDeadline() { show(.deadline) }
    @objc private func showReasons() { show(.reasons) }
    @objc private func showHistory() { show(.history) }
    @objc private func copyWatchCommand() {
        if let command = model.currentWatchCommand { WatchCommand.copy(command.shellCommand) }
    }
    @objc private func chooseApp() { show(.followApp) }

    private func show(_ destination: SessionDestination) {
        form.openSession(destination)
        openControls()
    }

    @objc private func startScene(_ sender: NSMenuItem) {
        guard let (scene, _) = sceneItems.first(where: { $0.1 === sender }) else { return }
        model.startScene(scene)
    }
    @objc private func toggleAutomaticPause() {
        model.pauseAutomatic(until: model.automaticPausedUntil == nil ? AutomaticPauseLength.oneHour.deadline : nil)
    }
    @objc private func selectDurationPreset(_ sender: NSMenuItem) {
        guard let preset = SessionLength(rawValue: sender.tag) else { return }
        model.activateOrSwitchDuration(preset)
    }
    @objc private func selectTheme(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let selected = WickwatchTheme(rawValue: raw) else { return }
        general.theme = selected
        refreshImages(for: selected)
    }
    @objc private func extendQuarterHour() { model.extend(by: 15) }
    @objc private func extendHalfHour() { model.extend(by: 30) }
    @objc private func togglePrivacyDisplay() { displayControl.togglePrivacyBlackout() }
    @objc private func sleepDisplays() { displayControl.requestSleepDisplays() }
    @objc private func toggleAgents() { model.toggleAgentWatch() }
    @objc private func toggleDisplay() { model.keepDisplay.toggle() }
    @objc private func toggleLantern() { model.companion.toggle() }
    @objc private func showControls() { openControls() }
}
