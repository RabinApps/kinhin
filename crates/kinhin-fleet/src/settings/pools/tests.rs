//! `ContainerPoolRoutingTests`, `RuntimeRoutingTests`, `ContainerPoolCapacityTests` and `PartitionedCapacityTests`.

use kinhin_config::ScaleSet;
use kinhin_domain::{ForgeJob, HostArch, HostOs, IsolationPolicy, Timestamp, VmPhase, VmRecord};

use super::*;
use crate::refusals::OneJob;
use crate::settings::tests::{config, gitea};
use crate::settings::{Settings, Systems, Unsupported};

const POOLS: &str = "labels: [self-hosted, arm64, macos]
container:
  platform: linux/arm64
  pools:
    big: {image: ci, cpus: 4, memory_gb: 12, labels: [linux, big], max: 2}
    linux: {image: ci, cpus: 2, memory_gb: 7, labels: [linux], min_idle: 1}
";
const PLAIN: &str = "container: {image: ci, platform: linux/arm64, cpus: 4, memory_gb: 8}\n";
const DOCKER: &str = "docker: {image: runner, platform: linux/arm64, cpus: 2, memory_gb: 4}\n";
const NO_TART: &str = "tart: {enabled: false}";

/// What a Mac with 10 cores and 36 GB makes of `more`, or of a whole config.
fn load(more: &str) -> Result<Settings, Unsupported> {
    let text = if more.starts_with("accounts") {
        more.to_owned()
    } else {
        gitea(more)
    };
    let host = HostResources {
        logical_cores: 10,
        memory_gb: 36,
        free_disk_gb: 1_000,
        arch: HostArch::Arm64,
    };
    Settings::on(HostOs::MacOs, &config(&text, HostOs::MacOs), &host)
}

fn settings(more: &str) -> Settings {
    load(more).unwrap()
}

fn owned(labels: &[&str]) -> Vec<String> {
    labels.iter().map(|label| (*label).to_owned()).collect()
}

/// The name of the pool for a job with these labels.
fn pool<'a>(settings: &'a Settings, labels: &[&str]) -> Option<&'a str> {
    settings.pools.for_labels(&owned(labels))?.name.as_deref()
}

#[test]
fn each_pool_registers_its_labels_and_both_markers() {
    use RuntimeId::{AppleContainer, Host};
    let fleet = settings(POOLS);
    let labels = |name| fleet.labels_on(AppleContainer, name).join(" ");
    let big = "self-hosted arm64 linux big kinhin-container kinhin-container-big";
    let linux = "self-hosted arm64 linux kinhin-container kinhin-container-linux";
    assert_eq!(
        (labels(Some("big")).as_str(), labels(Some("linux")).as_str()),
        (big, linux)
    );
    // An instance without a pool, or from one that is gone, runs as the default one. So does one from another runtime.
    assert_eq!([labels(None), labels(Some("gone"))], [linux, linux]);
    assert_eq!(fleet.labels_on(Host, None).join(" "), linux);
    let all = "self-hosted arm64 linux kinhin-container kinhin-container-linux big kinhin-container-big";
    assert_eq!(fleet.all_labels().join(" "), all);
    assert_eq!(settings(PLAIN).pools.default().container_key(), "container");

    let own = POOLS.replace("max: 2", "fleet_labels: false");
    let split = settings(&format!("{own}runtimes: {{default: appleContainer, {NO_TART}}}"));
    let big = split.labels_on(AppleContainer, Some("big")).join(" ");
    assert_eq!(big, "linux big kinhin-container kinhin-container-big");
    // On its one runtime a fleet keeps its labels, as before there were pools.
    let alone = settings(&own);
    let big = alone.labels_on(AppleContainer, Some("big")).join(" ");
    assert!(big.starts_with("self-hosted arm64 linux big"), "{big}");

    let section = PLAIN.replace("image: ci", "image: ci, labels: [linux]");
    let plain = settings(&format!("labels: [self-hosted, arm64]\n{section}"));
    let labels = plain.labels_on(AppleContainer, None).join(" ");
    assert_eq!(labels, "self-hosted arm64 linux kinhin-container");
    let emulated = settings(&format!(
        "labels: [self-hosted, arm64]\n{}",
        PLAIN.replace("linux/arm64", "linux/amd64")
    ));
    let labels = emulated.labels_on(AppleContainer, None).join(" ");
    assert_eq!(labels, "self-hosted kinhin-container x64");
    assert_eq!(emulated.notes, [LinuxPlatform::EMULATION_NOTICE]);
}

#[test]
fn the_most_specific_pool_gets_a_job() {
    let fleet = settings(POOLS);
    for (labels, expected) in [
        (vec!["self-hosted", "arm64", "linux"], "linux"),
        (vec!["self-hosted", "arm64", "linux", "big"], "big"),
        (vec!["self-hosted", "ARM64", "LINUX", "Big"], "big"),
        // Nobody claims these, so the default pool gets them.
        (vec!["self-hosted", "arm64"], "linux"),
        (vec!["self-hosted", "arm64", "big"], "linux"),
        (vec![], "linux"),
        (vec!["x64", "arm64"], "linux"),
        // The name of a pool comes first.
        (vec!["self-hosted", "kinhin-container-big"], "big"),
        (vec!["linux", "big", "kinhin-container-linux"], "linux"),
        (vec!["KINHIN-CONTAINER-BIG"], "big"),
    ] {
        assert_eq!(pool(&fleet, &labels), Some(expected), "{labels:?}");
    }
    // A runner of the other architecture would never take it.
    assert_eq!(pool(&fleet, &["linux", "x64"]), None);
    let marked = settings(
        "container: {pools: {android: {image: a, labels: [linux], platform: linux/amd64}, linux: {image: b, labels: \
         [linux, big], platform: linux/arm64, default: true}}}",
    );
    assert_eq!(
        pool(&marked, &[]),
        Some("linux"),
        "the mark counts more than fewer labels"
    );
    assert_eq!(pool(&marked, &["x64"]), Some("android"));
}

#[test]
fn a_job_that_asks_for_a_tool_gets_a_pool_that_has_it() {
    let two = |second: &str| {
        settings(&format!(
            "container: {{pools: {{v1: {{image: a, labels: [linux], platform: linux/arm64, toolchains: {{specs: \
             [go@1.22.0]}}}}, v2: {{image: b, labels: [linux], platform: {second}, toolchains: {{specs: \
             [go@1.23.4]}}}}}}}}"
        ))
    };
    let fleet = two("linux/arm64");
    for (labels, expected) in [
        (vec!["linux", "go-1-23-4"], Some("v2")),
        (vec!["linux", "go-1-22-0"], Some("v1")),
        (vec!["linux"], Some("v1")),
        (vec!["linux", "go-1-22-0", "go-1-23-4"], None),
        (vec!["linux", "extra", "go-1-23-4"], Some("v2")),
    ] {
        assert_eq!(pool(&fleet, &labels), expected, "{labels:?}");
    }
    // What only the other architecture has still counts as a tool.
    let mixed = two("linux/amd64");
    assert_eq!(pool(&mixed, &["linux", "arm64", "go-1-23-4"]), None);
    assert_eq!(pool(&mixed, &["linux", "arm64", "go-1-22-0"]), Some("v1"));

    let three = |more: &str| {
        settings(&format!(
            "container: {{pools: {{a: {{image: a, labels: [p, q], toolchains: {{specs: [go@1.22.0]}}{more}}}, m: \
             {{image: m, labels: [linux]}}, z: {{image: z, labels: [r], toolchains: {{specs: [go@1.22.0]}}}}}}}}"
        ))
    };
    assert_eq!(pool(&three(""), &["go-1-22-0"]), Some("z"), "the fewest labels");
    assert_eq!(pool(&three(", default: true"), &["go-1-22-0"]), Some("a"));
}

#[test]
fn a_job_runs_in_a_container_where_a_route_or_a_label_says_so() {
    use RuntimeId::{AppleContainer, Docker, Host};
    let routes = "[{pattern: acme/web, runtime: appleContainer}, {pattern: acme/web@Lint, runtime: docker}]";
    let fleet = settings(&format!(
        "{POOLS}{DOCKER}runtimes: {{default: docker, {NO_TART}, routes: {routes}}}"
    ));
    let job = |repository: &str, name: &str, labels: &[&str], hint| ForgeJob {
        repository: Some(repository.to_owned()),
        labels: Some(owned(labels)),
        runtime_hint: hint,
        ..ForgeJob::new(name)
    };
    for (job, expected) in [
        (job("acme/web", "Build", &[], None), AppleContainer),
        (job("Acme/Web", "Lint / all", &[], None), Docker),
        // Swift sends it to Docker, whose runners have no such label.
        (job("acme/api", "Build", &["linux"], None), AppleContainer),
        (job("acme/api", "Build", &["arm64"], None), Docker),
        (job("acme/api", "Build", &["kinhin-container"], None), AppleContainer),
        (
            job("acme/api", "Build", &["kinhin-container-big"], None),
            AppleContainer,
        ),
        // There are no runners on the machine itself.
        (job("acme/api", "Build", &["kinhin-host"], Some(Host)), Docker),
        (job("acme/api", "Build", &[], Some(AppleContainer)), AppleContainer),
    ] {
        assert_eq!(fleet.runtime_for("main", &job), Ok(expected), "{job:?}");
    }
    let linux = job("acme/web", "Build", &["linux", "big"], None);
    let key = fleet.key_for(&linux, AppleContainer).unwrap();
    assert_eq!(key.name(), Some("big"));
    assert_eq!(fleet.key_for(&linux, Docker), Some(IdleKey::runtime(Docker)));
    let x64 = job("acme/web", "Build", &["x64"], None);
    assert_eq!(fleet.key_for(&x64, AppleContainer), None);

    // `x64` finds the one runtime that has it, unless the default does.
    let emulated = DOCKER.replace("arm64", "amd64");
    let mixed = |default: &str| {
        settings(&format!(
            "labels: [self-hosted]\n{PLAIN}{emulated}runtimes: {{default: {default}, {NO_TART}}}"
        ))
    };
    for (default, expected) in [("appleContainer", Docker), ("docker", Docker)] {
        let found = mixed(default).runtime_for("main", &job("acme/api", "Build", &["X64"], None));
        assert_eq!(found, Ok(expected), "{default}");
    }
    let found = mixed("appleContainer").runtime_for("main", &job("acme/api", "Build", &["arm64"], None));
    assert_eq!(found, Ok(AppleContainer));
}

/// The host has 8 cores and 32 GB to give.
#[test]
fn the_host_is_shared_out_between_the_runtimes() {
    use RuntimeId::{AppleContainer, Docker};
    let caps = |more: &str| {
        let fleet = settings(&format!("max_runners: 50\n{more}"));
        let cap = |runtime| fleet.shares.caps.get(&runtime).copied();
        (cap(AppleContainer), cap(Docker), fleet.bounds.capacity)
    };
    let both = format!("{PLAIN}{DOCKER}");
    // One runtime alone has it all, and Apple's comes first.
    assert_eq!(caps(PLAIN), (Some(2), None, 2));
    assert_eq!(caps(&both), (Some(2), None, 2));
    assert_eq!(caps(DOCKER), (None, Some(4), 4));
    for (runtimes, expected) in [
        ("default: appleContainer, budget: {docker: 0.5}", (Some(1), Some(2), 3)),
        ("default: docker, budget: {appleContainer: 0.5}", (Some(1), Some(2), 3)),
        // The share of the default is what is left, whatever is written.
        (
            "default: docker, budget: {appleContainer: 0.5, docker: 0.1}",
            (Some(1), Some(2), 3),
        ),
        ("default: appleContainer", (Some(2), Some(8), 2)),
        // Each may grow to the whole host while the other is idle.
        (
            "default: docker, budget: {appleContainer: 0.5}, borrow_idle: true",
            (Some(1), Some(2), 6),
        ),
    ] {
        let more = format!("{both}runtimes: {{{NO_TART}, {runtimes}}}");
        assert_eq!(caps(&more), expected, "{runtimes}");
    }
    let borrowing = settings(&format!(
        "{both}runtimes: {{{NO_TART}, default: docker, borrow_idle: true}}"
    ));
    let borrow = borrowing.shares.borrow.unwrap();
    assert_eq!((borrow.usable, borrow.docker_max_slots), (Budget::new(8, 32), Some(8)));
    assert_eq!(borrow.shapes[&AppleContainer], Budget::new(4, 8));
}

#[test]
fn named_pools_share_the_part_of_their_runtime() {
    use RuntimeId::AppleContainer;
    let alone = settings(&format!("max_runners: 50\n{POOLS}"));
    // As many as of the smallest size; the plan asks whether the real one fits.
    assert_eq!(alone.shares.caps[&AppleContainer], 4);
    assert_eq!(alone.shares.containers, Some(Budget::new(8, 32)));
    assert_eq!(settings(PLAIN).shares.containers, None);
    let split = settings(&format!(
        "{POOLS}{DOCKER}runtimes: {{{NO_TART}, default: docker, budget: {{appleContainer: 0.3}}}}"
    ));
    assert_eq!(split.shares.containers, Some(Budget::new(2, 9)));
    // Without a share they have no room.
    let none = settings(&format!("{POOLS}{DOCKER}runtimes: {{{NO_TART}, default: docker}}"));
    assert_eq!(none.shares.containers, Some(Budget::default()));

    let disks = |more: &str| {
        let own = POOLS.replace("max: 2", "disk_gb: 30");
        let fleet = settings(&format!("{own}{more}"));
        [Some("big"), Some("linux")].map(|name| fleet.pools.of(AppleContainer, name).disk_gb)
    };
    assert_eq!(disks(""), [30, 8]);
    assert_eq!(disks("disk_gb: 5"), [5, 5]);
}

#[test]
fn a_fleet_without_room_says_so() {
    let full = settings(&format!("{PLAIN}reserve: {{cpu: 64, memory_gb: 1}}"));
    let note = &full.notes[0];
    assert!(
        note.starts_with("this machine has no room for an Apple container"),
        "{note}"
    );
    // A pool that is switched off counts for nothing.
    let off = settings(&POOLS.replace("max: 2", "enabled: false"));
    assert_eq!(off.pools.named().count(), 2);
    assert!(!off.all_labels().contains(&"big".to_owned()));
}

#[test]
fn what_apple_containers_cannot_do_yet_is_refused_by_name() {
    let refused = |more: &str| load(more).unwrap_err().0;
    let cache = "container.docker with a cache (write docker: {cache: false})";
    for (more, expected) in [
        (PLAIN.replace("cpus: 4", "docker: true"), vec![cache]),
        (
            PLAIN.replace("cpus: 4", "docker: {cache: false, build_cache: true}"),
            vec![cache],
        ),
        (
            format!("{PLAIN}runtimes: {{default: appleContainer, {NO_TART}, budget: {{tart: 0.5}}}}"),
            vec!["runtimes.budget"],
        ),
    ] {
        assert_eq!(refused(&more), expected, "{more}");
    }
    let inner = PLAIN.replace("cpus: 4", "docker: {cache: false}");
    assert!(load(&inner).is_ok());
    let github = |more: &str| {
        format!("accounts: [{{name: hub, forge: github, scope: acme/web, scale_set: {{name: ci}}}}]\n{more}")
    };
    assert_eq!(refused(&github(POOLS)), ["scale_set with container.pools"]);

    let set = ScaleSet {
        name: "ci".to_owned(),
        runner_group: None,
    };
    let names = |more: &str| {
        let sets = settings(&github(more)).scale_sets(&set).into_iter();
        sets.map(|set| set.name).collect::<Vec<_>>()
    };
    assert_eq!(names(PLAIN), ["ci"]);
    let both = format!("{PLAIN}{DOCKER}runtimes: {{default: docker, {NO_TART}}}");
    assert_eq!(names(&both), ["ci-container", "ci-docker"]);
}

/// `StrictRefusalTests`: strict starts nothing in a pool with more access than it gives, and the others go on.
#[test]
fn strict_refuses_a_widened_pool_alone() {
    let widened = POOLS.replace("max: 2", "flags: ['--cap-add', 'ALL']");
    let refusals = |more: &str| {
        let fleet = settings(more);
        let refusals = fleet.refusals(|_| OneJob::Held);
        let known = fleet.strict_refusals(|_| false);
        (fleet, refusals, known)
    };
    let created = Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
    let record = |account: Option<&str>, pool: &str| {
        let mut record = VmRecord::new("kinhin-1", VmPhase::Ready, created);
        record.platform = account.map(str::to_owned);
        record.pool = Some(pool.to_owned());
        record.isolation = Some("strict".to_owned());
        record.set_runtime_id(Some(RuntimeId::AppleContainer));
        record
    };
    let (fleet, one, known) = refusals(&widened);
    assert!(
        one.refuse_in("main", RuntimeId::AppleContainer, Some("big"))
            && !one.refuse_in("main", RuntimeId::AppleContainer, Some("linux"))
    );
    assert!(!one.refuse_in("main", RuntimeId::AppleContainer, None) && !one.refuse_all_of("main"));
    assert_eq!(one.closed_pools().into_iter().collect::<Vec<_>>(), ["big"]);
    let (key, why) = &known.entries[0];
    assert_eq!(known.entries.len(), 1);
    assert_eq!(key, "container.pools.big");
    assert!(why.contains("flags: --cap-add widens its access"), "{why}");
    assert!(known.accounts.is_empty());
    for (account, pool, fits) in [
        (Some("main"), "linux", true),
        (Some("main"), "big", false),
        (None, "big", false),
        (None, "linux", true),
    ] {
        let found = fleet.accepts(&record(account, pool), &one, &Systems::default());
        assert_eq!(found, fits, "{account:?} {pool}");
    }

    // With nothing else the account gets no runner at all.
    let (_, all, known) = refusals(&PLAIN.replace("cpus: 4", "docker: {cache: false}"));
    assert!(all.refuse_all_of("main") || !known.accounts.is_empty());
    assert_eq!(known.entries[0].0, "container");
    assert!(known.accounts[0].reason.contains("docker: true"), "{known:?}");

    let (_, shared, known) = refusals(&format!("{widened}isolation: shared"));
    assert!(!shared.refuse_in("main", RuntimeId::AppleContainer, Some("big")) && known.entries.is_empty());
    assert!(shared.closed_pools().is_empty());
}

/// An Apple container is a strict one, so it hides a credential that a server would take twice.
#[test]
fn a_strict_container_serves_an_old_server() {
    let route = "routes: [{pattern: acme/api@Deploy, runtime: host, consent: true, isolation: none}]";
    let fleet = settings(&format!(
        "{PLAIN}runtimes: {{default: appleContainer, {NO_TART}, {route}}}"
    ));
    let refusals = fleet.refusals(|_| OneJob::Missing);
    assert!(refusals.refuse("main", RuntimeId::Host) && !refusals.refuse("main", RuntimeId::AppleContainer));
    let keys: Vec<_> = fleet
        .strict_refusals(|_| true)
        .entries
        .into_iter()
        .map(|(key, _)| key)
        .collect();
    assert_eq!(keys, ["accounts.main on host"]);
}

#[test]
fn a_new_container_is_built_as_its_pool_says() {
    let fleet = settings(POOLS);
    let created = Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
    let mut record = VmRecord::new("kinhin-1", VmPhase::Cloning, created);
    let big = fleet.pools.of(RuntimeId::AppleContainer, Some("big"));
    fleet.stamp(&mut record, Some(big), &fleet.accounts[0], &Systems::default());
    assert_eq!(
        (record.pool.as_deref(), record.cpus, record.memory_gb),
        (Some("big"), Some(4), Some(12))
    );
    assert_eq!(record.runtime_id(), Some(RuntimeId::AppleContainer));
    let route = fleet.route_of(&record);
    assert_eq!(
        (route.image.as_str(), route.container_pool.as_deref()),
        ("ci", Some("big"))
    );
    let default = fleet.route(IsolationPolicy::default(), fleet.pools.default());
    assert_eq!(default.container_pool.as_deref(), Some("linux"));
}

#[test]
fn the_doctor_shows_the_labels_of_the_default_pool() {
    let text = gitea("container: {image: ci, platform: linux/arm64, labels: [fast]}\nlabels: [team, macos]");
    let config = config(&text, HostOs::MacOs);
    let found = labels::of_container(&config, config.container.as_ref().unwrap());
    assert_eq!(found, ["team", "fast", "kinhin-container"]);
}

const IMAGE: &str = "labels: [self-hosted, arm64, macos]\nimage: base\nimage_labels: [Big, arm64]\nimage_min_idle: 1\n";
/// A base that is known to be Linux.
const LINUX: &str = "base_image: 'ghcr.io/cirruslabs/ubuntu:latest'\n";

/// `RuntimeRoutingTests`, `CapacityTests` and `ToolchainLabelsTests`, for a fleet of VMs.
#[test]
fn vms_are_a_pool_of_their_own() {
    use RuntimeId::Tart;
    let fleet = settings(IMAGE);
    let pool = fleet.pools.default();
    assert_eq!(
        (pool.runtime, pool.image.as_str(), pool.name.as_deref()),
        (Tart, "base", None)
    );
    assert_eq!(fleet.labels_on(Tart, None).join(" "), "self-hosted arm64 macos Big");
    assert_eq!((pool.shape, pool.min_idle, pool.disk_gb), (Budget::new(4, 8), 1, 50));
    let route = fleet.route(IsolationPolicy::default(), pool);
    assert_eq!((route.image.as_str(), route.container_pool), ("base", None));
    assert_eq!(fleet.notes, [""; 0]);

    let linux = settings(&format!(
        "{IMAGE}{LINUX}toolchains: {{specs: [go@1.22.0]}}\nvm: {{disk_gb: 80}}"
    ));
    let labels = linux.labels_on(Tart, None).join(" ");
    assert!(
        labels.starts_with("self-hosted arm64 Big ") && labels.contains("go-1-22"),
        "{labels}"
    );
    assert_eq!(linux.pools.default().disk_gb, 80);
    assert_eq!(settings("disk_gb: 7\nvm: {disk_gb: 80}").pools.default().disk_gb, 7);
    assert_eq!(linux.notes, [""; 0]);
    let followed = |more: &str| {
        let fleet = settings(&format!("{IMAGE}{more}"));
        let images = fleet.followed.into_iter();
        let shown = images.map(|followed| {
            format!(
                "{} {} {}",
                followed.image.image,
                followed.image.reference,
                followed.mode.as_str()
            )
        });
        shown.collect::<Vec<_>>()
    };
    assert_eq!(followed(LINUX), ["base ghcr.io/cirruslabs/ubuntu:latest notify"]);
    assert_eq!(followed("image_updates: {mode: off}"), [""; 0]);
    assert_eq!(followed("base_image: a-vm-of-mine"), [""; 0]);
}

/// The host has 8 cores and 32 GB to give, and macOS runs two VMs of its own kind.
#[test]
fn a_mac_has_room_for_two_macos_vms() {
    use RuntimeId::{AppleContainer, Docker, Tart};
    let caps = |more: &str| {
        let fleet = settings(&format!("max_runners: 50\nvm: {{cpu: 1, memory_gb: 2}}\n{more}"));
        let cap = |runtime| fleet.shares.caps.get(&runtime).copied();
        (cap(Tart), cap(AppleContainer).or(cap(Docker)), fleet.bounds.capacity)
    };
    assert_eq!(caps(""), (Some(2), None, 2));
    assert_eq!(caps(LINUX), (Some(8), None, 8));
    let both = format!("{PLAIN}runtimes: {{default: tart, budget: {{appleContainer: 0.5}}");
    assert_eq!(caps(&format!("{both}}}")), (Some(2), Some(1), 3));
    // VMs lend, and never borrow.
    assert_eq!(caps(&format!("{both}, borrow_idle: true}}")), (Some(2), Some(1), 4));
    let docker = format!("{DOCKER}runtimes: {{default: docker, budget: {{tart: 0.5}}, borrow_idle: true}}");
    assert_eq!(caps(&docker), (Some(2), Some(2), 6));
    // Jobs on the machine itself take none of the two places of the VMs.
    let host = "runtimes: {default: tart, routes: [{pattern: acme/api, runtime: host, consent: true}]}";
    assert_eq!(caps(host), (Some(2), None, 8));

    let full = settings("reserve: {cpu: 64, memory_gb: 1}");
    assert_eq!(
        full.notes,
        ["this machine has no room for a Tart VM: `reserve`, `runtimes.budget` and the size in `vm` leave none"]
    );
}

#[test]
fn a_mac_runs_vms_when_it_has_nothing_else_or_is_told_to() {
    use RuntimeId::{AppleContainer, Docker, Host, Tart};
    let runtimes = |more: &str| settings(more).runtimes().collect::<Vec<_>>();
    assert_eq!(runtimes(""), [Tart]);
    assert_eq!(runtimes(PLAIN), [AppleContainer]);
    assert_eq!(runtimes(DOCKER), [Docker]);
    let routes = "[{pattern: acme/web, runtime: tart}, {pattern: acme/api, runtime: host, consent: true}]";
    let all = format!("{PLAIN}{DOCKER}runtimes: {{default: docker, routes: {routes}}}");
    assert_eq!(runtimes(&all), [AppleContainer, Docker, Tart, Host]);
    let job = |repository: &str| ForgeJob {
        repository: Some(repository.to_owned()),
        ..ForgeJob::new("Build")
    };
    let fleet = settings(&all);
    assert_eq!(
        ["acme/web", "acme/x"].map(|repository| fleet.runtime_for("main", &job(repository))),
        [Ok(Tart), Ok(Docker)]
    );
    let set = ScaleSet {
        name: "ci".to_owned(),
        runner_group: None,
    };
    // The name itself is for the VMs, as the guide says.
    let sets = settings(&format!("{DOCKER}runtimes: {{default: tart}}")).scale_sets(&set);
    let names: Vec<_> = sets.into_iter().map(|set| (set.name, set.image)).collect();
    let expected = [("ci-docker", None), ("ci", Some("tahoe-base"))];
    assert_eq!(
        names,
        expected.map(|(name, image)| (name.to_owned(), image.map(str::to_owned)))
    );
}

/// `GitHubScaleSetForgeTests` on `scaleSetPlan` with `images:`. The labels of a set lead its jobs to its image.
#[test]
fn each_image_with_labels_has_a_scale_set() {
    let set = ScaleSet {
        name: "ci".to_owned(),
        runner_group: None,
    };
    let bare = IMAGES.replace("images:", "images:\n  - {name: bare}");
    let fleet = settings(&bare);
    let sets = fleet.scale_sets(&set);
    let names: Vec<_> = sets
        .iter()
        .map(|set| (set.name.as_str(), set.image.as_deref()))
        .collect();
    let expected = [
        ("ci", Some("base")),
        ("ci-xcode", Some("xcode")),
        ("ci-pinned", Some("pinned")),
        ("ci-linux", Some("linux")),
    ];
    assert_eq!(names, expected);
    for set in sets {
        let image = fleet.pools.image_for(&set.labels).map(|pool| pool.image.clone());
        assert_eq!((image, set.runtime), (set.image, RuntimeId::Tart));
    }
}

#[test]
fn what_vms_cannot_do_yet_is_refused_by_name() {
    let refused = |more: &str| load(more).unwrap_err().0;
    // What only the containers of Apple have.
    for key in ["container_app_root", "registry_cache_path"] {
        assert_eq!(refused(&format!("{key}: /big/data")), [key]);
    }
    let images = "images: [{name: other, labels: [other]}]";
    // Without VMs nothing starts from them.
    assert_eq!(refused(&format!("{PLAIN}{images}")), ["images"]);
    let warm = format!("{PLAIN}warm_pool: 1\nwarm_max_age_minutes: 5");
    assert_eq!(refused(&warm), ["warm_pool", "warm_max_age_minutes"]);
    let to_apple = "runtimes: {default: tart, routes: [{pattern: acme/web, runtime: appleContainer}]}";
    let mut unserved = config(&gitea(&format!("{PLAIN}{to_apple}")), HostOs::MacOs);
    unserved.container = None;
    let host = HostResources {
        logical_cores: 10,
        memory_gb: 36,
        free_disk_gb: 1_000,
        arch: HostArch::Arm64,
    };
    let found = Settings::on(HostOs::MacOs, &unserved, &host).unwrap_err();
    assert_eq!(found.0, ["runtimes.routes to an Apple container"]);
    let sizes = "placement: {enabled: true, sizes: {big: {disk_gb: 80}}}";
    let sets = "accounts: [{name: hub, forge: github, scope: acme/web, scale_set: {name: ci}}]";
    for more in [
        format!("{sizes}\n{images}"),
        format!("{sets}\n{images}"),
        "vm: {ephemeral: false}\ntoolchain_cache_path: /big/cache".to_owned(),
        format!(
            "{PLAIN}container_app_root: /big/data\nregistry_cache_path: /big/cache\nruntimes: {{default: appleContainer, {NO_TART}}}"
        ),
    ] {
        assert!(load(&more).is_ok(), "{more}");
    }
    let own = "tart_path: /opt/tart\ntart_home: /Volumes/big/tart\ntart_softnet: true\nvm: {cpu: 6}\ntart: {linux: \
               {provision_script: /setup.sh}}";
    assert!(load(own).is_ok());
}

/// `OutsideRunnersConfigTests` and `OutsideRunnerLinuxImageTests`: where the runner of an account stays outside, by what the
/// images and pools are.
#[test]
fn a_runner_outside_gets_the_vms_and_containers_that_fit_it() {
    use RuntimeId::{AppleContainer, Host, Tart};
    const UBUNTU: &str = "ghcr.io/cirruslabs/ubuntu:latest";
    const MACOS: &str = "ghcr.io/cirruslabs/macos-tahoe-base:latest";
    let linux = |labels: &str| format!("images: [{{name: tux, base_image: '{UBUNTU}', labels: [{labels}]}}]\n");
    let mac = |labels: &str| format!("images: [{{name: mac, base_image: '{MACOS}', labels: [{labels}]}}]\n");
    let own = "images: [{name: own, base_image: my-vm, labels: [linux]}]\n";
    let with = |containers: &str, more: &str| format!("container: {{image: ci{containers}}}\n{more}");
    let both = |containers: &str| with(containers, "runtimes: {default: tart}");
    let alone = with("", "runtimes: {default: appleContainer, tart: {enabled: false}}");
    // The runtimes that take none of its jobs, the images that take none, and what the user is told.
    for (more, on, images, told) in [
        (String::new(), &[Host][..], &[][..], &[][..]),
        (linux("tux, linux"), &[Host], &[], &[]),
        (linux("tux"), &[Host], &["tux"], &["accounts.main on image tux"]),
        (mac("mac"), &[Host], &[], &[]),
        (mac("linux"), &[Host], &["mac"], &["accounts.main on image mac"]),
        // One of a registry says it by itself.
        (format!("image: '{UBUNTU}'\n"), &[Tart, Host], &[""], &["accounts.main"]),
        (format!("image: '{UBUNTU}'\nimage_labels: [linux]\n"), &[Host], &[], &[]),
        // Nobody can tell what is in it, so its labels are believed until a VM runs.
        (own.to_owned(), &[Host], &[], &[]),
        // The only image there is.
        (
            "image_labels: [linux]".to_owned(),
            &[Tart, Host],
            &[""],
            &["accounts.main"],
        ),
        (both(""), &[Host], &[], &[]),
        (alone, &[Host], &[], &[]),
        (
            format!("{}\nimage_labels: [linux]", both("")),
            &[Tart, Host],
            &[""],
            &["accounts.main on image base"],
        ),
        // Strict starts nothing in such a pool, whichever account asks.
        (
            both(", docker: {cache: false}"),
            &[AppleContainer, Host],
            &[],
            &["container"],
        ),
    ] {
        let image = if more.starts_with("image: ") {
            ""
        } else {
            "image: base\n"
        };
        let more = format!("accounts: [{{name: main, forge: bitbucket, scope: acme/ci}}]\n{image}{more}");
        let settings = settings(&more);
        let refusals = settings.refusals(|_| OneJob::Held);
        let refused = [Tart, AppleContainer, Host].map(|runtime| (runtime, refusals.refuse("main", runtime)));
        let refused: Vec<_> = refused.into_iter().filter_map(|(on, is)| is.then_some(on)).collect();
        assert_eq!(refused, on, "{more}");
        assert!(refusals.outside_images()["main"].iter().eq(images), "{more}");
        for pool in settings.pools.on(Tart) {
            let name = pool.vm_name();
            let is_refused = on.contains(&Tart) || images.contains(&name.unwrap_or_default());
            assert_eq!(refusals.refuse_in("main", Tart, name), is_refused, "{more}");
            assert_eq!(refusals.refuse_everyone_in(Tart, name), is_refused, "{more}");
        }
        let known = settings.strict_refusals(|_| false);
        let entries: Vec<_> = known.entries.iter().map(|(key, _)| key.as_str()).collect();
        assert_eq!(entries, told, "{more}");
        let is_whole = told == ["accounts.main"];
        assert_eq!(known.accounts.len(), usize::from(is_whole), "{more}");
    }

    let nothing = with(
        ", docker: {cache: false}",
        "runtimes: {default: appleContainer, tart: {enabled: false}}",
    );
    let bitbucket = "accounts: [{name: main, forge: bitbucket, scope: acme/ci}]\n";
    let known = settings(&format!("{bitbucket}{nothing}")).strict_refusals(|_| false);
    assert!(
        known.accounts[0].reason.contains("this fleet has no Tart pool"),
        "{known:?}"
    );
    let labels = settings(&format!("{bitbucket}{}", linux("tux"))).strict_refusals(|_| false);
    assert_eq!(
        labels.entries[0].1,
        "isolation: strict refuses this: this Tart image is Linux without a linux label, or macOS with one, so its \
         Bitbucket runner would take steps meant for the other system. Give a Linux image (or its pool) a linux label and \
         a macOS one none, or set isolation: shared (docs/isolation.md)"
    );
}

/// What Tart says of an image counts more than its name, and an account's own labels count too.
#[test]
fn an_image_is_what_tart_says_it_is() {
    let bitbucket = |labels: &str| {
        let account = format!("accounts: [{{name: main, forge: bitbucket, scope: acme/ci, labels: [{labels}]}}]");
        settings(&format!("{account}\nimage: own\nbase_image: my-vm"))
    };
    for (labels, system, is_refused) in [
        ("ci", None, false),
        ("ci", Some(HostOs::MacOs), false),
        ("ci", Some(HostOs::Linux), true),
        ("linux", None, false),
        ("linux", Some(HostOs::MacOs), true),
        ("linux", Some(HostOs::Linux), false),
    ] {
        let mut systems = Systems::default();
        systems.set("own", system);
        let refusals = bitbucket(labels).refusals_with(&systems, |_| OneJob::Held);
        assert_eq!(refusals.refuse_all_of("main"), is_refused, "{labels} {system:?}");
    }
}

/// `StrictRefusalTests` for `oneJobServerInVM`, and `IsolationStampTests` for `softnet`.
#[test]
fn a_vm_is_not_a_place_for_every_strict_job() {
    use RuntimeId::{AppleContainer, Host, Tart};
    let both = settings(&format!("{PLAIN}runtimes: {{default: tart}}"));
    let refusals = both.refusals(|_| OneJob::Missing);
    let refused = [Tart, AppleContainer, Host].map(|runtime| refusals.refuse("main", runtime));
    assert_eq!(refused, [true, false, true]);
    let known = both.strict_refusals(|_| true);
    let (key, why) = &known.entries[0];
    assert_eq!(key, "accounts.main on tart");
    assert!(
        why.contains("only in a strict container, and a job in a VM can be root and read it"),
        "{why}"
    );
    // No container could take them.
    let alone = settings("").refusals(|_| OneJob::Missing);
    assert!(alone.refuse_all_of("main"));
    assert!(!settings("").refusals(|_| OneJob::Held).refuse("main", Tart));

    let created = Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
    let stamped = |more: &str| {
        let fleet = settings(more);
        let mut record = VmRecord::new("kinhin-1", VmPhase::Ready, created);
        fleet.stamp(
            &mut record,
            Some(fleet.pools.default()),
            &fleet.accounts[0],
            &Systems::default(),
        );
        (fleet, record)
    };
    let (open, plain) = stamped("isolation: shared");
    let (sealed, behind) = stamped("isolation: shared\ntart_softnet: true");
    assert_eq!([plain.softnet, behind.softnet], [Some(false), Some(true)]);
    assert_eq!(stamped("").1.softnet, Some(true));
    assert!(!sealed.meets_guest_settings(&plain) && sealed.meets_guest_settings(&behind));
    assert!(open.meets_guest_settings(&behind));
    assert!(open.route_of(&behind).isolation.requires_softnet && !open.route_of(&plain).isolation.requires_softnet);
}

const IMAGES: &str = "labels: [self-hosted, macos, arm64]
image: base
runtimes: {default: tart}
images:
  - {name: xcode, labels: [xcode], base_image: 'ghcr.io/cirruslabs/macos-tahoe-xcode:latest', min_idle: 1}
  - {name: pinned, labels: [Xcode, xcode-26], update: auto}
  - {name: linux, labels: [linux], base_image: 'ghcr.io/cirruslabs/ubuntu:latest', toolchains: {specs: [go@1.22.0]}}
";

/// `NamedImageRoutingTests`
#[test]
fn each_image_is_a_pool_with_its_own_labels() {
    use RuntimeId::Tart;
    let fleet = settings(IMAGES);
    let image = |labels: &[&str]| fleet.pools.image_for(&owned(labels)).unwrap().image.clone();
    for (labels, expected) in [
        (&["self-hosted", "macOS", "XCODE"][..], "xcode"),
        (&["xcode", "xcode-26"], "pinned"),
        (&["self-hosted", "macos"], "base"),
        (&[], "base"),
        (&["linux", "go-1-22-0"], "linux"),
        // Only a tool that the image has is one to ask for.
        (&["linux", "go-1-23-4"], "linux"),
    ] {
        assert_eq!(image(labels), expected, "{labels:?}");
    }
    let labels = |name| fleet.labels_on(Tart, name).join(" ");
    assert_eq!(labels(None), "self-hosted macos arm64");
    // The default one goes by its own name too.
    assert_eq!(labels(Some("base")), labels(None));
    assert_eq!(labels(Some("xcode")), "self-hosted macos arm64 xcode");
    assert!(labels(Some("linux")).starts_with("self-hosted arm64 linux "));
    assert_eq!(labels(Some("gone")), labels(None));

    let keys: Vec<_> = fleet.pools.iter().map(|pool| pool.key().to_string()).collect();
    assert_eq!(keys, ["tart", "tart/xcode", "tart/pinned", "tart/linux"]);
    assert!(fleet.pools.has_images() && fleet.pools.named().next().is_none());
    assert!(!settings(IMAGE).pools.has_images());
    // A Linux VM is not one of the two that macOS allows, so here only the host is a limit.
    assert_eq!(fleet.shares.caps[&Tart], 2);
    let small = settings(&format!("max_runners: 9\nvm: {{cpu: 1, memory_gb: 2}}\n{IMAGES}"));
    assert_eq!(small.shares.caps[&Tart], 8);
    let modes: Vec<_> = fleet
        .followed
        .iter()
        .map(|followed| (&*followed.image.image, followed.mode.as_str()))
        .collect();
    let expected = [
        ("base", "notify"),
        ("xcode", "notify"),
        ("pinned", "auto"),
        ("linux", "notify"),
    ];
    assert_eq!(modes, expected);
    let job = ForgeJob {
        labels: Some(owned(&["xcode"])),
        ..ForgeJob::new("Build")
    };
    assert_eq!(fleet.key_for(&job, Tart), Some(IdleKey::image("xcode")));
}

/// `NamedImageRoutingTests.testAJobNoImageOrBasePoolCanRunIsUnservable`
#[test]
fn a_job_that_no_vm_can_run_says_why() {
    let fleet = settings(IMAGES);
    let why = fleet.pools.unservable(&owned(&["self-hosted", "gpu"]));
    assert_eq!(why.unwrap(), "no configured image or base runner provides gpu");
    for labels in [&["xcode"][..], &["macos"], &[]] {
        assert_eq!(fleet.pools.unservable(&owned(labels)), None, "{labels:?}");
    }
    assert_eq!(settings(PLAIN).pools.unservable(&owned(&["gpu"])), None);
    let labelled = settings(IMAGE);
    assert_eq!(labelled.pools.unservable(&owned(&["big"])), None);
}

#[test]
fn a_vm_is_built_from_the_image_of_its_pool() {
    use RuntimeId::Tart;
    let fleet = settings(IMAGES);
    let created = Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
    let mut record = VmRecord::new("kinhin-1", VmPhase::Cloning, created);
    let systems = Systems::default();
    fleet.stamp(
        &mut record,
        Some(fleet.pools.of(Tart, Some("xcode"))),
        &fleet.accounts[0],
        &systems,
    );
    assert_eq!((record.image.as_deref(), record.pool.as_deref()), (Some("xcode"), None));
    let route = fleet.route_of(&record);
    assert_eq!((route.image.as_str(), route.container_pool), ("xcode", None));
    let refusals = fleet.refusals(|_| OneJob::Held);
    assert_eq!(fleet.misfit(&record, &refusals, &systems), None);
    record.image = Some("gone".to_owned());
    let why = fleet.misfit(&record, &refusals, &systems);
    assert_eq!(why, Some("its image is no longer configured"));
    record.image = None;
    record.isolation = Some("shared".to_owned());
    assert_eq!(
        fleet.misfit(&record, &refusals, &systems),
        Some(crate::isolation::UNFIT)
    );
}

/// Not in Swift, which starts a VM that never gets the job.
#[test]
fn a_job_that_the_default_runtime_cannot_take_goes_where_its_labels_are() {
    use RuntimeId::{AppleContainer, Docker, Tart};
    let account = "accounts: [{name: main, forge: FORGE, scope: acme/ci, labels: [node]}]\n";
    let find = |forge: &str, more: &str, labels: &[&str]| {
        let instance = if forge == "gitea" {
            "gitea, instance: 'https://git.example.com'"
        } else {
            forge
        };
        let fleet = settings(&format!("{}{more}", account.replace("FORGE", instance)));
        let job = ForgeJob {
            labels: Some(owned(labels)),
            ..ForgeJob::new("Build")
        };
        fleet.runtime_for("main", &job)
    };
    let mixed = "labels: [self-hosted, macos, arm64]
image: base
images: [{name: xcode, labels: [xcode, beta]}]
container: {platform: linux/arm64, pools: {node: {image: a, labels: [node]}, big: {image: b, labels: [linux, big]}, off: \
                 {image: c, labels: [gone], enabled: false}}}
docker: {image: runner, platform: linux/amd64}
runtimes: {default: tart}
";
    let none = |labels: &str| Err(format!("no pool has runners with all of [{labels}]"));
    for (labels, expected) in [
        (&["self-hosted", "node"][..], Ok(AppleContainer)),
        (&["LINUX", "Big"], Ok(AppleContainer)),
        (&["self-hosted", "X64"], Ok(Docker)),
        // What fits the default stays there, as does a label that nobody here knows.
        (&["self-hosted", "macos"], Ok(Tart)),
        (&["xcode", "beta"], Ok(Tart)),
        (&["gpu"], Ok(Tart)),
        (&["gone"], Ok(Tart)),
        (&[], Ok(Tart)),
        // Images leave the jobs that none of them claims to the default one.
        (&["xcode"], Ok(Tart)),
        // `big` does not take it without `linux`.
        (&["self-hosted", "big"], none("self-hosted, big")),
        (&["macos", "node", "gpu"], none("macos, node")),
        (&["x64", "arm64"], none("x64, arm64")),
    ] {
        assert_eq!(find("gitea", mixed, labels), expected, "{labels:?}");
    }
    // Bitbucket gives the labels of the account to every runner.
    assert_eq!(find("gitea", mixed, &["node"]), Ok(AppleContainer));
    let shared = format!("{mixed}isolation: shared\n");
    assert_eq!(find("bitbucket", &shared, &["node"]), Ok(Tart));
    // Without a pool of the architecture nothing starts, and the reason is said.
    assert_eq!(find("gitea", PLAIN, &["linux", "x64"]), none("x64"));
}

/// `JobSizingTests`: a container that borrows may be as large as all there is, and a VM only as its share.
#[test]
fn a_job_may_ask_for_what_its_runtime_may_use() {
    use RuntimeId::{AppleContainer, Tart};
    let sizing = |borrows: bool| {
        let runtimes = format!("{{default: tart, budget: {{appleContainer: 0.5}}, borrow_idle: {borrows}}}");
        settings(&format!(
            "{PLAIN}runtimes: {runtimes}\njob_resources: {{enabled: true}}"
        ))
        .sizing
    };
    let (half, all) = (Budget::new(4, 16), Budget::new(8, 32));
    let shares = BTreeMap::from([(Tart, half), (AppleContainer, half)]);
    for (borrows, container) in [(false, half), (true, all)] {
        let sizing = sizing(borrows).unwrap();
        assert_eq!(sizing.shares, shares);
        assert_eq!(
            sizing.budgets,
            BTreeMap::from([(Tart, half), (AppleContainer, container)])
        );
    }
    assert_eq!(settings(PLAIN).sizing, None);
}
