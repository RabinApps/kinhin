import Foundation

#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// This machine's own IPv4 addresses, which a `strict` guest must not reach.
enum HostAddresses {
    struct Interface: Sendable, Equatable {
        var name: String
        var address: String
        /// Length of the netmask: 24 for 255.255.255.0.
        var prefix: Int

        /// The network this address is on, as `a.b.c.d/n`; the address alone where the mask is missing or so wide
        /// (under /8) that blocking the network would cut off the internet.
        var network: String {
            let parts = address.split(separator: ".").compactMap { UInt32($0) }
            guard parts.count == 4, (8...32).contains(prefix) else { return address + "/32" }
            let value = parts.reduce(0) { $0 << 8 | $1 }
            let masked = value & (UInt32.max << (32 - prefix))
            let octets = [24, 16, 8, 0].map { String((masked >> $0) & 0xff) }
            return octets.joined(separator: ".") + "/\(prefix)"
        }
    }

    /// The IPv4 addresses of every interface, outside 127/8; empty when they cannot be read. The loopback interface
    /// counts: an address put on it (a floating or virtual IP) answers the guest like any other.
    static func ipv4() -> [Interface] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        var found: [Interface] = []
        for entry in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let interface = entry?.pointee, let address = interface.ifa_addr,
                Int32(address.pointee.sa_family) == AF_INET,
                bits(of: address) >> 24 != 127
            else { continue }
            let mask = interface.ifa_netmask.map { bits(of: $0).nonzeroBitCount } ?? 32
            found.append(
                Interface(
                    name: String(cString: interface.ifa_name), address: dotted(bits(of: address)), prefix: mask))
        }
        return found
    }

    /// The four address bytes of an `AF_INET` socket address, in network order.
    private static func bits(of address: UnsafeMutablePointer<sockaddr>) -> UInt32 {
        address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
            UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
        }
    }

    private static func dotted(_ value: UInt32) -> String {
        [24, 16, 8, 0].map { String((value >> $0) & 0xff) }.joined(separator: ".")
    }
}
