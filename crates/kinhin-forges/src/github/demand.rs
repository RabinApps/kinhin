//! Which waiting jobs are the fleet's. Ported from `GitHubForge.demandLabelSets`.

use std::collections::BTreeSet;

use kinhin_domain::LinuxPlatform;

/// Labels only this fleet's runners have, so that a job can ask for one of them alone.
const MARKERS: [&str; 2] = ["kinhin-container", "kinhin-docker"];

/// The sets of labels that make a job the fleet's: it asks for all labels of one of them, and maybe for others.
#[derive(Clone)]
pub(super) struct Demand {
    sets: Vec<BTreeSet<String>>,
    /// With a single set, labels are compared as they are written.
    is_exact: bool,
}

impl Demand {
    /// `fleet` are the labels of the fleet, `served` those some pool registers runners with.
    pub(super) fn new(fleet: &[String], served: &[String]) -> Self {
        let lower = |labels: &[String]| -> BTreeSet<_> { labels.iter().map(|label| label.to_lowercase()).collect() };
        let is_marker = |label: &String| {
            MARKERS.iter().any(|marker| {
                let rest = label.strip_prefix(marker);
                rest.is_some_and(|rest| rest.is_empty() || rest.starts_with('-'))
            })
        };
        let (own, served) = (lower(fleet), lower(served));
        let mut sets = vec![own.clone()];
        // A pool of another architecture takes the jobs that ask for it instead of the fleet's.
        let (arm64, x64) = (LinuxPlatform::Arm64.runner_label(), LinuxPlatform::Amd64.runner_label());
        if own.contains(arm64) && served.contains(x64) {
            let mut other = own;
            other.remove(arm64);
            other.insert(x64.to_owned());
            sets.push(other);
        }
        sets.extend(
            served
                .into_iter()
                .filter(is_marker)
                .map(|marker| BTreeSet::from([marker])),
        );
        let is_exact = sets.len() == 1;
        if is_exact {
            sets = vec![fleet.iter().cloned().collect()];
        }
        Self { sets, is_exact }
    }

    /// Whether a job that asks for `labels` is the fleet's.
    pub(super) fn includes(&self, labels: &[String]) -> bool {
        let asked: BTreeSet<_> = labels
            .iter()
            .map(|label| {
                if self.is_exact {
                    label.clone()
                } else {
                    label.to_lowercase()
                }
            })
            .collect();
        self.sets.iter().any(|set| set.is_subset(&asked))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn owned(labels: &str) -> Vec<String> {
        labels.split_whitespace().map(str::to_owned).collect()
    }

    // ContainerPlatformRoutingTests and ForgeRelabelTests, the label sets of GitHub
    #[test]
    fn a_job_is_the_fleets_when_it_asks_for_one_of_its_sets() {
        let fleet = "self-hosted Linux ARM64";
        for (served, job, expected) in [
            ("", "self-hosted Linux ARM64", true),
            ("", "self-hosted Linux ARM64 gpu", true),
            ("", "self-hosted Linux", false),
            ("", "self-hosted linux arm64", false),
            ("kinhin-host", "kinhin-host", false),
            ("kinhin-docker", "kinhin-docker", true),
            ("kinhin-docker", "Kinhin-Docker", true),
            ("kinhin-docker", "self-hosted linux arm64", true),
            ("kinhin-docker", "kinhin-container", false),
            ("kinhin-container-big", "kinhin-container-big", true),
            ("kinhin-containers", "kinhin-containers", false),
            ("X64", "self-hosted linux x64", true),
            ("X64", "self-hosted linux arm64", true),
            ("X64", "self-hosted linux", false),
        ] {
            let demand = Demand::new(&owned(fleet), &owned(served));
            assert_eq!(demand.includes(&owned(job)), expected, "{served:?} {job:?}");
        }
        let without_architecture = Demand::new(&owned("self-hosted"), &owned("x64"));
        assert!(!without_architecture.includes(&owned("x64")));
    }
}
