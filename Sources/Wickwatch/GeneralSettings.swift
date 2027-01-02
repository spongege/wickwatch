import AppKit
import ServiceManagement
import SwiftUI

enum WickwatchTheme: String, CaseIterable, Sendable {
    case classic, spongeBob, titan, onePiece, naruto, bleach

    static let preference = "interfaceTheme"

    static func load(from prefs: UserDefaults) -> Self {
        prefs.string(forKey: preference).flatMap(Self.init(rawValue:)) ?? .classic
    }

    var title: String {
        switch self {
        case .classic: return tr("Default", "默认")
        case .spongeBob: return tr("SpongeBob", "海绵宝宝")
        case .titan: return tr("Attack on Titan", "进击的巨人")
        case .onePiece: return tr("One Piece", "海贼王")
        case .naruto: return tr("Naruto", "火影忍者")
        case .bleach: return tr("Bleach", "死神")
        }
    }
}

enum InterfaceLanguage: String, CaseIterable {
    case system, english, chinese

    static let preference = "interfaceLanguage"
    func usesChinese(preferred: String?) -> Bool {
        switch self {
        case .system: return preferred?.lowercased().hasPrefix("zh") == true
        case .english: return false
        case .chinese: return true
        }
    }

    var locale: Locale {
        switch self {
        case .system: return .autoupdatingCurrent
        case .english: return Locale(identifier: "en")
        case .chinese: return Locale(identifier: "zh-Hans")
        }
    }

    var title: String {
        switch self {
        case .system: return tr("Follow system", "跟随系统")
        case .english: return "English"
        case .chinese: return "简体中文"
        }
    }
}

enum InterfaceAppearance: String, CaseIterable {
    case system, light, dark

    static let preference = "interfaceAppearance"
    @MainActor var native: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
    var title: String {
        switch self {
        case .system: return tr("Follow system", "跟随系统")
        case .light: return tr("Light", "浅色")
        case .dark: return tr("Dark", "深色")
        }
    }
}

enum LoginSetting: Equatable {
    case off, on, needsApproval, externalAgent, moveToApplications, unavailable

    static func resolve(app: URL, legacyAgentExists: Bool, service: SMAppService.Status) -> Self {
        // Preserve an existing independently managed login mechanism, including its enabled state.
        if legacyAgentExists { return .externalAgent }
        let path = app.resolvingSymlinksInPath().standardizedFileURL
        let allowedDirectories = FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask])
        guard path.pathExtension == "app", allowedDirectories.contains(where: { directory in
            path.path.hasPrefix(directory.resolvingSymlinksInPath().standardizedFileURL.path + "/")
        }) else { return .moveToApplications }
        switch service {
        case .enabled: return .on
        case .notRegistered: return .off
        case .requiresApproval: return .needsApproval
        case .notFound: return .unavailable
        @unknown default: return .unavailable
        }
    }

    static func current() -> Self {
        let manager = FileManager.default
        let agent = manager.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/LaunchAgents/io.github.spongege.wickwatch.login.plist")
        // Include a dangling link in the guard. The user may be repairing an existing agent.
        let exists = manager.fileExists(atPath: agent.path) || (try? manager.destinationOfSymbolicLink(atPath: agent.path)) != nil
        return resolve(app: Bundle.main.bundleURL, legacyAgentExists: exists, service: SMAppService.mainApp.status)
    }
}

@MainActor
final class GeneralSettingsModel: ObservableObject {
    static let interval: TimeInterval = 24 * 60 * 60
    let version: String
    let launchLanguage: InterfaceLanguage
    @Published private(set) var language: InterfaceLanguage
    @Published private(set) var appearance: InterfaceAppearance
    @Published var theme: WickwatchTheme {
        didSet {
            guard theme != oldValue else { return }
            prefs.set(theme.rawValue, forKey: WickwatchTheme.preference)
            onThemeChange?(theme)
        }
    }
    var onThemeChange: ((WickwatchTheme) -> Void)?
    private let applyAppearance: @MainActor (InterfaceAppearance) -> Void
    private let prefs: UserDefaults
    private let lookup: @Sendable () async throws -> String
    private let now: () -> Date
    private var running = false
    private var timer: Timer?
    private(set) var request: Task<Void, Never>?
    private var token: UUID?
    private var automaticRequest = false
    @Published private(set) var automatic: Bool
    @Published private(set) var checking = false
    @Published private(set) var checkedAt: Date?
    @Published private(set) var failed = false
    @Published private(set) var latestTag: String?

    private enum Key {
        static let automatic = "checkReleasesDaily"
        static let automaticAt = "lastAutomaticReleaseAttempt"
        static let result = "releaseCheckResult"
    }

    init(prefs: UserDefaults = .standard, version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
         now: @escaping () -> Date = Date.init,
         applyAppearance: @escaping @MainActor (InterfaceAppearance) -> Void = { NSApplication.shared.appearance = $0.native },
         lookup: @escaping @Sendable () async throws -> String = { try await ReleaseLookup.latest() }) {
        self.prefs = prefs
        self.version = version
        self.applyAppearance = applyAppearance
        let selected = InterfaceLanguage(rawValue: prefs.string(forKey: InterfaceLanguage.preference) ?? "") ?? .system
        launchLanguage = selected
        language = selected
        appearance = InterfaceAppearance(rawValue: prefs.string(forKey: InterfaceAppearance.preference) ?? "") ?? .system
        theme = WickwatchTheme.load(from: prefs)
        self.lookup = lookup
        self.now = now
        automatic = prefs.bool(forKey: Key.automatic)
        if let result = prefs.dictionary(forKey: Key.result), let date = result["date"] as? Date {
            checkedAt = date
            failed = result["failed"] as? Bool ?? false
            if let tag = result["tag"] as? String, ReleaseLookup.page(for: tag) != nil { latestTag = tag }
        }
    }

    var availableTag: String? {
        guard let latestTag, let latest = ReleaseVersion(latestTag), let current = ReleaseVersion(version),
              current < latest else { return nil }
        return latestTag
    }

    var hasScheduledCheck: Bool { timer?.isValid == true }

    func setLanguage(_ selected: InterfaceLanguage) {
        guard language != selected else { return }
        language = selected
        prefs.set(selected.rawValue, forKey: InterfaceLanguage.preference)
    }

    func setAppearance(_ selected: InterfaceAppearance) {
        guard appearance != selected else { return }
        appearance = selected
        prefs.set(selected.rawValue, forKey: InterfaceAppearance.preference)
        applyAppearance(selected)
    }

    func start() {
        guard !running else { return }
        running = true
        applyAppearance(appearance)
        schedule()
    }

    func stop() {
        running = false
        timer?.invalidate()
        timer = nil
        cancel()
    }

    func setAutomatic(_ enabled: Bool) {
        guard automatic != enabled else { return }
        automatic = enabled
        prefs.set(enabled, forKey: Key.automatic)
        if !enabled, automaticRequest { cancel() }
        schedule()
    }

    func checkNow() { begin(automatic: false) }

    private func cancel() {
        token = nil
        request?.cancel()
        request = nil
        automaticRequest = false
        checking = false
    }

    private func schedule() {
        timer?.invalidate()
        timer = nil
        guard running, automatic, !checking, ReleaseVersion(version) != nil else { return }
        let date = now()
        if var last = prefs.object(forKey: Key.automaticAt) as? Date {
            // A backward clock correction should not postpone checks for months.
            if last > date { last = date; prefs.set(date, forKey: Key.automaticAt) }
            let next = last.addingTimeInterval(Self.interval)
            if next > date {
                let timer = Timer(timeInterval: next.timeIntervalSince(date), repeats: false) { [weak self] _ in
                    MainActor.assumeIsolated { self?.schedule() }
                }
                timer.tolerance = 300
                RunLoop.main.add(timer, forMode: .common)
                self.timer = timer
                return
            }
        }
        begin(automatic: true)
    }

    private func begin(automatic isAutomatic: Bool) {
        guard !checking, ReleaseVersion(version) != nil else { return }
        timer?.invalidate()
        timer = nil
        prefs.set(now(), forKey: Key.automaticAt)
        checking = true
        automaticRequest = isAutomatic
        let id = UUID()
        token = id
        let fetch = lookup
        request = Task { [weak self] in
            let tag: String?
            do {
                let result = try await fetch()
                tag = ReleaseLookup.page(for: result) == nil ? nil : result
            } catch {
                tag = nil
            }
            guard !Task.isCancelled, let self, token == id else { return }
            let date = now()
            if let tag { latestTag = tag }
            failed = tag == nil
            checkedAt = date
            var result: [String: Any] = ["date": date, "failed": failed]
            if let latestTag { result["tag"] = latestTag }
            prefs.set(result, forKey: Key.result)
            token = nil
            request = nil
            automaticRequest = false
            checking = false
            schedule()
        }
    }

    func cancelAndReschedule() {
        cancel()
        schedule()
    }
}

struct GeneralSettings: View {
    @ObservedObject var model: GeneralSettingsModel
    @ViewState private var login: LoginSetting = .unavailable
    @ViewState private var loginError = ""
    @ViewState private var openingFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PanelCard {
                Text(tr("General", "通用")).font(.headline)
                Picker(tr("Appearance", "外观"), selection: Binding(get: { model.appearance }, set: model.setAppearance)) {
                    ForEach(InterfaceAppearance.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker(tr("Interface language", "界面语言"), selection: Binding(get: { model.language }, set: model.setLanguage)) {
                    ForEach(InterfaceLanguage.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if model.launchLanguage != model.language {
                    Text(tr("Quit and reopen Wickwatch to apply the language change.",
                            "退出并重新打开 Wickwatch 后应用语言更改。")).font(.caption).foregroundStyle(.secondary)
                }
            }
            PanelCard {
                Text(tr("At login", "登录时")).font(.headline)
                if login == .externalAgent {
                    Label(tr("Managed by an existing login agent", "由现有登录代理管理"), systemImage: "person.badge.key")
                } else {
                    Toggle(tr("Open Wickwatch at login", "登录时打开 Wickwatch"),
                           isOn: Binding(get: { login == .on || login == .needsApproval }, set: setLogin))
                        .toggleStyle(.switch)
                        .disabled(![LoginSetting.off, .on, .needsApproval].contains(login))
                }
                if let detail = loginDetail { Text(detail).font(.caption).foregroundStyle(.secondary) }
                if login == .needsApproval || login == .externalAgent {
                    Button(tr("Open Login Items…", "打开登录项…")) { SMAppService.openSystemSettingsLoginItems() }
                }
                if !loginError.isEmpty { Text(loginError).font(.caption) }
            }
            PanelCard {
                Text(tr("Updates", "更新")).font(.headline)
                Text(tr("Installed version", "已安装版本") + " · " + (model.version.isEmpty ? "—" : model.version))
                Toggle(tr("Check GitHub daily", "每日检查 GitHub 发布"), isOn: Binding(get: { model.automatic }, set: model.setAutomatic))
                    .toggleStyle(.switch).disabled(ReleaseVersion(model.version) == nil)
                Text(tr("Checks release metadata. You choose when to download and install.", "仅查询发布信息，下载与安装由你决定。"))
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    if model.checking {
                        Button(tr("Cancel check", "取消检查"), action: model.cancelAndReschedule)
                    } else {
                        Button(tr("Check now", "立即检查"), action: model.checkNow).disabled(ReleaseVersion(model.version) == nil)
                    }
                    Button(tr("GitHub Releases…", "GitHub 发布页…")) { open(ReleaseLookup.latestPage) }.buttonStyle(.link)
                }
                if !model.checking, let tag = model.availableTag, let page = ReleaseLookup.page(for: tag) {
                    Button((model.failed ? tr("View last known release ", "查看上次发现的版本 ") : tr("View release ", "查看版本 ")) + tag + "…") { open(page) }
                }
                Text(updateDetail).font(.caption).foregroundStyle(.secondary)
                if let checked = model.checkedAt {
                    Text(tr("Last check", "上次检查") + " · " + checked.formatted()).font(.caption)
                }
                if openingFailed {
                    Text(tr("macOS could not open the browser.", "macOS 未能打开浏览器。")).font(.caption)
                }
            }
        }
        .onAppear { login = LoginSetting.current() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login = LoginSetting.current()
        }
    }

    private var loginDetail: String? {
        switch login {
        case .externalAgent:
            return tr("A per-user login agent already exists. Its configuration controls login startup; check its status or edit it through its existing manager.",
                      "已存在用户登录代理。其配置控制登录启动；可查看其状态，或通过原管理方式进行修改。")
        case .moveToApplications:
            return tr("Install Wickwatch in Applications or your user Applications folder and reopen it there.",
                      "请将 Wickwatch 安装到“应用程序”或用户的 Applications 文件夹，再从该位置打开。")
        case .needsApproval:
            return tr("Registered. Allow Wickwatch in macOS Login Items to finish setup.", "已注册。请在 macOS 登录项中允许 Wickwatch 以完成设置。")
        case .unavailable:
            return tr("macOS could not locate this app as a login service.", "macOS 未能找到本应用的登录服务。")
        case .off, .on: return nil
        }
    }

    private var updateDetail: String {
        if ReleaseVersion(model.version) == nil { return tr("This build has no comparable release version.", "此构建没有可用于比较的发布版本号。") }
        if model.checking { return tr("Checking GitHub…", "正在检查 GitHub…") }
        if model.failed { return tr("The check failed. Try again when GitHub is reachable.", "检查失败。可在能够访问 GitHub 时重试。") }
        if let tag = model.availableTag { return tr("Update available", "有新版本") + " · " + tag }
        if let tag = model.latestTag { return tr("No newer release found", "未发现更新版本") + " · " + tag }
        return tr("Updates have not been checked yet.", "尚未检查过更新。")
    }

    private func setLogin(_ enable: Bool) {
        loginError = ""
        login = LoginSetting.current()
        guard (enable && login == .off) || (!enable && (login == .on || login == .needsApproval)) else { return }
        do {
            if enable { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = error.localizedDescription
        }
        login = LoginSetting.current()
        if login == .needsApproval { loginError = "" }
    }

    private func open(_ page: URL) { openingFailed = !NSWorkspace.shared.open(page) }
}
