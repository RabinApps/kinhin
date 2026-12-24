//! Which forges a strict container cannot reach. `ForgeHTTP.isPrivateNetwork` in Swift.

use std::net::Ipv4Addr;

/// Suffixes of names that no public name server knows.
const LOCAL_SUFFIXES: [&str; 5] = [".localhost", ".local", ".lan", ".internal", ".home.arpa"];

/// The host of a server's address, when it is plainly on this machine or a private network: a private address, any IPv6
/// address, a name without a dot or one with a local suffix. A public name that leads to such an address is not seen.
pub(super) fn private_host(address: &str) -> Option<String> {
    let rest = address.split_once("://").map_or(address, |(_, rest)| rest);
    let host = rest.split('/').next().unwrap_or_default().to_lowercase();
    // More than one colon, or a bracket, is IPv6.
    if host.starts_with('[') {
        return Some(host);
    }
    let host = host.split(':').next().unwrap_or_default().to_owned();
    is_private(&host).then_some(host)
}

fn is_private(host: &str) -> bool {
    if let Ok(address) = host.parse::<Ipv4Addr>() {
        return is_private_address(address);
    }
    // `127.1` and `0x7f000001` are addresses too, and nobody writes a public one like that.
    let last = host.rsplit('.').next().unwrap_or_default();
    let is_odd_address = last.starts_with(|first: char| first.is_ascii_digit());
    is_odd_address || !host.contains('.') || LOCAL_SUFFIXES.iter().any(|suffix| host.ends_with(suffix))
}

/// An address of this machine, of a private, shared (CGNAT, Tailscale) or link-local network, or of no single host.
fn is_private_address(address: Ipv4Addr) -> bool {
    let [first, second, ..] = address.octets();
    match first {
        0 | 10 | 127 | 224.. => true,
        100 => (64..=127).contains(&second),
        169 => second == 254,
        172 => (16..=31).contains(&second),
        192 => second == 168,
        _ => false,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `ForgeHTTP.isPrivateNetwork`, as `StrictForgeRefusalTests` uses it.
    #[test]
    fn tells_private_servers_from_public_ones() {
        for (address, private) in [
            ("https://git.example.com", None),
            ("https://git.example.com:3000/", None),
            ("https://8.8.8.8", None),
            ("https://100.63.0.1", None),
            ("https://169.253.0.1", None),
            ("https://172.32.0.1", None),
            ("https://192.169.0.1", None),
            ("http://172.17.0.1:3000", Some("172.17.0.1")),
            ("https://10.0.0.8/", Some("10.0.0.8")),
            ("https://100.64.0.1", Some("100.64.0.1")),
            ("https://169.254.1.1", Some("169.254.1.1")),
            ("https://192.168.1.2", Some("192.168.1.2")),
            ("https://239.0.0.1", Some("239.0.0.1")),
            ("https://127.1", Some("127.1")),
            ("https://0x7f000001", Some("0x7f000001")),
            ("https://[2001:db8::1]:3000", Some("[2001:db8::1]:3000")),
            ("http://localhost:3000", Some("localhost")),
            ("https://Gitea.Local", Some("gitea.local")),
            ("gitea", Some("gitea")),
        ] {
            assert_eq!(private_host(address).as_deref(), private, "{address}");
        }
    }
}
