import AppKit
import CoreImage
import Darwin
import Foundation
import Testing
@testable import Wickwatch

struct SharingAddressTests {
    private let active = UInt32(IFF_UP | IFF_RUNNING)

    private func interface(_ host: String, device: String = "en0", flags: UInt32? = nil) -> InterfaceAddress {
        InterfaceAddress(device: device, host: host, flags: flags ?? active)
    }

    @Test @MainActor func browserSetupUsesAFixedValidatedDestination() {
        #expect(ConnectView.browserCommand(for: "studio.local") == "python3 Tools/Browser/install.py --connect 'studio.local'")
        #expect(ConnectView.browserCommand(for: "[fd12::3]") == "python3 Tools/Browser/install.py --connect '[fd12::3]'")
        #expect(ConnectView.browserCommand(for: "host'; echo unexpected") == nil)
        #expect(ConnectView.browserCommand(for: "user@host") == nil)
    }

    @Test func includesLANAndTunnelAddressesWithFriendlySources() {
        let interfaces = [interface("fd12::3", device: "utun4"), interface("192.168.2.10"),
                          interface("100.64.1.3", device: "utun4"), interface("2001:db8::3")]
        let choices = SharingAddresses.choices(localName: "desk", interfaces: interfaces, labels: ["en0": "Wi-Fi"])
        #expect(choices.map(\.url.absoluteString) == ["vnc://desk.local", "vnc://192.168.2.10", "vnc://100.64.1.3",
                                                       "vnc://[2001:db8::3]", "vnc://[fd12::3]"])
        #expect(choices[1].source == "Wi-Fi (en0)")
        #expect(choices[2].source.contains("utun4"))
    }

    @Test func omitsUnshareableAddressesAndInactiveInterfaces() {
        let invalid = ["0.0.0.0", "127.0.0.2", "169.254.8.6", "224.0.0.1", "255.255.255.255",
                       "::", "::1", "fe80::1", "fe80::1%en0", "ff02::1", "::ffff:127.0.0.1", "not-an-IP"]
        var interfaces = invalid.map { interface($0) }
        interfaces += [interface("10.0.0.1", flags: UInt32(IFF_UP)),
                       interface("10.0.0.2", flags: UInt32(IFF_RUNNING)),
                       interface("10.0.0.3", flags: active | UInt32(IFF_LOOPBACK))]
        #expect(SharingAddresses.choices(localName: nil, interfaces: interfaces, labels: [:]).isEmpty)
    }

    @Test func stableDeduplicationAndRefreshSelection() throws {
        let inputs = [interface("fd32:0:0:0:0:0:0:1"), interface("fd32::1", device: "utun2"),
                      interface("10.4.1.3"), interface("10.4.1.3", device: "en2")]
        let choices = SharingAddresses.choices(localName: "desk", interfaces: inputs, labels: [:])
        #expect(choices.count == 3)
        #expect(SharingAddresses.choices(localName: "desk", interfaces: inputs.reversed(), labels: [:]) == choices)
        let vpn = try #require(URL(string: "vnc://[fd32::1]"))
        #expect(SharingAddresses(choices: choices, preferred: vpn).selected?.url == vpn)
        let remaining = Array(choices.prefix(2))
        #expect(SharingAddresses(choices: remaining, preferred: vpn).selected == remaining.first)
        #expect(SharingAddresses(choices: [], preferred: vpn).selected == nil)
    }

    @Test func noBonjourFallsBackToAnInterfaceAddress() {
        let inputs = [interface("10.4.1.3")]
        let list = SharingAddresses(choices: SharingAddresses.choices(localName: nil, interfaces: inputs, labels: [:]))
        #expect(list.selected?.url.absoluteString == "vnc://10.4.1.3")
    }

    @MainActor @Test func pasteboardAndRenderedQREncodeTheSameIPv6URL() throws {
        let choices = SharingAddresses.choices(localName: "desk", interfaces: [interface("fd12::3")], labels: [:])
        let selected = try #require(choices.last)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        #expect(selected.copy(to: pasteboard))
        let payload = try #require(pasteboard.string(forType: .string))
        #expect(payload == "vnc://[fd12::3]")
        let image = try #require(selected.qrCode())
        let cg = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                              options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        let code = try #require(detector.features(in: CIImage(cgImage: cg)).first as? CIQRCodeFeature)
        #expect(code.messageString == payload)
    }

    @Test func panelSharesSelectedURLAndResetsFeedbackOnNetworkChanges() throws {
        let suite = "Wickwatch.address-tests." + UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let choices = SharingAddresses.choices(localName: "desk", interfaces: [interface("fd12::3")], labels: [:])
        let panel = PanelInputs()
        panel.refreshSharingAddresses(choices, prefs: prefs)
        panel.copied = true
        panel.qr = true
        let target = try #require(choices.last?.url)
        panel.selectSharingAddress(target, prefs: prefs)
        #expect(panel.sharingAddresses.selected?.url.absoluteString == "vnc://[fd12::3]")
        #expect(!panel.copied && !panel.qr)

        let reopened = PanelInputs()
        reopened.refreshSharingAddresses(choices, prefs: prefs)
        #expect(reopened.sharingAddresses.selected?.url == target)
        reopened.copied = true
        reopened.qr = true
        reopened.refreshSharingAddresses(Array(choices.prefix(1)), prefs: prefs)
        #expect(reopened.sharingAddresses.selected?.url.absoluteString == "vnc://desk.local")
        #expect(!reopened.copied && !reopened.qr)
    }
}
