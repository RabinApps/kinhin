//! `PlacementTests`, for what the config makes of `placement:`.

use kinhin_core::host::HostResources;
use kinhin_domain::RuntimeId::{AppleContainer, Docker, Tart};
use kinhin_domain::{HostArch, HostOs};

use super::*;
use crate::settings::tests::{config, gitea};
use crate::settings::{Settings, Unsupported};

const HEAD: &str = "labels: [self-hosted, arm64]
vm: {cpu: 4, memory_gb: 8}
runtimes: {default: tart, budget: {appleContainer: 0.5}}
container: {image: ci, platform: linux/arm64, pools: {small: {cpus: 2, memory_gb: 4, labels: [small]}, big: {cpus: 8, \
                    memory_gb: 16, labels: [big]}}}
";
const ENABLED: &str = "placement: {enabled: true, sizes: {large: {cpus: 8, memory_gb: 16}}}\n";
const IMAGES: &str = "base_image: 'ghcr.io/cirruslabs/ubuntu:latest'\nimages: [{name: xcode, labels: [xcode]}]\n";

fn load(more: &str) -> Result<Settings, Unsupported> {
    let host = HostResources {
        logical_cores: 32,
        memory_gb: 128,
        free_disk_gb: 500,
        arch: HostArch::Arm64,
    };
    let text = if more.starts_with("accounts") {
        more.to_owned()
    } else {
        gitea(&format!("{HEAD}{more}"))
    };
    Settings::on(HostOs::MacOs, &config(&text, HostOs::MacOs), &host)
}

fn settings(more: &str) -> Settings {
    load(more).unwrap()
}

/// The general names among the labels that a runner registers with.
fn names(settings: &Settings, runtime: RuntimeId, name: Option<&str>) -> Vec<String> {
    let mut names = settings.labels_on(runtime, name).to_vec();
    names.retain(|label| label == "kinhin" || label.starts_with("kinhin-") && !label.starts_with("kinhin-container"));
    names
}

fn targets(settings: &Settings) -> Vec<String> {
    let targets = settings.general.iter().flat_map(|general| &general.targets);
    targets.map(|target| target.key.to_string()).collect()
}

/// testPlacementIsOffByDefault
#[test]
fn placement_is_off_by_default() {
    for more in ["", "placement: {sizes: {large: {cpus: 8}}}"] {
        let fleet = settings(more);
        assert_eq!(fleet.general, None);
        assert_eq!(names(&fleet, AppleContainer, Some("small")), [""; 0]);
        assert!(!fleet.all_labels().contains(&"kinhin".to_owned()), "{more}");
    }
}

/// testARunnerRegistersOnlyTheSizesItsShapeMeets, testAnExcludedPoolTakesNoGeneralName,
/// testGeneralNamesAreCountedWithEveryTargetExcluded
#[test]
fn a_runner_registers_the_names_of_its_target() {
    let fleet = settings(ENABLED);
    assert_eq!(names(&fleet, AppleContainer, Some("small")), ["kinhin", "kinhin-linux"]);
    assert_eq!(
        names(&fleet, AppleContainer, Some("big")),
        ["kinhin", "kinhin-linux", "kinhin-large", "kinhin-linux-large"]
    );
    assert_eq!(names(&fleet, Tart, None), ["kinhin", "kinhin-macos"]);
    // A name that the config gives already is there once.
    let own = settings(&format!("{ENABLED}image_labels: [Kinhin]"));
    assert_eq!(names(&own, Tart, None), ["kinhin-macos"]);

    let excluding = |names: &str| {
        let fleet = settings(&ENABLED.replace("enabled: true", &format!("enabled: true, exclude: [{names}]")));
        // A job that no target can serve is still one of this fleet.
        assert!(fleet.all_labels().contains(&"kinhin-macos-large".to_owned()), "{names}");
        targets(&fleet)
    };
    assert_eq!(excluding(""), ["tart", "appleContainer/big", "appleContainer/small"]);
    assert_eq!(excluding("big"), ["tart", "appleContainer/small"]);
    assert_eq!(excluding("tart, container"), [""; 0]);

    let docker = "docker: {image: runner, platform: linux/amd64, cpus: 8, memory_gb: 16}\n";
    let with_docker = settings(&format!("{ENABLED}{docker}"));
    assert_eq!(names(&with_docker, Docker, None).last().unwrap(), "kinhin-linux-large");
    let without = ENABLED.replace("enabled: true", "enabled: true, exclude: [docker]");
    assert!(!targets(&settings(&format!("{without}{docker}"))).contains(&"docker".to_owned()));
}

/// testANamedImageWithoutABaseIsMacOS, testAnExcludedImagesRunnersTakeNoGeneralName,
/// testAnImageItsLabelsDoNotLeadToTakesNoGeneralName
#[test]
fn an_image_is_a_target_when_its_labels_lead_to_it() {
    let fleet = settings(&format!("{ENABLED}{IMAGES}"));
    assert_eq!(names(&fleet, Tart, None), ["kinhin", "kinhin-linux"]);
    assert_eq!(names(&fleet, Tart, Some("xcode")), ["kinhin", "kinhin-macos"]);
    for (excluded, base, xcode) in [("xcode", true, false), ("my-base", false, true)] {
        let placement = ENABLED.replace("enabled: true", &format!("enabled: true, exclude: [{excluded}]"));
        let fleet = settings(&format!("{placement}{IMAGES}image: my-base\n"));
        let has_names = |name| !names(&fleet, Tart, name).is_empty();
        assert_eq!([has_names(None), has_names(Some("xcode"))], [base, xcode], "{excluded}");
    }
    let plain = settings(&format!("{ENABLED}images: [{{name: plain}}]"));
    assert_eq!(names(&plain, Tart, Some("plain")), [""; 0]);
    assert!(!targets(&plain).contains(&"tart/plain".to_owned()));
}

/// The part of testANamedImagesListedDiskDecidesItsSizes that needs no look at the images.
#[test]
fn only_a_vm_with_a_known_disk_has_a_size_with_one() {
    let roomy = "placement: {enabled: true, sizes: {roomy: {disk_gb: 80}}}\n";
    for (more, has_it) in [("", false), ("vm: {disk_gb: 100}", true), ("disk_gb: 79", false)] {
        let text = gitea(&format!(
            "{}{roomy}{more}",
            HEAD.replace("vm: {cpu: 4, memory_gb: 8}\n", "")
        ));
        let fleet = settings(&text);
        let has = |runtime, name| names(&fleet, runtime, name).contains(&"kinhin-roomy".to_owned());
        assert_eq!(
            [has(Tart, None), has(AppleContainer, Some("big"))],
            [has_it, false],
            "{more}"
        );
    }
}

/// Every clone grows to the size in the config, so each image counts with that. Swift asks `tart list` for more.
#[test]
fn an_image_counts_with_the_disk_that_the_config_gives_its_vms() {
    let disks = "placement: {enabled: true, sizes: {roomy: {disk_gb: 80}}}\n";
    for (more, has_it) in [("", false), ("disk_gb: 79\n", false), ("disk_gb: 80\n", true)] {
        let fleet = settings(&gitea(&format!("{disks}{IMAGES}{more}")));
        for (image, name) in [(None, "kinhin-linux-roomy"), (Some("xcode"), "kinhin-macos-roomy")] {
            let has = names(&fleet, Tart, image).contains(&name.to_owned());
            assert_eq!(has, has_it, "{more} {name}");
        }
    }
}

/// testGitHubCountsAGeneralJobWithoutTheFleetLabels, the names that the forge is given
#[test]
fn a_github_account_is_told_every_general_name() {
    let hub = format!("accounts: [{{name: hub, forge: github, scope: acme/web}}]\n{HEAD}{ENABLED}");
    let told = load(&hub).unwrap().all_labels();
    for name in ["kinhin", "kinhin-linux", "kinhin-macos-large", "kinhin-container-big"] {
        assert!(told.contains(&name.to_owned()), "{name}: {told:?}");
    }
    let off = load(&hub.replace("enabled: true", "enabled: false")).unwrap();
    assert!(!off.all_labels().contains(&"kinhin".to_owned()));
}
