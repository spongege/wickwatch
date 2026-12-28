import AppKit
import Carbon.HIToolbox
import SwiftUI

enum GlobalShortcutAction: String, CaseIterable {
    case manual, displayPrivacy, agents, controls

    var title: String {
        switch self {
        case .manual: return tr("Toggle manual session", "切换手动守候")
        case .displayPrivacy: return tr("Toggle physical display disconnect", "切换断开物理屏")
        case .agents: return tr("Toggle Agent watch", "切换 Agent 守候")
        case .controls: return tr("Open controls", "打开控制面板")
        }
    }

    var preference: String { "globalShortcut." + rawValue }
}

enum ShortcutModifiers: String, CaseIterable {
    case controlOption, optionCommand, controlCommand, controlOptionCommand

    var symbols: String {
        switch self {
        case .controlOption: return "⌃⌥"
        case .optionCommand: return "⌥⌘"
        case .controlCommand: return "⌃⌘"
        case .controlOptionCommand: return "⌃⌥⌘"
        }
    }

    var carbon: UInt32 {
        switch self {
        case .controlOption: return UInt32(controlKey | optionKey)
        case .optionCommand: return UInt32(optionKey | cmdKey)
        case .controlCommand: return UInt32(controlKey | cmdKey)
        case .controlOptionCommand: return UInt32(controlKey | optionKey | cmdKey)
        }
    }
}

struct GlobalShortcut: Hashable {
    // Carbon uses virtual (physical) keys. Offer fixed, US-labelled positions, including
    // on non-Latin input sources, without installing a key monitor to record keystrokes.
    static let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ").map { String($0) }
    private static let keyCodes: [String: Int] = [
        "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C, "D": kVK_ANSI_D, "E": kVK_ANSI_E,
        "F": kVK_ANSI_F, "G": kVK_ANSI_G, "H": kVK_ANSI_H, "I": kVK_ANSI_I, "J": kVK_ANSI_J,
        "K": kVK_ANSI_K, "L": kVK_ANSI_L, "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O,
        "P": kVK_ANSI_P, "Q": kVK_ANSI_Q, "R": kVK_ANSI_R, "S": kVK_ANSI_S, "T": kVK_ANSI_T,
        "U": kVK_ANSI_U, "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X, "Y": kVK_ANSI_Y,
        "Z": kVK_ANSI_Z
    ]

    let modifiers: ShortcutModifiers
    let letter: String
    let keyCode: UInt32

    init?(_ modifiers: ShortcutModifiers, _ letter: String) {
        guard let code = Self.keyCodes[letter] else { return nil }
        self.modifiers = modifiers
        self.letter = letter
        keyCode = UInt32(code)
    }

    // The Keyboard settings pane owns reserved system chords. Read its public Carbon
    // snapshot on assignment only, so a shortcut already assigned to macOS stays there.
    func isReservedBySystem() -> Bool {
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr,
              let rows = unmanaged?.takeRetainedValue() as? [[String: Any]] else { return false }
        return rows.contains { entry in
            (entry[kHISymbolicHotKeyEnabled] as? Bool) == true &&
            (entry[kHISymbolicHotKeyCode] as? NSNumber)?.uint32Value == keyCode &&
            (entry[kHISymbolicHotKeyModifiers] as? NSNumber)?.uint32Value == modifiers.carbon
        }
    }

    var title: String { modifiers.symbols + letter }
    var preferenceValue: String { modifiers.rawValue + ":" + letter }

    static func saved(for action: GlobalShortcutAction, in prefs: UserDefaults) -> Self? {
        // Absence means a pre-shortcuts installation. "off" is an explicit user opt-out.
        guard let value = prefs.object(forKey: action.preference) else {
            switch action {
            case .manual: return Self(.controlOptionCommand, "K")
            case .displayPrivacy: return Self(.controlOptionCommand, "D")
            case .agents, .controls: return nil
            }
        }
        guard let string = value as? String else { return nil }
        let fields = string.split(separator: ":", omittingEmptySubsequences: false)
        guard fields.count == 2, let mods = ShortcutModifiers(rawValue: String(fields[0])) else { return nil }
        return Self(mods, String(fields[1]))
    }
}

private let wickwatchHotKeySignature: OSType = 0x576B5768 // WkWh

// Held by the registration owner. Weak ownership keeps Carbon callbacks from retaining
// the application model after stop, including when AppKit delivers a queued event.
private final class ShortcutDelivery {
    weak var owner: GlobalShortcuts?
}

private let deliverShortcut: EventHandlerUPP = { _, event, userData in
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }
    var key = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                   nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
    guard status == noErr, key.signature == wickwatchHotKeySignature else { return OSStatus(eventNotHandledErr) }
    let delivery = Unmanaged<ShortcutDelivery>.fromOpaque(userData).takeUnretainedValue()
    let kind = GetEventKind(event)
    return MainActor.assumeIsolated {
        guard let owner = delivery.owner, owner.receive(id: key.id, kind: kind) else {
            return OSStatus(eventNotHandledErr)
        }
        return noErr
    }
}

@MainActor
final class GlobalShortcuts: ObservableObject {
    private struct Registration {
        let id: UInt32
        let token: EventHotKeyRef
    }

    @Published private(set) var shortcuts: [GlobalShortcutAction: GlobalShortcut] = [:]
    @Published private(set) var errors: [GlobalShortcutAction: String] = [:]
    private let prefs: UserDefaults
    private let perform: (GlobalShortcutAction) -> Void
    private let delivery = ShortcutDelivery()
    private var handler: EventHandlerRef?
    private var registrations: [GlobalShortcutAction: Registration] = [:]
    private var held = Set<UInt32>()
    // All registry instances share Carbon's application dispatcher (including test instances).
    private static var nextID: UInt32 = 0
    private var running = false

    init(prefs: UserDefaults, perform: @escaping (GlobalShortcutAction) -> Void) {
        self.prefs = prefs
        self.perform = perform
        for action in GlobalShortcutAction.allCases { shortcuts[action] = GlobalShortcut.saved(for: action, in: prefs) }
        delivery.owner = self
    }

    private struct CleanupPayload: @unchecked Sendable {
        let tokens: [EventHotKeyRef]
        let handler: EventHandlerRef?
        let context: ShortcutDelivery

        func run() {
            for token in tokens { UnregisterEventHotKey(token) }
            if let handler { RemoveEventHandler(handler) }
            withExtendedLifetime(context) {}
        }
    }

    // The UI owner calls stop on termination. This fallback also releases the raw
    // callback context and Carbon references if an owning UI or test is discarded.
    deinit {
        let payload = CleanupPayload(tokens: registrations.values.map(\.token), handler: handler, context: delivery)
        if Thread.isMainThread { payload.run() }
        else { DispatchQueue.main.async { payload.run() } }
    }

    func start() {
        guard !running else { return }
        running = true
        var owners: [GlobalShortcut: GlobalShortcutAction] = [:]
        for action in GlobalShortcutAction.allCases {
            guard let shortcut = shortcuts[action] else { continue }
            // Older or externally edited preferences may contain duplicates. The first
            // stored action owns this key even if macOS temporarily blocks registration.
            if let owner = owners[shortcut] {
                errors[action] = conflictMessage(for: owner)
            } else {
                owners[shortcut] = action
                if register(shortcut, for: action) { errors[action] = nil }
            }
        }
    }

    func stop() {
        running = false
        for binding in registrations.values { UnregisterEventHotKey(binding.token) }
        registrations.removeAll()
        held.removeAll()
        removeUnusedHandler()
    }

    // Reserve the replacement before releasing the old key. If another app owns the
    // combination, both the previous registration and the user's saved choice survive.
    @discardableResult
    func assign(_ shortcut: GlobalShortcut?, to action: GlobalShortcutAction) -> Bool {
        if let shortcut {
            if let owner = GlobalShortcutAction.allCases.first(where: { $0 != action && shortcuts[$0] == shortcut }) {
                errors[action] = conflictMessage(for: owner)
                return false
            }
            if running && (shortcuts[action] != shortcut || registrations[action] == nil) {
                guard register(shortcut, for: action) else { return false }
            }
        } else {
            removeRegistration(for: action)
            removeUnusedHandler()
        }
        if shortcuts[action] != shortcut { shortcuts[action] = shortcut }
        if errors[action] != nil { errors[action] = nil }
        prefs.set(shortcut?.preferenceValue ?? "off", forKey: action.preference)
        return true
    }

    private func conflictMessage(for owner: GlobalShortcutAction) -> String {
        tr("Already assigned to ", "该组合已分配给") + owner.title
    }

    private func register(_ shortcut: GlobalShortcut, for action: GlobalShortcutAction) -> Bool {
        if shortcut.isReservedBySystem() {
            errors[action] = tr("This shortcut is assigned to macOS.", "该快捷键已分配给 macOS。")
            return false
        }
        guard installHandler() else {
            errors[action] = tr("macOS could not start shortcut handling.", "macOS 未能启用快捷键。")
            return false
        }
        Self.nextID &+= 1
        let id = Self.nextID
        var token: EventHotKeyRef?
        let hotKey = EventHotKeyID(signature: wickwatchHotKeySignature, id: id)
        let result = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers.carbon, hotKey,
                                         GetEventDispatcherTarget(), OptionBits(kEventHotKeyExclusive), &token)
        guard result == noErr, let token else {
            errors[action] = result == eventHotKeyExistsErr
                ? tr("This shortcut is already in use.", "该快捷键已被占用。")
                : tr("macOS could not register this shortcut.", "macOS 未能注册这个快捷键。")
            removeUnusedHandler()
            return false
        }
        removeRegistration(for: action)
        registrations[action] = Registration(id: id, token: token)
        return true
    }

    func registeredID(for action: GlobalShortcutAction) -> UInt32? {
        guard let binding = registrations[action] else { return nil }
        return binding.id
    }

    // Registers only the two Carbon hot-key event kinds, on the main application dispatcher.
    private func installHandler() -> Bool {
        if handler != nil { return true }
        let events = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                      EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        return InstallEventHandler(GetEventDispatcherTarget(), deliverShortcut, events.count, events,
                                   Unmanaged.passUnretained(delivery).toOpaque(), &handler) == noErr
    }

    private func removeRegistration(for action: GlobalShortcutAction) {
        if let old = registrations.removeValue(forKey: action) {
            UnregisterEventHotKey(old.token)
            held.remove(old.id)
        }
    }

    private func removeUnusedHandler() {
        if registrations.isEmpty, let handler {
            RemoveEventHandler(handler)
            self.handler = nil
        }
    }

    func receive(id: UInt32, kind: UInt32) -> Bool {
        guard let action = registrations.first(where: { $0.value.id == id })?.key else { return false }
        switch kind {
        case UInt32(kEventHotKeyPressed):
            if held.insert(id).inserted { perform(action) }
        case UInt32(kEventHotKeyReleased):
            held.remove(id)
        default:
            return false
        }
        return true
    }
}

struct GlobalShortcutSettings: View {
    @ObservedObject var shortcuts: GlobalShortcuts

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("Global shortcuts", "全局快捷键")).font(.headline)
            ForEach(GlobalShortcutAction.allCases, id: \.self) { action in
                HStack {
                    Text(action.title)
                    Spacer()
                    Menu {
                        Button(tr("Off", "关闭")) { shortcuts.assign(nil, to: action) }
                        Divider()
                        ForEach(ShortcutModifiers.allCases, id: \.self) { modifiers in
                            Menu(modifiers.symbols) {
                                ForEach(GlobalShortcut.letters, id: \.self) { letter in
                                    if let key = GlobalShortcut(modifiers, letter) {
                                        Button {
                                            shortcuts.assign(key, to: action)
                                        } label: {
                                            if key == shortcuts.shortcuts[action] {
                                                Label(key.title, systemImage: "checkmark")
                                            } else {
                                                Text(key.title)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    } label: {
                        Text(shortcuts.shortcuts[action]?.title ?? tr("Off", "关闭"))
                            .font(.system(.body, design: .monospaced))
                    }
                    .fixedSize()
                    .accessibilityLabel(action.title)
                    .accessibilityValue(shortcuts.shortcuts[action]?.title ?? tr("Off", "关闭"))
                }
                if let failure = shortcuts.errors[action] {
                    Label(failure, systemImage: "exclamationmark.triangle").font(.caption)
                }
            }
            Text(tr("Letters use US keyboard positions.", "字母键使用美式键盘位置。"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
