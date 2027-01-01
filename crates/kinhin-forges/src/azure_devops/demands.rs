//! What a job asks of its agent. Azure gives a job to an agent that has every capability the job demands, by name or with
//! a value, in whatever case.

use kinhin_domain::{capability_value, is_size_label};

/// The operating systems of kinhin's guests: a container and a Linux VM are Linux, a macOS VM and the Mac itself Darwin.
const GUEST_SYSTEMS: [&str; 2] = ["darwin", "linux"];

/// `name`, `name -equals value` or another operator, which kinhin does not read.
struct Demand<'a> {
    name: &'a str,
    equals: Option<&'a str>,
}

impl<'a> Demand<'a> {
    fn parse(text: &'a str) -> Self {
        let text = text.trim_matches(' ');
        let (name, rest) = text.split_once(' ').unwrap_or((text, ""));
        let equals = rest.trim_start_matches(' ').split_once(' ');
        let equals = equals.filter(|(operator, _)| operator.eq_ignore_ascii_case("-equals"));
        Self {
            name,
            equals: equals.map(|(_, value)| value.trim_start_matches(' ')),
        }
    }
}

/// Whether two names or values are the same to Azure.
pub(super) fn is_same(one: &str, other: &str) -> bool {
    one.to_lowercase() == other.to_lowercase()
}

/// Whether `demands` ask for every one of `labels`: `name` for a demand of that name, `name=value` for one of that value.
/// Without labels the whole pool is the fleet's.
pub(super) fn include(demands: &[String], labels: &[String]) -> bool {
    labels.iter().all(|label| {
        let name = label.split_once('=').map_or(&**label, |(name, _)| name);
        let value = capability_value(label);
        demands.iter().map(|demand| Demand::parse(demand)).any(|demand| {
            let has_value = value.is_none_or(|value| demand.equals.is_some_and(|equals| is_same(equals, value)));
            is_same(demand.name, name) && has_value
        })
    })
}

/// Whether some guest could take a job with these demands. One that asks for Windows would have runners started for it that
/// can never take it.
pub(super) fn guest_can_satisfy(demands: &[String]) -> bool {
    demands.iter().map(|demand| Demand::parse(demand)).all(|demand| {
        let system = demand.equals.filter(|_| is_same(demand.name, "Agent.OS"));
        system.is_none_or(|system| GUEST_SYSTEMS.contains(&&*system.to_lowercase()))
    })
}

/// The labels that `demands` stand for: themselves, and the mark of the runtime (`kinhin-docker`) that a demand for
/// `kinhin_docker` came from, which is what the fleet looks for.
pub(super) fn routing_labels(demands: Vec<String>) -> Vec<String> {
    let names = demands.iter().map(|demand| Demand::parse(demand).name);
    let marks: Vec<_> = names
        .filter(|name| name.to_lowercase().starts_with("kinhin_"))
        .map(|name| name.replace('_', "-"))
        .collect();
    let mut labels = demands;
    // A size reads from its mark alone: `kinhin_cpu_8 -equals true` is no number.
    labels.retain(|demand| !is_size_label(demand));
    for mark in marks {
        if !labels.contains(&mark) {
            labels.push(mark);
        }
    }
    labels
}

#[cfg(test)]
mod tests {
    use super::*;

    fn owned(texts: &[&str]) -> Vec<String> {
        texts.iter().map(|text| (*text).to_owned()).collect()
    }

    // AzureDevOpsForgeTests.testDemandsMustAskForEveryLabel
    #[test]
    fn a_job_is_ours_when_it_asks_for_every_label() {
        for (demands, labels, expected) in [
            (&["kinhin", "Agent.Version -gtVersion 3.0"][..], &["kinhin"][..], true),
            (&["Kinhin -equals true"], &["kinhin"], true),
            (&["  xcode   -Equals   16 "], &["xcode=16"], true),
            (&["team -equals iOS Core"], &["team=ios core"], true),
            (&["xcode -equals 15"], &["xcode=16"], false),
            (&["xcode"], &["xcode=16"], false),
            (&["xcode -gtVersion 16"], &["xcode=16"], false),
            (&["Agent.Version -gtVersion 3.0"], &["kinhin"], false),
            (&["kinhin"], &["kinhin", "xcode"], false),
            (&[], &[], true),
        ] {
            assert_eq!(
                include(&owned(demands), &owned(labels)),
                expected,
                "{demands:?} {labels:?}"
            );
        }
    }

    // AzureDevOpsForgeTests.testOnlyOperatingSystemsWithAGuestCountAsDemand
    #[test]
    fn a_system_without_a_guest_is_no_demand() {
        for (demands, expected) in [
            (&["kinhin", "Agent.OS -equals Darwin"][..], true),
            (&["agent.os -equals linux"], true),
            (&["Agent.OS"], true),
            (&["kinhin", "Agent.OS -equals Windows_NT"], false),
        ] {
            assert_eq!(guest_can_satisfy(&owned(demands)), expected, "{demands:?}");
        }
    }

    // AzureDevOpsForgeTests.testDemandsOfTranslatedMarkersMirrorTheMarkerLabel
    #[test]
    fn a_demand_for_a_runtime_routes_as_its_label() {
        for (demands, labels) in [
            (
                &["kinhin", "kinhin_docker -equals true", "xcode"][..],
                &["kinhin", "kinhin_docker -equals true", "xcode", "kinhin-docker"][..],
            ),
            (
                &["kinhin_host", "kinhin_host -equals true"],
                &["kinhin_host", "kinhin_host -equals true", "kinhin-host"],
            ),
            (&["kinhin"], &["kinhin"]),
            (
                &["kinhin_cpu_8 -equals true", "kinhin_memory_16gb"],
                &["kinhin-cpu-8", "kinhin-memory-16gb"],
            ),
        ] {
            assert_eq!(routing_labels(owned(demands)), owned(labels));
        }
    }
}
