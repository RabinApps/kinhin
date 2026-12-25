//! Which servers a download may come from. Anybody can publish a track, and with it an address: it must not make kinhin
//! ask this machine or its network for something.

use std::io;
use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr};

use async_trait::async_trait;
use reqwest::Url;
use tokio::net::lookup_host;

use crate::address::is_this_machine;

/// Finds the addresses of a host.
#[async_trait]
pub trait Lookup: Send + Sync {
    /// Those of the server `host` at `port`.
    async fn addresses(&self, host: &str, port: u16) -> io::Result<Vec<SocketAddr>>;
}

/// Asks the system.
pub struct SystemLookup;

#[async_trait]
impl Lookup for SystemLookup {
    async fn addresses(&self, host: &str, port: u16) -> io::Result<Vec<SocketAddr>> {
        lookup_host((host, port)).await.map(Iterator::collect)
    }
}

/// A server that may be asked, and at which addresses only.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) enum Server {
    /// The stand-in for the music library on this machine.
    StandIn,
    /// One on the internet. It has no addresses when they are not known here. A proxy may still know them.
    Public(String, Vec<SocketAddr>),
}

/// Looks at `url`, which may also be on the server of `stand_in`.
///
/// # Errors
///
/// Why nothing is downloaded from there.
pub(super) async fn server_of(url: &Url, stand_in: Option<&Url>, lookup: &dyn Lookup) -> Result<Server, String> {
    if stand_in.is_some_and(|stand_in| is_this_machine(stand_in) && stand_in.origin() == url.origin()) {
        return Ok(Server::StandIn);
    }
    let (Some(host), Some(port)) = (url.host_str(), url.port_or_known_default()) else {
        return Err("its link is not https".to_owned());
    };
    if url.scheme() != "https" {
        return Err("its link is not https".to_owned());
    }
    let literal = host.trim_start_matches('[').trim_end_matches(']').parse();
    let addresses = match literal {
        Ok(address) => vec![SocketAddr::new(address, port)],
        Err(_) => lookup.addresses(host, port).await.unwrap_or_default(),
    };
    if addresses.iter().all(|address| is_public(address.ip())) {
        Ok(Server::Public(host.to_owned(), addresses))
    } else {
        Err("its link leads to this machine or its network".to_owned())
    }
}

/// Whether `address` is that of one host on the internet.
fn is_public(address: IpAddr) -> bool {
    match address {
        IpAddr::V4(address) => is_public_v4(address),
        IpAddr::V6(address) => is_public_v6(address),
    }
}

fn is_public_v4(address: Ipv4Addr) -> bool {
    let is_special = match address.octets() {
        // This network, that of providers and Tailscale, protocols, tests, and everything that is not one host.
        [0 | 224..=255, ..] | [100, 64..=127, ..] | [192, 0, 0, _] | [198, 18 | 19, ..] => true,
        _ => address.is_documentation(),
    };
    !is_special && !address.is_private() && !address.is_loopback() && !address.is_link_local()
}

fn is_public_v6(address: Ipv6Addr) -> bool {
    match address.segments() {
        // One of version 4 behind a translator.
        [0x64, 0xff9b, 0, 0, 0, 0, high, low] => {
            let ([a, b], [c, d]) = (high.to_be_bytes(), low.to_be_bytes());
            is_public_v4(Ipv4Addr::new(a, b, c, d))
        }
        // Tunnels, which have one of version 4 in them, and tests.
        [0x2001, 0 | 0xdb8, ..] | [0x2002, ..] => false,
        // All that is given out so far.
        [first, ..] => first & 0xe000 == 0x2000,
    }
}

#[cfg(test)]
pub(super) mod tests {
    use super::*;

    /// A network in which every name stands for these addresses.
    pub(in crate::video::music) struct Names(pub(in crate::video::music) &'static [&'static str]);

    #[async_trait]
    impl Lookup for Names {
        async fn addresses(&self, _: &str, port: u16) -> io::Result<Vec<SocketAddr>> {
            if self.0.is_empty() {
                return Err(io::Error::other("no such host"));
            }
            let addresses = self.0.iter().map(|address| address.parse().unwrap());
            Ok(addresses.map(|address| SocketAddr::new(address, port)).collect())
        }
    }

    #[test]
    fn only_hosts_on_the_internet_are_public() {
        for address in ["1.1.1.1", "172.32.0.1", "192.0.1.1", "2606:4700::1", "64:ff9b::101:101"] {
            assert!(is_public(address.parse().unwrap()), "{address}");
        }
        for address in [
            "0.0.0.0",
            "10.1.2.3",
            "100.100.1.1",
            "127.0.0.1",
            "169.254.169.254",
            "172.16.0.1",
            "192.0.0.1",
            "192.168.1.1",
            "198.18.0.1",
            "198.51.100.1",
            "224.0.0.1",
            "255.255.255.255",
            "::",
            "::1",
            "::ffff:127.0.0.1",
            "::ffff:1.1.1.1",
            "64:ff9b::7f00:1",
            "2001:0:1::1",
            "2001:db8::1",
            "2002:7f00:1::",
            "fc00::1",
            "fe80::1",
            "ff02::1",
        ] {
            assert!(!is_public(address.parse().unwrap()), "{address}");
        }
    }

    #[tokio::test]
    async fn a_link_leads_to_the_internet_or_nowhere() {
        let url = |url: &str| Url::parse(url).unwrap();
        let stand_in = url("http://127.0.0.1:4000/v1/audio/");
        let local = Err("its link leads to this machine or its network".to_owned());
        let plain = Err("its link is not https".to_owned());
        let public = |host: &str, port: u16| {
            let address = SocketAddr::new("1.1.1.1".parse().unwrap(), port);
            Ok(Server::Public(host.to_owned(), vec![address]))
        };
        for (link, names, expected) in [
            ("https://a.example/x", &["1.1.1.1"][..], public("a.example", 443)),
            ("https://1.1.1.1:8443/x", &[], public("1.1.1.1", 8443)),
            (
                "https://a.example/x",
                &[],
                Ok(Server::Public("a.example".to_owned(), Vec::new())),
            ),
            ("https://a.example/x", &["1.1.1.1", "10.0.0.1"], local.clone()),
            ("https://2130706433/x", &["1.1.1.1"], local.clone()),
            ("https://[::1]/x", &["1.1.1.1"], local),
            ("http://a.example/x", &["1.1.1.1"], plain.clone()),
            ("data:,x", &["1.1.1.1"], plain.clone()),
            ("http://127.0.0.1:4001/x", &[], plain),
            ("http://127.0.0.1:4000/x", &[], Ok(Server::StandIn)),
        ] {
            let found = server_of(&url(link), Some(&stand_in), &Names(names)).await;
            assert_eq!(found, expected, "{link}");
        }
        // Nobody but this machine stands in for the library.
        let elsewhere = url("http://a.example/x");
        assert!(server_of(&elsewhere, Some(&elsewhere), &Names(&[])).await.is_err());
    }

    #[tokio::test]
    async fn the_system_knows_this_machine() {
        let found = SystemLookup.addresses("127.0.0.1", 1).await.unwrap();
        assert_eq!(found, [SocketAddr::new("127.0.0.1".parse().unwrap(), 1)]);
    }
}
