//! What the network of a VM keeps it away from. `TartNetwork.swift`.

use std::collections::BTreeSet;

use kinhin_domain::{IsolationMode, IsolationPolicy, RuntimeError};

use super::TartRuntime;
use crate::Error;

/// The network a VM starts with.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) enum Network {
    /// The one all VMs of the Mac share.
    Shared,
    /// Softnet: neither the LAN nor other VMs.
    Softnet,
    /// `isolation: strict`: Softnet, and nothing on this Mac, which has these addresses.
    Sealed(BTreeSet<String>),
}

/// What a sealed VM may still do: ask the Mac for names and an address, and answer the connections of the Mac, such as SSH.
const ALLOWED: [&str; 4] = [
    "out proto udp @host port 53",
    "out proto tcp @host port 53",
    "out proto udp @host port 67",
    "in @host",
];
/// Softnet alone blocks private addresses, but lets a VM reach every port of the Mac, and multicast.
const BLOCKED: [&str; 3] = ["out @host", "in 0.0.0.0/0", "out 224.0.0.0/4"];

impl Network {
    pub(super) const fn has_softnet(&self) -> bool {
        !matches!(self, Self::Shared)
    }

    pub(super) const fn is_sealed(&self) -> bool {
        matches!(self, Self::Sealed(_))
    }

    /// The arguments of `tart run`.
    pub(super) fn arguments(&self) -> Vec<String> {
        let softnet = "--net-softnet".to_owned();
        match self {
            Self::Shared => Vec::new(),
            Self::Softnet => vec![softnet],
            Self::Sealed(addresses) => {
                // By name too: a public address of the Mac can be reached otherwise.
                let addresses = addresses.iter().map(|address| format!("out {address}/32"));
                let blocked: Vec<_> = BLOCKED.into_iter().map(str::to_owned).chain(addresses).collect();
                vec![
                    softnet,
                    format!("--net-softnet-block={}", blocked.join(",")),
                    format!("--net-softnet-allow={}", ALLOWED.join(",")),
                ]
            }
        }
    }
}

impl TartRuntime {
    /// The network that `policy` asks for. What it takes has to be there: a VM never starts with less.
    pub(super) fn network(&self, policy: &IsolationPolicy) -> Result<Network, RuntimeError> {
        let is_strict = policy.mode == IsolationMode::Strict;
        let reason = if is_strict {
            "isolation: strict"
        } else {
            "tart_softnet: true"
        };
        if !is_strict && !policy.effective_softnet(Some(self.settings.softnet)) {
            return Ok(Network::Shared);
        }
        if self.softnet().is_none() {
            return Err(Error::SoftnetMissing(reason).into());
        }
        if !is_strict {
            return Ok(Network::Softnet);
        }
        let interfaces = (self.host.interfaces)().map_err(Error::HostAddresses)?;
        let addresses = interfaces.iter().map(|interface| interface.address.to_string());
        Ok(Network::Sealed(addresses.collect()))
    }
}
