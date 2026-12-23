import Foundation

/// An address a name resolved to, and whether the runner may reach it: only the public internet, never this Mac or a
/// private network, in any of the forms an address can be written in.
enum OutsideRunnerAddress: Equatable, Sendable, CustomStringConvertible {
    /// In host byte order.
    case v4(UInt32)
    /// Sixteen bytes, in network order.
    case v6([UInt8])

    var isPublic: Bool {
        switch self {
        case .v4(let value): return Self.isPublicIPv4(value)
        case .v6(let bytes): return bytes.count == 16 && Self.isPublicIPv6(bytes)
        }
    }

    var description: String {
        switch self {
        case .v4(let value):
            return [24, 16, 8, 0].map { String((value >> UInt32($0)) & 0xff) }.joined(separator: ".")
        case .v6(let bytes):
            return stride(from: 0, to: bytes.count - 1, by: 2)
                .map { String(UInt16(bytes[$0]) << 8 | UInt16(bytes[$0 + 1]), radix: 16) }.joined(separator: ":")
        }
    }

    /// `ForgeHTTP`'s private ranges, and the ones a resolver can hand out that lead nowhere public: the IETF's own
    /// block and the benchmarking range, which proxy apps answer names with ("fake IP") to catch the connection.
    private static func isPublicIPv4(_ value: UInt32) -> Bool {
        guard !ForgeHTTP.isPrivateIPv4(value) else { return false }
        let first = value >> 24
        let second = (value >> 16) & 0xff
        let third = (value >> 8) & 0xff
        return !(first == 192 && second == 0 && third == 0) && !(first == 198 && (second == 18 || second == 19))
    }

    /// Global unicast only (`2000::/3`), and of the forms that carry an IPv4 address, only those that carry a public
    /// one. Loopback, unspecified, IPv4-compatible, link- and site-local, unique local and multicast are refused.
    private static func isPublicIPv6(_ bytes: [UInt8]) -> Bool {
        func embedded(at offset: Int) -> UInt32 {
            bytes[offset..<offset + 4].reduce(0) { $0 << 8 | UInt32($1) }
        }
        let first12 = bytes.prefix(12)
        // ::ffff:a.b.c.d, as a dual-stack socket would connect to a.b.c.d.
        if bytes.prefix(10).allSatisfy({ $0 == 0 }) && bytes[10] == 0xff && bytes[11] == 0xff {
            return isPublicIPv4(embedded(at: 12))
        }
        // ::, ::1 and the old IPv4-compatible form.
        if first12.allSatisfy({ $0 == 0 }) { return false }
        // NAT64's well-known prefix, 64:ff9b::/96.
        if Array(first12) == [0, 0x64, 0xff, 0x9b, 0, 0, 0, 0, 0, 0, 0, 0] { return isPublicIPv4(embedded(at: 12)) }
        // 6to4, 2002::/16.
        if bytes[0] == 0x20 && bytes[1] == 0x02 { return isPublicIPv4(embedded(at: 2)) }
        // Teredo (2001::/32) hides its address; documentation (2001:db8::/32) is no address.
        if bytes[0] == 0x20 && bytes[1] == 0x01 && bytes[2] == 0 && bytes[3] == 0 { return false }
        if bytes[0] == 0x20 && bytes[1] == 0x01 && bytes[2] == 0x0d && bytes[3] == 0xb8 { return false }
        return bytes[0] & 0xe0 == 0x20
    }
}
