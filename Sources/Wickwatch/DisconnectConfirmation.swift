import AppKit
import SwiftUI

/// The presenting task owns both the window and its local event monitor for these five seconds.
typealias ConfirmDisconnect = @MainActor (
    _ theme: WickwatchTheme, _ target: String, _ tick: @escaping (Int) -> Void,
    _ cancel: @escaping () -> Void
) async -> Bool

@MainActor
private final class DisconnectCountdownPanel: NSPanel {
    var onFocusLost: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func resignKey() {
        super.resignKey()
        onFocusLost?()
    }
}

@MainActor
enum DisconnectConfirmation {
    static func show(theme: WickwatchTheme, target: String, tick: @escaping (Int) -> Void,
                     cancel: @escaping () -> Void) async -> Bool {
        // An NSMenu can dispatch its action while its tracking loop still owns keyboard
        // focus. Present in the default mode after that loop returns to the desktop.
        let requested = ContinuousClock.now
        await withCheckedContinuation { (resume: CheckedContinuation<Void, Never>) in
            RunLoop.main.perform(inModes: [.default]) { resume.resume() }
        }
        guard !Task.isCancelled, requested.duration(to: ContinuousClock.now) < .seconds(1),
              let screen = NSScreen.main else { return false }
        let app = NSApplication.shared
        let panel = DisconnectCountdownPanel(contentRect: NSRect(x: 0, y: 0, width: 342, height: 174),
                                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = tr("Disconnect physical display", "断开物理屏")
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let bounds = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: bounds.midX - panel.frame.width / 2,
                                     y: bounds.midY - panel.frame.height / 2))
        var cancelledHere = false
        let dismiss: () -> Void = {
            guard !cancelledHere else { return }
            cancelledHere = true
            cancel()
        }
        func card(_ seconds: Int) -> DisconnectCard {
            DisconnectCard(theme: theme, seconds: seconds, target: target, cancel: dismiss)
        }
        let host = NSHostingView(rootView: card(5))
        panel.contentView = host
        panel.onFocusLost = dismiss
        var held = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            guard panel.isKeyWindow else { return event }
            if event.type == .flagsChanged {
                let next = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                let pressed = !next.subtracting(held).isEmpty
                held = next
                // Releasing the keys used to invoke an assigned shortcut must not dismiss it.
                guard pressed else { return event }
            }
            dismiss()
            return nil
        }
        defer {
            if let monitor { NSEvent.removeMonitor(monitor) }
            panel.onFocusLost = nil
            panel.close()
        }
        guard monitor != nil else { return false }
        // A nonactivating panel can own keyboard focus while another application
        // stays frontmost. Confirm that this specific panel is key before every tick.
        panel.makeKeyAndOrderFront(nil)
        func hasKeyboardFocus() -> Bool {
            panel.isKeyWindow && app.keyWindow === panel
        }
        let clock = ContinuousClock()
        let focusDeadline = clock.now + .milliseconds(500)
        do {
            while !hasKeyboardFocus() {
                guard !cancelledHere, clock.now < focusDeadline else { return false }
                try await Task.sleep(for: .milliseconds(20))
            }
            let start = clock.now
            for elapsed in 0..<5 {
                guard !Task.isCancelled, !cancelledHere, hasKeyboardFocus() else { return false }
                let remaining = 5 - elapsed
                if elapsed > 0 { host.rootView = card(remaining) }
                tick(remaining)
                try await clock.sleep(until: start + .seconds(elapsed + 1))
            }
            return !Task.isCancelled && !cancelledHere && hasKeyboardFocus()
        } catch {
            return false
        }
    }
    /// Invoke the real AppKit menu selector while menu tracking still owns the event.
    /// Smoke checks use just the confirmation UI, never a display-changing backend.
    @MainActor private final class MenuCheckAction: NSObject {
        var selected: (() -> Void)?
        @objc func choose(_ sender: NSMenuItem) { selected?() }
    }

    private static func checkFromMenu(_ perform: @escaping @MainActor () async -> Bool) async -> Bool {
        var run: Task<Bool, Never>?
        let menu = NSMenu()
        let receiver = MenuCheckAction()
        let item = menu.addItem(withTitle: tr("Disconnect physical display", "断开物理屏"),
                                action: #selector(MenuCheckAction.choose(_:)), keyEquivalent: "")
        item.target = receiver
        receiver.selected = {
            run = Task { @MainActor in await perform() }
        }
        let selection = Timer(timeInterval: 0.18, repeats: false) { _ in
            MainActor.assumeIsolated {
                menu.performActionForItem(at: 0)
                menu.cancelTracking()
            }
        }
        RunLoop.main.add(selection, forMode: .eventTracking)
        RunLoop.main.add(selection, forMode: .common)
        withExtendedLifetime(receiver) {
            _ = menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
        selection.invalidate()
        guard let run else { return false }
        return await run.value
    }

    static func checkKeyboardCancellation(theme: WickwatchTheme) async -> Bool {
        var ticks: [Int] = []
        var cancelled = false
        let finished = await checkFromMenu {
            await show(theme: theme, target: "Wickwatch", tick: { seconds in
                ticks.append(seconds)
                guard seconds == 4, let panel = NSApp.keyWindow as? DisconnectCountdownPanel,
                      let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                                 timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: panel.windowNumber, context: nil, characters: "a",
                                                 charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0)
                else { return }
                NSApp.postEvent(key, atStart: true)
            }, cancel: { cancelled = true })
        }
        return !finished && cancelled && ticks == [5, 4]
    }

    /// Observe one complete presentation separately from the keyboard-cancellation smoke check.
    /// Only samples this app's own view; this does not require Screen Recording permission.
    static func checkFullCountdown(theme: WickwatchTheme) async -> Bool {
        var ticks: [Int] = []
        var probes: [Task<CountdownSample?, Never>] = []
        let start = ContinuousClock.now
        let completed = await checkFromMenu {
            await show(theme: theme, target: "Wickwatch", tick: { seconds in
                ticks.append(seconds)
                guard let panel = NSApp.keyWindow as? DisconnectCountdownPanel else { return }
                probes.append(Task { @MainActor [weak panel] in
                    // Let SwiftUI finish the layout transaction for the newly displayed digit.
                    try? await Task.sleep(for: .milliseconds(140))
                    guard let panel, panel.isVisible, panel.isKeyWindow else { return nil }
                    return CountdownSample(panel: panel)
                })
            }, cancel: {})
        }
        var samples: [CountdownSample] = []
        for probe in probes {
            if let sample = await probe.value { samples.append(sample) }
        }
        guard completed, ticks == [5, 4, 3, 2, 1], samples.count == 5,
              start.duration(to: ContinuousClock.now) >= .seconds(5),
              let baseline = samples.first else { return false }
        for (i, sample) in samples.enumerated() where !sample.matches(baseline) {
            print("Countdown moved at \(ticks[i]): frame \(baseline.frame) -> \(sample.frame), bounds \(baseline.bounds) -> \(sample.bounds), static samples changed \(sample.changedPixels(from: baseline))")
            return false
        }
        print("Countdown: one key window, frame \(baseline.frame), stable content and static artwork for all five digits")
        return true
    }

    private struct CountdownSample {
        let frame: CGRect
        let bounds: CGRect
        let window: Int
        let responder: ObjectIdentifier?
        let colors: [UInt8]

        @MainActor init?(panel: NSPanel) {
            guard let host = panel.contentView else { return nil }
            host.layoutSubtreeIfNeeded()
            frame = panel.frame
            bounds = host.bounds
            window = panel.windowNumber
            responder = panel.firstResponder.map(ObjectIdentifier.init)
            // This region contains the static title/target and emblem but excludes the
            // changing numeral/marks and any system focus ring around the cancel button.
            let sampleRect = CGRect(x: bounds.width * 0.52, y: bounds.height * 0.33,
                                    width: bounds.width * 0.41, height: bounds.height * 0.52).integral
            guard let rep = host.bitmapImageRepForCachingDisplay(in: sampleRect) else { return nil }
            host.cacheDisplay(in: sampleRect, to: rep)
            var bytes: [UInt8] = []
            for y in stride(from: 0, to: rep.pixelsHigh, by: 3) {
                for x in stride(from: 0, to: rep.pixelsWide, by: 3) {
                    guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return nil }
                    for channel in [c.redComponent, c.greenComponent, c.blueComponent] {
                        bytes.append(UInt8(clamping: Int((channel * 255).rounded())))
                    }
                }
            }
            guard !bytes.isEmpty, Set(bytes).count > 4 else { return nil }
            colors = bytes
        }

        func changedPixels(from other: Self) -> Int {
            guard colors.count == other.colors.count else { return .max }
            var changed = 0
            for start in stride(from: 0, to: colors.count, by: 3) {
                if (start..<(start + 3)).contains(where: { abs(Int(colors[$0]) - Int(other.colors[$0])) > 8 }) {
                    changed += 1
                }
            }
            return changed
        }

        func matches(_ other: Self) -> Bool {
            frame == other.frame && bounds == other.bounds && window == other.window &&
            responder == other.responder && changedPixels(from: other) <= 3
        }
    }

}

private struct DisconnectCard: View {
    let theme: WickwatchTheme
    let seconds: Int
    let target: String
    let cancel: () -> Void
    @Environment(\.colorScheme) private var scheme

    private var mark: String {
        switch theme {
        case .classic: return "flame.fill"
        case .spongeBob: return "drop.fill"
        case .onePiece: return "location.north.fill"
        case .naruto: return "leaf.fill"
        case .titan: return "shield.lefthalf.filled"
        case .bleach: return "moon.fill"
        }
    }

    var body: some View {
        let palette = PanelPalette(theme: theme, scheme: scheme)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Text(verbatim: "\(seconds)")
                    .font(.system(size: 58, weight: .semibold, design: palette.titleDesign))
                    .monospacedDigit()
                    .foregroundStyle(palette.accent)
                    .accessibilityLabel(tr("\(seconds) seconds", "剩余 \(seconds) 秒"))
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Disconnecting physical display", "即将断开物理屏")).font(.headline)
                    Text(target).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    HStack(spacing: 5) {
                        ForEach(0..<5, id: \.self) { step in
                            Image(systemName: mark)
                                .foregroundStyle(step < seconds ? palette.motif : palette.border.opacity(0.35))
                        }
                    }.font(.caption).accessibilityHidden(true)
                }
                Spacer(minLength: 0)
                Lantern(lit: true, theme: theme)
                    .frame(width: 44, height: 44)
                    .accessibilityHidden(true)
            }
            Divider()
            HStack {
                Text(tr("Press any key to cancel", "按任意键取消")).font(.callout)
                Spacer()
                Button(tr("Cancel", "取消"), action: cancel)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(palette.border) }
        .tint(palette.accent)
    }
}
