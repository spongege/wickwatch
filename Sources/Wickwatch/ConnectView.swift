import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI

struct ConnectView: View {
    @Bindable var form: PanelInputs
    let prefs: UserDefaults
    @ViewState private var failed = false
    @ViewState private var qrImage: NSImage?

    var body: some View {
        PanelCard {
            HStack {
                Text(tr("Reach this Mac", "连接到这台 Mac")).font(.headline)
                Spacer()
                Button(action: refresh) {
                    Label(tr("Refresh", "刷新"), systemImage: "arrow.clockwise")
                }.buttonStyle(.borderless).controlSize(.small)
                .help(tr("Refresh sharing addresses", "刷新共享地址"))
            }
            if let selected = form.sharingAddresses.selected {
                Picker(tr("Address", "地址"), selection: Binding(get: { form.sharingAddresses.selected?.url }, set: { url in
                    if let url { form.selectSharingAddress(url, prefs: prefs) }
                })) {
                    ForEach(form.sharingAddresses.choices) { choice in
                        Text(verbatim: "\(choice.source) · \(choice.url.host ?? choice.url.absoluteString)").tag(Optional(choice.url))
                    }
                }.pickerStyle(.menu)
                Text(selected.url.absoluteString).font(.system(.body, design: .monospaced))
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button { form.copied = selected.copy(to: .general) } label: {
                        Label(form.copied ? tr("Copied", "已复制") : tr("Copy address", "复制地址"),
                              systemImage: form.copied ? "checkmark" : "doc.on.doc")
                    }
                    Button {
                        qrImage = selected.qrCode()
                        form.qr = true
                    } label: {
                        Label(tr("QR code", "二维码"), systemImage: "qrcode")
                    }
                    .popover(isPresented: $form.qr) {
                        if let qrImage {
                            Image(nsImage: qrImage).interpolation(.none).resizable().frame(width: 150, height: 150)
                                .padding(18).background(.white).accessibilityLabel(selected.url.absoluteString)
                        } else {
                            Text(tr("Could not generate a QR code. Use Copy address.", "无法生成二维码，请使用「复制地址」。")).padding()
                        }
                    }
                }.controlSize(.small)
            } else {
                Text(tr("No sharing address found. Connect to a network and refresh.",
                        "未找到共享地址。请连接网络后刷新。")).font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            Text(tr("Enable Screen Sharing and choose allowed users in macOS. Connect over the same LAN or VPN.",
                    "在系统设置中启用「屏幕共享」并选择允许访问的用户。连接设备需在同一局域网或 VPN 中。"))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(tr("Open Sharing settings…", "打开共享设置…")) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Sharing-Settings.extension") {
                    failed = !NSWorkspace.shared.open(url)
                }
            }.buttonStyle(.link).font(.caption)
        }
        .onAppear(perform: refresh)
        .onChange(of: form.qr) { if !form.qr { qrImage = nil } }
        .task(id: form.copied) {
            guard form.copied else { return }
            do { try await Task.sleep(for: .seconds(2)); form.copied = false } catch { }
        }
        PanelCard {
            Text(tr("Connect to another Mac", "连接另一台 Mac")).font(.headline)
            HStack {
                TextField(tr("Hostname or IP address", "主机名或 IP 地址"), text: $form.host)
                    .textFieldStyle(.roundedBorder).onSubmit(connect)
                Button(tr("Connect", "连接"), action: connect).disabled(RemoteAddress.url(host: form.host) == nil)
            }
            if failed {
                Label(tr("macOS could not open the requested app.", "macOS 未能打开对应应用。"), systemImage: "exclamationmark.triangle")
                    .font(.caption)
            }
        }
    }

    private func refresh() {
        form.refreshSharingAddresses(Mac.sharingAddresses(), prefs: prefs)
    }

    private func connect() {
        if let url = RemoteAddress.url(host: form.host) {
            failed = !NSWorkspace.shared.open(url)
            if !failed { prefs.set(form.host, forKey: "lastHost") }
        }
    }
}

extension SharingAddress {
    func copy(to pasteboard: NSPasteboard) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(url.absoluteString, forType: .string)
    }

    func qrCode() -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        guard let output = filter.outputImage?.transformed(by: .init(scaleX: 6, y: 6)),
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}

extension PanelInputs {
    func refreshSharingAddresses(_ choices: [SharingAddress], prefs: UserDefaults) {
        let preferred = sharingAddresses.selected?.url ?? prefs.string(forKey: "sharingAddress").flatMap(URL.init(string:))
        sharingAddresses = SharingAddresses(choices: choices, preferred: preferred)
        copied = false
        qr = false
    }

    func selectSharingAddress(_ url: URL, prefs: UserDefaults) {
        guard let choice = sharingAddresses.choices.first(where: { $0.url == url }) else { return }
        sharingAddresses.selected = choice
        prefs.set(url.absoluteString, forKey: "sharingAddress")
        copied = false
        qr = false
    }
}
