//! `hyperv:`, which only a Windows PC has.

use std::collections::BTreeMap;

use kinhin_config::{Config, HyperV, NewSize, resize};
use kinhin_domain::HostOs::{self, Linux, MacOs, Windows};
use kinhin_domain::RuntimeId;

use crate::support::{assert_refused_on, read_on};

const IMAGE: &str = "hyperv: {image: 'C:\\VMs\\windows.vhdx'";

fn on_windows(text: &str) -> Config {
    read_on(text, HostOs::Windows).unwrap_or_else(|error| panic!("{error}\n{text}"))
}

#[test]
fn the_section_is_read_and_has_defaults() {
    let minimal = HyperV {
        image: r"C:\VMs\windows.vhdx".to_owned(),
        user: "Administrator".to_owned(),
        switch: "Default Switch".to_owned(),
        cpus: 4,
        memory_gb: 8,
        max_slots: 2,
        min_idle: 0,
        fleet_labels: true,
        enabled: true,
    };
    let config = on_windows(&format!("{IMAGE}}}"));
    assert_eq!(config.enabled_hyperv(), Some(&minimal));
    let full = HyperV {
        image: "d:/Base.VHDX".to_owned(),
        user: "ci".to_owned(),
        switch: "Jobs".to_owned(),
        cpus: 1,
        memory_gb: 2,
        max_slots: 3,
        min_idle: 3,
        fleet_labels: false,
        enabled: false,
    };
    let config = on_windows(
        "max_runners: 3\ndocker: {image: ci}\nhyperv: {image: 'd:/Base.VHDX', user: ci, switch: Jobs, cpus: 1, \
         memory_gb: 2, max_slots: 3, min_idle: 3, fleet_labels: false, enabled: false}",
    );
    assert_eq!(config.enabled_hyperv(), None);
    assert_eq!(config.hyperv, Some(full));
}

#[test]
fn a_bad_section_is_refused() {
    let not_a_disk = |got: &str| {
        format!(
            "hyperv.image must be the full path of a .vhdx file with an installed Windows, such as \
             C:\\VMs\\windows.vhdx, got \"{got}\""
        )
    };
    for image in [
        "",
        "windows.vhdx",
        r"C:windows.vhdx",
        r"1:\a.vhdx",
        r"C:\a.iso",
        r"\\nas\a.vhdx",
    ] {
        assert_refused_on(
            Windows,
            &[(&*format!("hyperv: {{image: '{image}'}}"), &*not_a_disk(image))],
        );
    }
    for (more, message) in [
        ("user: ' '", "hyperv.user must not be empty"),
        ("switch: ''", "hyperv.switch must not be empty"),
        ("cpus: 0", "hyperv.cpus must be >= 1"),
        ("memory_gb: 1", "hyperv.memory_gb must be >= 2"),
        ("max_slots: 0", "hyperv.max_slots must be >= 1"),
        ("min_idle: -1", "hyperv.min_idle must be >= 0"),
        ("min_idle: 3", "hyperv.min_idle (3) must be <= hyperv.max_slots (2)"),
    ] {
        assert_refused_on(Windows, &[(&*format!("{IMAGE}, {more}}}"), message)]);
    }
    let idle = |more: &str| format!("max_runners: 2\n{IMAGE}, max_slots: 9, {more}");
    assert_refused_on(
        Windows,
        &[
            (&*idle("min_idle: 3}"), "hyperv.min_idle (3) must be <= max_runners (2)"),
            (
                &*idle("min_idle: 2}\ndocker: {image: ci, min_idle: 1}"),
                "min_idle across docker: and hyperv: (3) must be <= max_runners (2)",
            ),
        ],
    );
}

#[test]
fn jobs_go_to_docker_first_and_to_the_vms_without_it() {
    let default = |text: &str| on_windows(text).runtimes.unwrap().default;
    let vms = format!("{IMAGE}}}");
    for more in ["", "\nruntimes: {}", "\ndocker: {image: ci, enabled: false}"] {
        assert_eq!(default(&format!("{vms}{more}")), RuntimeId::HyperV, "{more}");
    }
    assert_eq!(default(&format!("{vms}\ndocker: {{image: ci}}")), RuntimeId::Docker);
    let shared = on_windows(&format!(
        "{vms}\ndocker: {{image: ci}}\nruntimes: {{default: hyperV, budget: {{docker: 0.25}}, routes: [{{pattern: \
         a/b, runtime: hyperV}}]}}"
    ));
    let runtimes = shared.runtimes.unwrap();
    assert_eq!(runtimes.default, RuntimeId::HyperV);
    assert_eq!(runtimes.budget, BTreeMap::from([(RuntimeId::Docker, 0.25)]));
    assert_eq!(runtimes.routes[0].runtime, RuntimeId::HyperV);
}

#[test]
fn a_runtime_that_is_not_there_is_refused() {
    let vms = format!("{IMAGE}}}");
    let off = format!("{IMAGE}, enabled: false}}");
    assert_refused_on(
        Windows,
        &[
            (
                "docker: {image: ci}\nruntimes: {default: hyperV}",
                "runtimes routes reference 'hyperV' but no hyperv: section is configured (it needs an image)",
            ),
            (
                &*format!("{off}\ndocker: {{image: ci}}\nruntimes: {{default: hyperV}}"),
                "runtimes routes or default reference 'hyperV' but hyperv.enabled is false — enable it or point the \
                 route/default at an enabled pool",
            ),
            (
                &*format!("{off}\nruntimes: {{}}"),
                "every pool is disabled — keep docker or hyperv enabled",
            ),
            (
                &*off,
                "a Windows PC runs jobs in Docker or in Hyper-V VMs — add a docker: or a hyperv: section with an image",
            ),
            (
                &*format!("{vms}\nruntimes: {{default: hyperv}}"),
                "runtimes: unknown runtime 'hyperv' — did you mean 'hyperV'? (known: tart, appleContainer, docker, \
                 hyperV, host)",
            ),
        ],
    );
    for (os, noun) in [(Linux, "Linux host"), (MacOs, "Mac")] {
        let message = format!("hyperv: is Windows only — remove it on a {noun}");
        assert_refused_on(os, &[(&*format!("{vms}\ndocker: {{image: ci}}"), &*message)]);
    }
    let named = "docker: {image: ci}\nruntimes: {default: hyperV}";
    let routed = "docker: {image: ci}\nruntimes: {routes: [{pattern: a/b, runtime: hyperV}]}";
    for text in [named, routed] {
        assert_refused_on(
            Linux,
            &[(text, "runtimes: 'hyperV' is Windows only — a Linux host runs 'docker'")],
        );
        assert_refused_on(
            MacOs,
            &[(text, "runtimes: 'hyperV' is Windows only — a Mac runs 'tart'")],
        );
    }
}

#[test]
fn the_vms_get_another_size() {
    let size = NewSize {
        cpus: Some(6),
        memory_gb: Some(12),
    };
    let text = resize(&format!("{IMAGE}}}\n"), RuntimeId::HyperV, None, size).unwrap();
    let hyperv = on_windows(&text).hyperv.unwrap();
    assert_eq!((hyperv.cpus, hyperv.memory_gb), (6, 12));
}
