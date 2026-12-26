//! What keeps a strict VM off this PC and its networks: rules in the virtual switch, and a look from inside before anything
//! runs in the VM. The same ranges are closed as for strict containers (`firewall/main.go`), and all of IPv6.

use std::collections::BTreeSet;

use kinhin_domain::{InstanceId, RuntimeError, ShellResult};

use crate::firewall::{blocks, probe_targets};
use crate::{Error, Host, HostInterface};

const PROBE: &str = include_str!("scripts/probe.ps1");
/// What the probe prints when nothing answered.
const PROBE_MARKER: &str = "kinhin-walls-hold";

/// Every range that is not the public internet, as in `firewall/main.go`.
const RESERVED: [&str; 16] = [
    "0.0.0.0/8",
    "10.0.0.0/8",
    "100.64.0.0/10",
    "127.0.0.0/8",
    "168.63.129.16/32",
    "169.254.0.0/16",
    "172.16.0.0/12",
    "192.0.0.0/24",
    "192.0.2.0/24",
    "192.88.99.0/24",
    "192.168.0.0/16",
    "198.18.0.0/15",
    "198.51.100.0/24",
    "203.0.113.0/24",
    "224.0.0.0/4",
    "240.0.0.0/4",
];

/// This PC's interfaces. A PC that does not tell them gets no strict VM: one of them can have a public address.
fn interfaces(host: &Host) -> Result<Vec<HostInterface>, Error> {
    (host.interfaces)().map_err(|error| Error::Firewall(format!("this PC's addresses cannot be read: {error}")))
}

/// The networks that a strict VM must not reach, each once: the reserved ones, and those this PC is on, which can be
/// public.
pub(super) fn closed(host: &Host) -> Result<BTreeSet<String>, Error> {
    let own = interfaces(host)?;
    Ok(RESERVED.into_iter().map(str::to_owned).chain(blocks(&own)).collect())
}

/// The script that tries, in the VM, to reach the gateway and this PC.
pub(super) fn probe(host: &Host) -> Result<String, Error> {
    let targets = probe_targets(&interfaces(host)?);
    let targets: Vec<_> = targets.iter().map(|address| format!("'{address}'")).collect();
    Ok(format!(
        "$targets = @({})\n{PROBE}'{PROBE_MARKER}'\n",
        targets.join(", ")
    ))
}

/// Whether the probe says that the rules hold. `tail` shortens what it said and takes secrets out.
pub(super) fn check(
    id: &InstanceId,
    result: &ShellResult,
    tail: impl FnOnce(&str) -> String,
) -> Result<(), RuntimeError> {
    if result.succeeded() && result.output_lines().any(|line| line == PROBE_MARKER) {
        return Ok(());
    }
    let said = tail(format!("{}{}", result.stdout, result.stderr).trim());
    Err(Error::Firewall(format!("{id} is not held in: {said}")).into())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_reserved_ranges_are_those_of_strict_containers() {
        let containers = include_str!("../../../../firewall/main.go");
        let ranges = containers
            .lines()
            .filter_map(|line| line.strip_prefix("\t\"")?.split_once("\", "));
        let ranges: Vec<_> = ranges
            .map(|(range, _)| range)
            .filter(|range| range.contains('/'))
            .collect();
        assert_eq!(ranges, RESERVED);
    }
}
