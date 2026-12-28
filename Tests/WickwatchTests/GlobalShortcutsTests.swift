import AppKit
import Carbon.HIToolbox
import Testing
@testable import Wickwatch

struct GlobalShortcutsTests {
    @Test @MainActor func legacyDefaultOptOutAndInvalidPreferences() throws {
        let suite = "Wickwatch.hotkey.tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        #expect(GlobalShortcut.saved(for: .manual, in: prefs)?.title == "⌃⌥⌘K")
        #expect(GlobalShortcut.saved(for: .displayPrivacy, in: prefs) == nil)
        prefs.set(GlobalShortcut(.optionCommand, "G")?.preferenceValue, forKey: GlobalShortcutAction.displayPrivacy.preference)
        #expect(GlobalShortcut.saved(for: .displayPrivacy, in: prefs)?.title == "⌥⌘G")
        #expect(GlobalShortcut.saved(for: .agents, in: prefs) == nil)
        #expect(GlobalShortcut.saved(for: .controls, in: prefs) == nil)
        let shortcuts = GlobalShortcuts(prefs: prefs) { _ in }
        #expect(shortcuts.assign(nil, to: .manual))
        #expect(GlobalShortcut.saved(for: .manual, in: prefs) == nil)
        #expect(shortcuts.assign(nil, to: .displayPrivacy))
        #expect(GlobalShortcut.saved(for: .displayPrivacy, in: prefs) == nil)
        for value in ["controlOptionCommand:", "unrecognized:m", "controlOptionCommand:AB", "controlOptionCommand:K:"] {
            prefs.set(value, forKey: GlobalShortcutAction.manual.preference)
            #expect(GlobalShortcut.saved(for: .manual, in: prefs) == nil)
        }
        prefs.set(true, forKey: GlobalShortcutAction.manual.preference)
        #expect(GlobalShortcut.saved(for: .manual, in: prefs) == nil)
    }

    @Test @MainActor func preferencesRejectDuplicateAndPreserveThePriorAction() throws {
        let suite = "Wickwatch.hotkey.tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let shortcuts = GlobalShortcuts(prefs: prefs) { _ in }
        let own = try #require(GlobalShortcut(.optionCommand, "Q"))
        let duplicate = try #require(GlobalShortcut(.controlOptionCommand, "K"))
        #expect(shortcuts.assign(own, to: .agents))
        #expect(!shortcuts.assign(duplicate, to: .agents))
        #expect(shortcuts.errors[.agents] != nil)
        #expect(shortcuts.shortcuts[.agents] == own)
        #expect(GlobalShortcut.saved(for: .agents, in: prefs) == own)
        #expect(shortcuts.assign(nil, to: .manual))
        #expect(shortcuts.assign(duplicate, to: .agents))
        #expect(shortcuts.errors[.agents] == nil)
        let restored = GlobalShortcuts(prefs: prefs) { _ in }
        #expect(restored.shortcuts[.manual] == nil)
        #expect(restored.shortcuts[.agents] == duplicate)
    }

    @Test @MainActor func temporarilyUnavailableSavedKeyKeepsItsOwnerAcrossRestart() throws {
        _ = NSApplication.shared
        let name = "Wickwatch.hotkey.tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: name))
        let blockerPrefs = try #require(UserDefaults(suiteName: name + ".blocker"))
        defer {
            prefs.removePersistentDomain(forName: name)
            blockerPrefs.removePersistentDomain(forName: name + ".blocker")
        }
        blockerPrefs.set("off", forKey: GlobalShortcutAction.manual.preference)
        blockerPrefs.set("off", forKey: GlobalShortcutAction.displayPrivacy.preference)
        prefs.set("off", forKey: GlobalShortcutAction.displayPrivacy.preference)
        let blocker = GlobalShortcuts(prefs: blockerPrefs) { _ in }
        blocker.start()
        defer { blocker.stop() }
        let available = GlobalShortcut.letters.compactMap { GlobalShortcut(.controlOptionCommand, $0) }
        let key = try #require(available.first { blocker.assign($0, to: .controls) })
        // Simulate a preexisting duplicate in the plist plus an external registry
        // holding the key at startup, so neither desired action can register it yet.
        prefs.set(key.preferenceValue, forKey: GlobalShortcutAction.manual.preference)
        prefs.set(key.preferenceValue, forKey: GlobalShortcutAction.agents.preference)
        let registry = GlobalShortcuts(prefs: prefs) { _ in }
        registry.start()
        defer { registry.stop() }
        #expect(registry.registeredID(for: .manual) == nil)
        #expect(registry.registeredID(for: .agents) == nil)
        #expect(registry.errors[.agents]?.contains(GlobalShortcutAction.manual.title) == true)
        let fallback = try #require(available.first { $0 != key && registry.assign($0, to: .controls) })
        let priorID = try #require(registry.registeredID(for: .controls))

        blocker.stop()
        #expect(!registry.assign(key, to: .controls))
        #expect(registry.registeredID(for: .controls) == priorID)
        #expect(GlobalShortcut.saved(for: .controls, in: prefs) == fallback)
        registry.stop()
        registry.start()
        #expect(registry.registeredID(for: .manual) != nil)
        #expect(registry.registeredID(for: .agents) == nil)
        #expect(registry.errors[.agents]?.contains(GlobalShortcutAction.manual.title) == true)
    }

    @Test @MainActor func realRegistrationsRejectConflictsAndReleaseOnStop() throws {
        _ = NSApplication.shared
        let suite = "Wickwatch.hotkey.tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        prefs.set("off", forKey: GlobalShortcutAction.manual.preference)
        prefs.set("off", forKey: GlobalShortcutAction.displayPrivacy.preference)
        var fired = [GlobalShortcutAction]()
        let first = GlobalShortcuts(prefs: prefs) { fired.append($0) }
        let other = GlobalShortcuts(prefs: prefs) { _ in }
        defer { first.stop(); other.stop() }
        first.start()
        other.start()
        #expect(first.registeredID(for: .manual) == nil)

        // Reserve two available combinations for the duration of the test. This avoids
        // assuming that a particular global shortcut on the test Mac is unused.
        let candidates = try GlobalShortcut.letters.reversed().map { try #require(GlobalShortcut(.controlOptionCommand, $0)) }
        let key = try #require(candidates.first { first.assign($0, to: .agents) })
        let fallback = try #require(candidates.first { $0 != key && other.assign($0, to: .controls) })
        #expect(!other.assign(key, to: .controls))
        #expect(other.errors[.controls] != nil)
        #expect(other.shortcuts[.controls] == fallback)
        let id = try #require(first.registeredID(for: .agents))
        let down = UInt32(kEventHotKeyPressed), up = UInt32(kEventHotKeyReleased)
        #expect(first.receive(id: id, kind: down))
        #expect(first.receive(id: id, kind: down))
        #expect(fired == [.agents])
        #expect(first.receive(id: id, kind: up))
        #expect(first.receive(id: id, kind: down))
        #expect(fired == [.agents, .agents])
        first.stop()
        #expect(!first.receive(id: id, kind: down))
        #expect(other.assign(key, to: .controls))
        #expect(other.errors[.controls] == nil)
        other.stop()
        first.start()
        #expect(first.registeredID(for: .agents) != nil)
    }
}
