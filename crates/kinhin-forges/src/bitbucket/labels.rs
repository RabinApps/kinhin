//! What Bitbucket calls the labels of the fleet.

use std::collections::BTreeSet;

use kinhin_bootstrap::HOST_MARKER;
use kinhin_domain::HostOs;

/// The label every runner has that is not Bitbucket's own, and every step that wants one.
pub(super) const SELF_HOSTED: &str = "self.hosted";
/// The platforms. Bitbucket takes one for each runner, and counts `linux`, its Docker runner, as one too.
const PLATFORMS: [&str; 7] = [
    "linux",
    "linux.shell",
    "linux.arm64",
    "linux.arm64.shell",
    "macos",
    "macos.tart",
    "windows",
];

/// `label` as Bitbucket spells it: small letters, digits and dots, or it takes no runner. `kinhin-docker` becomes
/// `kinhin.docker`. `None` when nothing usable is left.
fn spelled(label: &str) -> Option<String> {
    let label = label.to_lowercase();
    let words = label.split(|c: char| !c.is_ascii_alphanumeric());
    let words: Vec<_> = words.filter(|word| !word.is_empty()).collect();
    (!words.is_empty()).then(|| words.join("."))
}

/// What a runner of the pool with the labels `pool` runs on. Its guest is not there yet when the runner is made, so the
/// labels decide: what names Linux, or a runtime of containers, is a Linux shell, and the rest is a Mac. Runners on the
/// machine itself, which has `os`, run on that. In Swift the labels decide there too, so a Mac that is called `linux` gets
/// runners that no step can use.
fn platform(pool: &[String], account: &[String], os: HostOs) -> &'static str {
    if pool.iter().any(|label| label == HOST_MARKER) {
        return if os == HostOs::Linux { "linux.shell" } else { "macos" };
    }
    let is_linux = |label: &String| {
        let label = label.to_lowercase();
        matches!(&*label, "kinhin-container" | "kinhin-docker" | "linux" | "linux.shell")
    };
    if pool.iter().chain(account).any(is_linux) {
        "linux.shell"
    } else {
        "macos"
    }
}

/// The labels a runner registers with: the two every step needs, those of the account and those of its pool. `os` is the
/// one of this machine.
pub(super) fn of_runner(account: &[String], pool: &[String], os: HostOs) -> Vec<String> {
    let platform = platform(pool, account, os);
    let mut labels = vec![SELF_HOSTED.to_owned(), platform.to_owned()];
    for label in account.iter().chain(pool).filter_map(|label| spelled(label)) {
        if !PLATFORMS.contains(&&*label) && !labels.contains(&label) {
            labels.push(label);
        }
    }
    labels
}

/// The labels a step asks for as the fleet spells them, which is what jobs are routed by: `kinhin.docker` is
/// `kinhin-docker` when that is one of `known`, and `linux.shell` is `linux`. A label that is not known stays.
pub(super) fn for_routing(asked: &[String], known: &[String]) -> Vec<String> {
    let mut seen = BTreeSet::new();
    let mut labels = Vec::new();
    for label in asked {
        let name = spelled(label);
        let is_shell = name.as_deref() == Some("linux.shell");
        let fits = |known: &&String| {
            let known = spelled(known);
            known == name || is_shell && known.as_deref() == Some("linux")
        };
        let own: Vec<_> = known.iter().filter(fits).collect();
        labels.extend(if own.is_empty() { vec![label] } else { own });
    }
    labels.retain(|label| seen.insert(label.to_lowercase()));
    labels.into_iter().cloned().collect()
}

/// Whether a step that asks for `labels` goes to a runner like those of the fleet: not to Bitbucket's own cloud, and not
/// to Windows.
pub(super) fn are_served(labels: &[String]) -> bool {
    let has = |wanted: &str| labels.iter().any(|label| label.to_lowercase() == wanted);
    has(SELF_HOSTED) && !has("windows")
}

#[cfg(test)]
mod tests {
    use super::*;

    fn owned(labels: &[&str]) -> Vec<String> {
        labels.iter().map(|label| (*label).to_owned()).collect()
    }

    // BitbucketForgeTests.testLabelsAreSpelledTheWayBitbucketAllows
    #[test]
    fn a_label_has_small_letters_digits_and_dots() {
        for (label, expected) in [
            ("kinhin-container-Big", Some("kinhin.container.big")),
            ("macos:host", Some("macos.host")),
            ("--a__b..", Some("a.b")),
            ("--", None),
        ] {
            assert_eq!(spelled(label).as_deref(), expected, "{label}");
        }
    }

    // BitbucketForgeTests.testPlatformMarkerKnowsLinuxGuestsFromTheirLabels, testRunnerLabelsAddSelfHostedAndPlatform,
    // testARunnerCarriesExactlyOnePlatformLabel, testPoolLabelsDecideThePlatformAndReachTheRunner
    #[test]
    fn a_runner_has_one_platform() {
        for (account, pool, expected) in [
            (
                &["kinhin", "xcode=16"][..],
                &[][..],
                &["macos", "kinhin", "xcode.16"][..],
            ),
            (&[], &["kinhin-host"], &["macos", "kinhin.host"]),
            (&["--", "macos-tart"], &["self-hosted", "macos"], &["macos"]),
            (
                &["self-hosted", "linux", "arm64"],
                &["Linux", "kinhin-docker"],
                &["linux.shell", "arm64", "kinhin.docker"],
            ),
            (
                &["team"],
                &["self-hosted", "macos", "x64", "kinhin-docker"],
                &["linux.shell", "team", "x64", "kinhin.docker"],
            ),
            (&PLATFORMS, &[], &["linux.shell"]),
            (
                &["windows", "macos"],
                &["kinhin-container"],
                &["linux.shell", "kinhin.container"],
            ),
        ] {
            let labels = of_runner(&owned(account), &owned(pool), HostOs::MacOs);
            assert_eq!(
                labels.split_first().unwrap(),
                (&SELF_HOSTED.to_owned(), &*owned(expected))
            );
        }
    }

    #[test]
    fn a_runner_on_the_machine_itself_runs_on_its_system() {
        let platform = |labels: &[&str], os| platform(&owned(labels), &owned(&["linux"]), os);
        for (os, on_host) in [(HostOs::Linux, "linux.shell"), (HostOs::MacOs, "macos")] {
            assert_eq!(platform(&["macos", "kinhin-host"], os), on_host);
            assert_eq!(platform(&["macos", "kinhin-docker"], os), "linux.shell");
        }
    }

    // BitbucketForgeTests.testAStepsLabelsAreReadBackIntoThePools
    #[test]
    fn a_step_is_routed_by_the_labels_of_the_pools() {
        let known = owned(&[
            "self-hosted",
            "Linux",
            "arm64",
            "kinhin-docker",
            "xcode=16",
            "SELF-hosted",
        ]);
        let asked = owned(&["self.hosted", "linux.shell", "kinhin.docker", "xcode.16", "other.label"]);
        let expected = ["self-hosted", "Linux", "kinhin-docker", "xcode=16", "other.label"];
        assert_eq!(for_routing(&asked, &known), expected);
        let asked = owned(&["self.hosted", "macos"]);
        assert_eq!(for_routing(&asked, &[]), asked);
    }

    #[test]
    fn a_step_for_a_cloud_or_windows_is_not_served() {
        assert!(are_served(&owned(&["Self.Hosted", "macos"])));
        assert!(!are_served(&owned(&["self.hosted", "Windows"])));
        assert!(!are_served(&[]));
    }
}
