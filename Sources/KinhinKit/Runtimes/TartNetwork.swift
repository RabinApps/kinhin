import Foundation

/// What the network of a booting Tart VM must keep it away from.
public enum TartNetwork: Sendable, Equatable {
    /// Whatever `tart_softnet` says.
    case configured
    /// Softnet whatever `tart_softnet` says: not the LAN and not other VMs.
    case softnet
    /// `isolation: strict`: Softnet, and nothing on this Mac.
    case sealed

    init(_ policy: IsolationPolicy) {
        if policy.mode == .strict {
            self = .sealed
        } else {
            self = policy.requiresSoftnet ? .softnet : .configured
        }
    }
}

/// The Softnet rules of a `sealed` VM. Softnet on its own already blocks private addresses (other VMs and the LAN),
/// but lets the guest reach every port on the Mac through the gateway, and multicast (docs/plans/task-isolation.md, 9).
enum TartSoftnetRules {
    /// The guest still asks the Mac for DNS and DHCP, and answers the Mac's own connections (SSH).
    static let allow = [
        "out proto udp @host port 53", "out proto tcp @host port 53", "out proto udp @host port 67", "in @host",
    ]

    /// `hostAddresses` are blocked by name too: a public one is reachable otherwise.
    static func block(hostAddresses: [String]) -> [String] {
        ["out @host", "in 0.0.0.0/0", "out 224.0.0.0/4"] + hostAddresses.map { "out \($0)/32" }
    }

    static func arguments(hostAddresses: [String]) -> [String] {
        [
            "--net-softnet-block=" + block(hostAddresses: hostAddresses).joined(separator: ","),
            "--net-softnet-allow=" + allow.joined(separator: ","),
        ]
    }

    /// This Mac's IPv4 addresses, without loopback. Softnet drops IPv6, so none of those are needed.
    static func hostIPv4Addresses() -> [String] {
        #if canImport(Darwin)
            var list: UnsafeMutablePointer<ifaddrs>?
            guard getifaddrs(&list) == 0 else { return [] }
            defer { freeifaddrs(list) }
            var found = Set<String>()
            for entry in sequence(first: list, next: { $0?.pointee.ifa_next }) {
                guard let interface = entry?.pointee, let address = interface.ifa_addr,
                    address.pointee.sa_family == UInt8(AF_INET), interface.ifa_flags & UInt32(IFF_LOOPBACK) == 0
                else { continue }
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let result = getnameinfo(
                    address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
                guard result == 0 else { continue }
                found.insert(String(decoding: host.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self))
            }
            return found.sorted()
        #else
            return []
        #endif
    }
}
