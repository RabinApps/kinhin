use kinhin_domain::HostOs;
use kinhin_domain::RuntimeId::{AppleContainer, Docker, Tart};

use super::*;
use crate::settings::tests::{config, gitea, host};

#[test]
fn the_key_that_gives_a_pool_room_is_named() {
    let why = |more: &str, runtime, name| {
        let text = gitea(&format!("{more}\nvm: {{cpu: 4, memory_gb: 8}}"));
        let fleet = Settings::on(HostOs::MacOs, &config(&text, HostOs::MacOs), &host()).unwrap();
        fleet.no_room(fleet.pools.of(runtime, name))
    };
    let pools =
        "container: {pools: {node: {image: a, cpus: 2, memory_gb: 7}}}\ndocker: {image: b, cpus: 1, memory_gb: 2}";
    let plain = "container: {image: a, cpus: 2, memory_gb: 7}";
    for (more, runtime, name, expected) in [
        (
            format!("{pools}\nruntimes: {{default: tart}}"),
            AppleContainer,
            Some("node"),
            "container pool node has no room: one instance takes 2 CPUs and 7 GB of memory, more than its share of this \
             machine. Raise `runtimes.budget.appleContainer`, or lower the size in `container.pools.node`; its jobs wait",
        ),
        (
            format!("{pools}\nruntimes: {{default: docker}}"),
            Docker,
            None,
            "Docker has no room: one instance takes 1 CPUs and 2 GB of memory, more than its share of this machine. Lower \
             `reserve` or the shares in `runtimes.budget`, or lower the size in `docker`; its jobs wait",
        ),
        (
            plain.to_owned(),
            AppleContainer,
            None,
            "Apple container has no room: one instance takes 2 CPUs and 7 GB of memory, more than its share of this \
             machine. Lower `reserve`, or lower the size in `container`; its jobs wait",
        ),
        (
            format!("{plain}\nruntimes: {{default: appleContainer, borrow_idle: true}}"),
            Tart,
            None,
            "Tart has no room: one instance takes 4 CPUs and 8 GB of memory, more than its share of this machine. Lower \
             `reserve`, or lower the size in `vm`; its jobs wait",
        ),
    ] {
        assert_eq!(why(&more, runtime, name), expected, "{more}");
    }
}

/// Only what the config and the machine say counts, not what runs or waits.
#[test]
fn a_pool_that_never_fits_is_known_before_a_job_waits() {
    let stuck = |more: &str| {
        let fleet = Settings::on(HostOs::MacOs, &config(&gitea(more), HostOs::MacOs), &host()).unwrap();
        let now = Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
        let pools = fleet.pools_without_room(now).into_iter();
        let pools = pools.map(|pool| (pool.key, pool.container_pool)).collect::<Vec<_>>();
        (pools, fleet.container_budget())
    };
    let pools = |cpus: u32, more: &str| {
        format!(
            "container: {{pools: {{small: {{image: a, cpus: 1, memory_gb: 2}}, big: {{image: b, labels: [b], cpus: {cpus}, \
             memory_gb: 2{more}}}}}}}\nruntimes: {{default: appleContainer, tart: {{enabled: false}}}}"
        )
    };
    let (none, budget) = stuck(&pools(1, ""));
    let budget = budget.unwrap();
    assert_eq!(none, []);
    let too_many = u32::try_from(budget.cpu).unwrap() + 1;
    let big = ("appleContainer/big".to_owned(), Some("big".to_owned()));
    assert_eq!(stuck(&pools(too_many, "")).0, [big]);
    // It takes no jobs.
    assert_eq!(stuck(&pools(too_many, ", enabled: false")).0, []);

    let (docker, budget) = stuck("docker: {image: b, cpus: 1, memory_gb: 900}");
    assert_eq!((docker, budget), (vec![("docker".to_owned(), None)], None));
}
