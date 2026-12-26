//! Which addresses the runner may reach: only the public internet, never this machine or a private network, in any of
//! the forms an address can be written in.

use std::net::{IpAddr, Ipv4Addr, Ipv6Addr};

/// Whether `address` is a public one.
#[must_use]
pub fn is_public(address: IpAddr) -> bool {
    match address {
        IpAddr::V4(address) => is_public_v4(address),
        IpAddr::V6(address) => is_public_v6(address),
    }
}

/// Private ranges, and those that a resolver can hand out and that lead nowhere public: the IETF's own block, the range
/// for benchmarks, and the three ranges for documentation (RFC 5737), which the front end hands out as a guest's address.
/// Proxy apps answer names with the benchmark range ("fake IP") to catch the connection.
const fn is_public_v4(address: Ipv4Addr) -> bool {
    !matches!(
        address.octets(),
        [0 | 10 | 127 | 224..=255, ..]
            | [100, 64..=127, ..]
            | [169, 254, ..]
            | [172, 16..=31, ..]
            | [192, 168, ..]
            | [192, 0, 0 | 2, _]
            | [198, 18 | 19, ..]
            | [198, 51, 100, _]
            | [203, 0, 113, _]
    )
}

/// Global unicast only (`2000::/3`). A form that carries an IPv4 address counts as that address.
const fn is_public_v6(address: Ipv6Addr) -> bool {
    match address.segments() {
        // `::ffff:a.b.c.d`, as a socket for both families connects to a.b.c.d, and NAT64's well-known prefix.
        [0, 0, 0, 0, 0, 0xFFFF, high, low] | [0x64, 0xFF9B, 0, 0, 0, 0, high, low]
        // 6to4.
        | [0x2002, high, low, ..] => is_public_v4(embedded(high, low)),
        // Teredo hides its address; the range for documentation has none.
        [0x2001, 0 | 0xDB8, ..] => false,
        [first, ..] => first >> 13 == 1,
    }
}

const fn embedded(high: u16, low: u16) -> Ipv4Addr {
    let ([a, b], [c, d]) = (high.to_be_bytes(), low.to_be_bytes());
    Ipv4Addr::new(a, b, c, d)
}
