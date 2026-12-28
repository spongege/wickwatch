import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI

struct ConnectView: View {
    @Environment(\.panelPalette) private var palette
    @Bindable var form: PanelInputs
    let prefs: UserDefaults
    @ObservedObject var webRemote: WebRemoteController
    @ViewState private var failed = false
    @ViewState private var webCopied = false
    @ViewState private var browserCommandCopied = false
    @ViewState private var qrImage: NSImage?
    @ViewState private var webQRImage: NSImage?
    @ViewState private var screenSharingListening: Bool?

    private var preferredWebHost: String? {
        if let selected = form.sharingAddresses.selected?.url.host,
           !selected.hasSuffix(".local") {
            return selected
        }
        // Prefer a routable IPv4 LAN/VPN address for iPhone Safari reliability.
        if let ipv4 = form.sharingAddresses.choices.first(where: {
            guard let h = $0.url.host else { return false }
            return !h.hasSuffix(".local") && !h.contains(":")
        })?.url.host {
            return ipv4
        }
        return form.sharingAddresses.selected?.url.host
    }

    var body: some View {
        // 1. Zero-config built-in Mobile / Browser Direct Access
        PanelCard {
            HStack {
                Label(tr("Direct browser remote", "手机 / 浏览器直连"), systemImage: "iphone.gen3")
                    .font(.headline)
                Spacer()
                if webRemote.isRunning {
                    HStack(spacing: 4) {
                        Circle().fill(palette.positive).frame(width: 6, height: 6)
                        Text(webRemote.connectedCount > 0
                             ? tr("\(webRemote.connectedCount) connected", "已连 \(webRemote.connectedCount) 台")
                             : tr("Ready :\(webRemote.boundPort)", "就绪 :\(webRemote.boundPort)"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.positive)
                    }
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(palette.positive.opacity(0.14), in: Capsule())
                }
                Toggle("", isOn: Binding(
                    get: { webRemote.isRunning },
                    set: { enabled in
                        webRemote.setEnabled(enabled)
                        updateWebQR()
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            Text(tr("Open directly in iPhone Safari or any browser on the same Wi-Fi/VPN — no app, certificate, or Python setup needed.",
                    "同一 Wi-Fi / VPN 下用 iPhone 相机扫码或 Safari 直接打开控制 Mac，无需装 App、无需装证书、无需额外配置。"))
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            // Live permission indicators
            HStack(spacing: 8) {
                PermissionChip(
                    title: tr("Screen Recording", "屏幕录制"),
                    granted: webRemote.hasScreenPermission,
                    action: webRemote.requestScreenPermission
                )
                PermissionChip(
                    title: tr("Control Input", "远程操控"),
                    granted: webRemote.hasInputPermission,
                    action: webRemote.requestInputPermission
                )
            }

            if webRemote.isRunning {
                Divider()
                if let host = preferredWebHost,
                   let plainURL = webRemote.url(for: host, includeToken: false) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(plainURL.absoluteString)
                                .font(.system(.callout, design: .monospaced).weight(.medium))
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)

                            HStack(spacing: 6) {
                                Text(tr("PIN", "访问码"))
                                    .font(.caption).foregroundStyle(.secondary)
                                Text(webRemote.pin)
                                    .font(.system(.callout, design: .monospaced).weight(.bold))
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                                    .textSelection(.enabled)
                                Button {
                                    webRemote.regenerateCredentials()
                                    updateWebQR()
                                } label: {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                        .font(.caption)
                                }
                                .buttonStyle(.borderless)
                                .help(tr("Generate a new PIN and QR token", "重新生成 6 位访问码与二维码"))
                            }

                            HStack(spacing: 6) {
                                Button {
                                    NSPasteboard.general.clearContents()
                                    webCopied = NSPasteboard.general.setString(plainURL.absoluteString, forType: .string)
                                } label: {
                                    Label(webCopied ? tr("Copied", "已复制") : tr("Copy URL", "复制网址"),
                                          systemImage: webCopied ? "checkmark" : "doc.on.doc")
                                }
                                .controlSize(.small)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        if let webQRImage {
                            VStack(spacing: 3) {
                                Image(nsImage: webQRImage)
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: 86, height: 86)
                                    .padding(6)
                                    .background(.white, in: RoundedRectangle(cornerRadius: 8))
                                Text(tr("Scan to open", "微信/相机扫码"))
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    Text(tr("Connect to Wi-Fi or VPN and click Refresh below to show a reachable URL.",
                            "请连接 Wi-Fi 或 VPN 后点击下方刷新获取局域网网址。"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            if !webRemote.errorMessage.isEmpty {
                Label(webRemote.errorMessage, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(palette.caution)
            }
        }
        .task(id: webCopied) {
            guard webCopied else { return }
            do { try await Task.sleep(for: .seconds(2)); webCopied = false } catch { }
        }

        // 2. Native macOS Screen Sharing (VNC)
        PanelCard {
            HStack {
                Text(tr("macOS Screen Sharing (VNC)", "系统屏幕共享 (VNC)")).font(.headline)
                Spacer()
                if let listening = screenSharingListening {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(listening ? palette.positive : palette.caution)
                            .frame(width: 6, height: 6)
                        Text(listening
                             ? tr("Sharing :5900", "共享已就绪 :5900")
                             : tr("Sharing off", "共享未开启"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(listening ? palette.positive : palette.caution)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background((listening ? palette.positive : palette.caution).opacity(0.12), in: Capsule())
                }
                Button(action: refresh) {
                    Label(tr("Refresh", "刷新"), systemImage: "arrow.clockwise")
                }.buttonStyle(.borderless).controlSize(.small)
                .help(tr("Refresh sharing addresses", "刷新共享地址"))
            }
            if let selected = form.sharingAddresses.selected {
                Picker(tr("Address", "地址"), selection: Binding(get: { form.sharingAddresses.selected?.url }, set: { url in
                    if let url {
                        form.selectSharingAddress(url, prefs: prefs)
                        updateWebQR()
                    }
                })) {
                    ForEach(form.sharingAddresses.choices) { choice in
                        Text(verbatim: "\(choice.source) · \(choice.url.host ?? choice.url.absoluteString)").tag(Optional(choice.url))
                    }
                }.pickerStyle(.menu)
                Text(selected.url.absoluteString).font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button { form.copied = selected.copy(to: .general) } label: {
                        Label(form.copied ? tr("Copied", "已复制") : tr("Copy VNC", "复制 VNC 地址"),
                              systemImage: form.copied ? "checkmark" : "doc.on.doc")
                    }
                    Button {
                        qrImage = selected.qrCode()
                        form.qr = true
                    } label: {
                        Label(tr("QR code", "二维码"), systemImage: "qrcode")
                    }
                    .popover(isPresented: $form.qr) {
                        VStack(alignment: .leading, spacing: 8) {
                            if let qrImage {
                                Text(tr("Screen sharing address", "屏幕共享地址")).font(.headline)
                                Image(nsImage: qrImage).interpolation(.none).resizable()
                                    .frame(width: 150, height: 150)
                                    .padding(12).background(.white)
                                    .accessibilityLabel(selected.url.absoluteString)
                            } else {
                                Text(tr("Could not generate a QR code. Use Copy address.", "无法生成二维码，请使用「复制地址」。"))
                            }
                        }
                        .padding(14)
                        .background(palette.card)
                    }
                    Spacer()
                    Button(tr("Sharing settings…", "共享设置…")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Sharing-Settings.extension") {
                            failed = !NSWorkspace.shared.open(url)
                        }
                    }.buttonStyle(.link).font(.caption)
                }.controlSize(.small)
                if let host = selected.url.host, let command = Self.browserCommand(for: host) {
                    Button {
                        NSPasteboard.general.clearContents()
                        browserCommandCopied = NSPasteboard.general.setString(command, forType: .string)
                    } label: {
                        Label(browserCommandCopied ? tr("Bridge command copied", "已复制桥接命令") :
                                tr("Copy optional VNC bridge command", "复制可选 VNC 桥接命令"),
                              systemImage: browserCommandCopied ? "checkmark" : "terminal")
                    }.buttonStyle(.link).font(.caption)
                    .onChange(of: selected.url) { browserCommandCopied = false }
                    .task(id: browserCommandCopied) {
                        guard browserCommandCopied else { return }
                        do { try await Task.sleep(for: .seconds(2)); browserCommandCopied = false } catch { }
                    }
                }
            } else {
                Text(tr("No sharing address found. Connect to a network and refresh.",
                        "未找到共享地址。请连接网络后刷新。")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            webRemote.refreshPermissions()
        }
        .onChange(of: form.qr) { if !form.qr { qrImage = nil } }
        .task(id: form.copied) {
            guard form.copied else { return }
            do { try await Task.sleep(for: .seconds(2)); form.copied = false } catch { }
        }

        // 3. Connect outward to another Mac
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

    static func browserCommand(for host: String) -> String? {
        guard RemoteAddress.url(host: host) != nil else { return nil }
        return "python3 Tools/Browser/install.py --connect '" + host + "'"
    }

    private func refresh() {
        form.refreshSharingAddresses(Mac.sharingAddresses(), prefs: prefs)
        webRemote.refreshPermissions()
        updateWebQR()
        Task.detached(priority: .utility) {
            let active = ScreenSharingProbe.isListeningOnLoopback()
            await MainActor.run { screenSharingListening = active }
        }
    }

    private func updateWebQR() {
        guard webRemote.isRunning,
              let host = preferredWebHost,
              let qrURL = webRemote.url(for: host, includeToken: true) else {
            webQRImage = nil
            return
        }
        webQRImage = SharingAddress(url: qrURL, source: "Web").qrCode()
    }

    private func connect() {
        if let url = RemoteAddress.url(host: form.host) {
            failed = !NSWorkspace.shared.open(url)
            if !failed { prefs.set(form.host, forKey: "lastHost") }
        }
    }
}

private struct PermissionChip: View {
    @Environment(\.panelPalette) private var palette
    let title: String
    let granted: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 10.5))
                Text(granted ? title : title + tr(" · Grant", " · 去授权"))
                    .font(.system(size: 10.5, weight: .medium))
            }
            .foregroundStyle(granted ? palette.positive : palette.caution)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background((granted ? palette.positive : palette.caution).opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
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
