//! The machine the runtimes run on. Addresses are ported from `HostAddresses.swift`.

use std::ffi::OsString;
use std::io;
use std::net::Ipv4Addr;
use std::path::PathBuf;
use std::sync::Arc;

use if_addrs::IfAddr;
use kinhin_core::os::Os;
use kinhin_domain::HostOs;

/// What the runtimes need to know about the machine. The command reads it once at startup and passes it on.
#[derive(Clone)]
pub struct Host {
    /// Its operating system.
    pub os: HostOs,
    /// The user's home directory.
    pub home: PathBuf,
    /// The value of `PATH`.
    pub path: Option<OsString>,
    /// Where short-lived files go.
    pub temporary_directory: PathBuf,
    /// Its file system.
    pub files: Arc<dyn Os>,
    /// Reads its own addresses, which a strict container must not reach: [`system_interfaces`]. Asked for every such
    /// container, because they change.
    pub interfaces: fn() -> io::Result<Vec<HostInterface>>,
}

/// One IPv4 address of this machine.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct HostInterface {
    /// The interface, such as `en0`.
    pub name: String,
    /// Its address.
    pub address: Ipv4Addr,
    /// The length of the netmask: 24 for 255.255.255.0.
    pub prefix: u32,
}

impl HostInterface {
    /// The network this address is on, as `a.b.c.d/n`. The address alone where the mask is missing or so wide (under /8)
    /// that blocking the network would cut off the internet.
    pub(crate) fn network(&self) -> String {
        if !(8..=32).contains(&self.prefix) {
            return format!("{}/32", self.address);
        }
        let mask = u32::MAX << (32 - self.prefix);
        format!("{}/{}", Ipv4Addr::from(u32::from(self.address) & mask), self.prefix)
    }
}

/// The IPv4 addresses of every interface of this machine, outside 127/8. The loopback interface counts: an address put on
/// it (a floating or virtual one) answers a container like any other.
///
/// # Errors
/// When the system does not tell.
pub fn system_interfaces() -> io::Result<Vec<HostInterface>> {
    let interfaces = if_addrs::get_if_addrs();
    interfaces.map(|all| all.into_iter().filter_map(|one| ipv4(one.name, &one.addr)).collect())
}

fn ipv4(name: String, address: &IfAddr) -> Option<HostInterface> {
    let IfAddr::V4(address) = address else {
        return None;
    };
    (!address.ip.is_loopback()).then(|| HostInterface {
        name,
        address: address.ip,
        prefix: address.netmask.to_bits().count_ones(),
    })
}

#[cfg(test)]
mod tests {
    use std::net::Ipv6Addr;

    use if_addrs::{Ifv4Addr, Ifv6Addr};

    use super::*;

    fn interface(address: [u8; 4], prefix: u32) -> HostInterface {
        HostInterface {
            name: "en0".to_owned(),
            address: address.into(),
            prefix,
        }
    }

    // GuestFirewallTests.testNetworksOfAHostAddress
    #[test]
    fn a_network_is_the_masked_address_unless_the_mask_is_too_wide() {
        for (address, prefix, network) in [
            ([203, 0, 113, 20], 28, "203.0.113.16/28"),
            ([10, 1, 2, 3], 8, "10.0.0.0/8"),
            ([8, 8, 4, 4], 32, "8.8.4.4/32"),
            ([8, 8, 4, 4], 7, "8.8.4.4/32"),
            ([8, 8, 4, 4], 0, "8.8.4.4/32"),
            ([8, 8, 4, 4], 33, "8.8.4.4/32"),
        ] {
            assert_eq!(interface(address, prefix).network(), network);
        }
    }

    #[test]
    fn only_ipv4_addresses_outside_loopback_count() {
        let v4 = |ip: [u8; 4], netmask: [u8; 4]| {
            IfAddr::V4(Ifv4Addr {
                ip: ip.into(),
                netmask: netmask.into(),
                prefixlen: 0,
                broadcast: None,
            })
        };
        let v6 = IfAddr::V6(Ifv6Addr {
            ip: Ipv6Addr::LOCALHOST,
            netmask: Ipv6Addr::UNSPECIFIED,
            prefixlen: 128,
            broadcast: None,
        });
        let found = |address: &IfAddr| ipv4("en0".to_owned(), address);
        assert_eq!(
            found(&v4([192, 168, 1, 7], [255, 255, 255, 0])),
            Some(interface([192, 168, 1, 7], 24))
        );
        assert_eq!(found(&v4([127, 0, 0, 1], [255, 0, 0, 0])), None);
        assert_eq!(found(&v6), None);
    }

    #[test]
    fn this_machines_addresses_can_be_read() {
        let interfaces = system_interfaces().unwrap();
        assert!(
            interfaces.iter().all(|one| !one.address.is_loopback()),
            "{interfaces:?}"
        );
    }
}
