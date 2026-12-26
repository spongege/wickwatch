import Darwin
import Foundation
import SystemConfiguration

struct SharingAddress: Identifiable, Equatable {
    let url: URL
    let source: String
    var id: URL { url }
}

struct InterfaceAddress {
    let device: String
    let host: String
    let flags: UInt32
}

struct SharingAddresses {
    let choices: [SharingAddress]
    var selected: SharingAddress?

    init(choices: [SharingAddress] = [], preferred: URL? = nil) {
        self.choices = choices
        selected = choices.first { $0.url == preferred } ?? choices.first
    }

    static func choices(localName: String?, interfaces: [InterfaceAddress], labels: [String: String]) -> [SharingAddress] {
        var choices = [SharingAddress]()
        if let localName, let url = RemoteAddress.url(host: localName + ".local") {
            choices.append(SharingAddress(url: url, source: "Bonjour"))
        }

        var seen = Set<URL>()
        let active = UInt32(IFF_UP | IFF_RUNNING)
        let candidates = interfaces.filter { $0.flags & active == active && $0.flags & UInt32(IFF_LOOPBACK) == 0 }
        // Keep the initial choice stable when the kernel returns interfaces in a different order.
        let sorted = candidates.sorted {
            let lhs = ($0.host.contains(":") ? 1 : 0, $0.device, $0.host)
            let rhs = ($1.host.contains(":") ? 1 : 0, $1.device, $1.host)
            return lhs < rhs
        }
        for item in sorted {
            guard let host = usableHost(item.host), let url = RemoteAddress.url(host: host),
                  seen.insert(url).inserted else { continue }
            let name = labels[item.device] ?? (item.device.hasPrefix("utun") ? tr("Tunnel", "隧道") : item.device)
            let source = name == item.device ? name : "\(name) (\(item.device))"
            choices.append(SharingAddress(url: url, source: source))
        }
        return choices
    }

    private static func usableHost(_ host: String) -> String? {
        var v4 = in_addr()
        if inet_pton(AF_INET, host, &v4) == 1 {
            let octets = UInt32(bigEndian: v4.s_addr)
            let first = octets >> 24
            guard first > 0, first != 127, first < 224, octets >> 16 != 0xa9fe else { return nil }
            return host
        }
        var v6 = in6_addr()
        guard inet_pton(AF_INET6, host, &v6) == 1 else { return nil }
        // Global and unique-local IPv6 addresses can be shared without an interface scope.
        let first = withUnsafeBytes(of: v6) { $0[0] }
        guard first & 0xe0 == 0x20 || first & 0xfe == 0xfc else { return nil }
        var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        guard inet_ntop(AF_INET6, &v6, &buffer, socklen_t(buffer.count)) != nil else { return nil }
        return String(cString: buffer)
    }
}

extension Mac {
    static func sharingAddresses() -> [SharingAddress] {
        let localName = SCDynamicStoreCopyLocalHostName(nil) as String?
        var interfaces = [InterfaceAddress]()
        var head: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&head) == 0 {
            defer { freeifaddrs(head) }
            var entry = head
            while let item = entry?.pointee {
                entry = item.ifa_next
                guard let address = item.ifa_addr,
                      [AF_INET, AF_INET6].contains(Int32(address.pointee.sa_family)) else { continue }
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count),
                                  nil, 0, NI_NUMERICHOST) == 0 else { continue }
                interfaces.append(InterfaceAddress(device: String(cString: item.ifa_name), host: String(cString: host),
                                                   flags: item.ifa_flags))
            }
        }
        var labels = [String: String]()
        for interface in SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? [] {
            if let device = SCNetworkInterfaceGetBSDName(interface) as String?,
               let name = SCNetworkInterfaceGetLocalizedDisplayName(interface) as String? {
                labels[device] = name
            }
        }
        return SharingAddresses.choices(localName: localName, interfaces: interfaces, labels: labels)
    }
}
