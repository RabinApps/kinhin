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
