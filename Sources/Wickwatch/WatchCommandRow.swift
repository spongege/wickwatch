import AppKit
import SwiftUI

extension WatchCommand {
    @MainActor @discardableResult
    static func copy(_ text: String, to target: NSPasteboard? = nil) -> Bool {
        let pasteboard = target ?? .general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
}

struct WatchCommandRow: View {
    let command: WatchCommand?
    var unavailable: String? = nil
    var offersExamples = true
    @Environment(\.panelPalette) private var palette
    @ViewState private var lastCopy: String?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "terminal")
                .foregroundStyle(palette.accent)
                .accessibilityHidden(true)
            if let command {
                Text(verbatim: "Wickwatch " + command.argumentsText)
                    .font(.system(.caption, design: .monospaced))
                    .fixedSize(horizontal: false, vertical: true)
                    .help(command.shellCommand)
            } else if let unavailable {
                Text(unavailable)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 2)
            Button {
                guard let command else { return }
                copy(command.shellCommand)
            } label: {
                let copied = lastCopy != nil && lastCopy == command?.shellCommand
                Label(copied ? tr("Copied", "已复制") : tr("Copy command", "复制命令"),
                      systemImage: copied ? "checkmark" : "doc.on.doc")
                    .fixedSize()
            }
            .controlSize(.small)
            .disabled(command == nil)
            .accessibilityIdentifier("copy-current-watch-command")
            if offersExamples {
                Menu {
                    Button(tr("Run a command", "随命令守候")) { copyExample("--run swift test") }
                    Button(tr("Watch a process", "守候已有进程")) { copyExample("--wait-pid 12345") }
                    Button(tr("Watch for 30 minutes", "守候 30 分钟")) { copyExample("--for 30m") }
                    Divider()
                    Button(tr("Restore displays", "恢复物理屏")) { copyExample("--restore-displays") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(tr("Copy a command example", "复制命令示例"))
                .help(tr("Copy a command example", "复制命令示例"))
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(palette.selection.opacity(0.55), in: RoundedRectangle(cornerRadius: palette.controlRadius))
        .overlay {
            RoundedRectangle(cornerRadius: palette.controlRadius)
                .strokeBorder(palette.border.opacity(0.6), lineWidth: 0.6)
                .allowsHitTesting(false)
        }
        .task(id: lastCopy) {
            guard lastCopy != nil else { return }
            do { try await Task.sleep(for: .seconds(2)); lastCopy = nil } catch { }
        }
    }

    private func copy(_ value: String) {
        if WatchCommand.copy(value) { lastCopy = value }
    }

    private func copyExample(_ arguments: String) {
        copy(WatchCommand.shellCommand(argumentsText: arguments))
    }
}
