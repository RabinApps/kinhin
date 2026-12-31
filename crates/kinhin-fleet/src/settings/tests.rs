use kinhin_config::{Facts, ImageUpdateMode, Machine, ScaleSet, load};
use kinhin_domain::{
    ForgeId, ForgeJob, HostArch, HostFacts, HostOs, HostSandboxMode, InstanceNaming, JobOrigin, OsVersion, RuntimeId,
    Timestamp, VmPhase,
};

use super::*;
use crate::refusals::OneJob;

const DOCKER: &str = "docker: {image: runner}\n";

pub(crate) fn host() -> HostResources {
    HostResources {
        logical_cores: 10,
        memory_gb: 36,
        free_disk_gb: 1_000,
        arch: HostArch::X86_64,
    }
}

pub(crate) fn config(text: &str, os: HostOs) -> Config {
    let facts = Facts {
        host: HostFacts {
            os,
            arch: HostArch::X86_64,
            memory_gb: 36,
            os_version: OsVersion {
                major: 26,
                minor: 0,
                patch: 0,
            },
        },
        naming: &InstanceNaming::default(),
        home: "/home/me",
        support_directory: "/home/me/kinhin",
        time_zone: "UTC",
        probe: &Machine,
    };
    load(text, &facts).unwrap().config
}

fn accounts(entries: &str) -> String {
    format!("accounts: [{entries}]\n")
}

pub(crate) fn gitea(more: &str) -> String {
    let account = "{name: main, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}";
    format!("{}{more}", accounts(account))
}

/// The settings of a fleet with the account `main`, and with `more` in its config.
pub(crate) fn settings(more: &str) -> Settings {
    Settings::on(HostOs::Linux, &config(&gitea(more), HostOs::Linux), &host()).unwrap()
}

/// The settings of a fleet with these accounts and a Docker pool, and with `more` in its config.
pub(crate) fn settings_of(entries: &str, more: &str) -> Settings {
    let text = format!("{}{DOCKER}{more}", accounts(entries));
    Settings::on(HostOs::Linux, &config(&text, HostOs::Linux), &host()).unwrap()
}

/// The same on a machine with `os`.
pub(crate) fn settings_on(os: HostOs, entries: &str, more: &str) -> Settings {
    let text = format!("{}{DOCKER}{more}", accounts(entries));
    Settings::on(os, &config(&text, HostOs::Linux), &host()).unwrap()
}

const PROJECTS: &str = "projects with toolchains or repo_file";

#[test]
fn everything_this_engine_cannot_do_is_named() {
    for (more, name) in [
        ("runtimes: {borrow_idle: true}", "runtimes.borrow_idle"),
        (
            "runtimes: {budget: {tart: 0.5}, tart: {enabled: false}}",
            "runtimes.budget",
        ),
        ("vm: {cpu: 6}", "the size in vm"),
        ("image_labels: [big]", "the settings of the Tart image"),
        ("images: [{name: other, labels: [other]}]", "images"),
        ("projects: [{pattern: acme/api, toolchains: {specs: [go]}}]", PROJECTS),
        ("projects: [{pattern: acme/*, repo_file: true}]", PROJECTS),
        (
            "projects: [{pattern: acme/web}, {pattern: acme/api, share_cache: true}]",
            "projects with share_cache",
        ),
        ("max_project_images: 3", "max_project_images"),
        ("toolchain_cache: {max_gb: 5}", "toolchain_cache"),
        ("tart_cache: {max_gb: 5}", "tart_cache"),
        ("tart_home: /big/tart", "tart_home"),
        ("container_app_root: /big/data", "container_app_root"),
        ("registry_cache_path: /big/cache", "registry_cache_path"),
        ("toolchain_cache_path: /big/cache", "toolchain_cache_path"),
        ("warm_pool: 1", "warm_pool"),
        ("warm_max_age_minutes: 5", "warm_max_age_minutes"),
        ("token_ttl: 60", "token_ttl"),
        ("tart_path: /opt/tart", "tart_path"),
        ("tart_softnet: true", "tart_softnet"),
        ("tart: {linux: {provision_script: /setup.sh}}", "tart"),
    ] {
        let config = config(&gitea(&format!("{DOCKER}{more}")), HostOs::Linux);
        assert_eq!(
            Settings::on(HostOs::Linux, &config, &host()),
            Err(Unsupported(vec![name.to_owned()])),
            "{more}"
        );
    }
}

const WINDOWS: &str = "docker: {image: runner, platform: windows/amd64}\n";

/// A fleet whose config has these accounts and Windows containers, on a machine with `os`.
fn windows(os: HostOs, entries: &str, more: &str) -> Result<Settings, Unsupported> {
    let text = format!("{}{WINDOWS}{more}", accounts(entries));
    Settings::on(os, &config(&text, os), &host())
}

const GITHUB: &str = "{name: hub, forge: github, scope: acme/api}";

#[test]
fn what_windows_containers_cannot_do_is_named() {
    let cloud = "{name: cloud, forge: bitbucket, scope: acme/api}";
    let more = "runners_per_vm: 2\nrunner_sandbox: true\nisolation: shared";
    let relay = "{name: relay, forge: kinhin-relay, scope: m-1}";
    let Unsupported(found) = windows(HostOs::Linux, &format!("{GITHUB}, {cloud}, {relay}"), more).unwrap_err();
    assert_eq!(
        found,
        [
            "docker.platform: windows/amd64, which only runs on Windows",
            "account 'cloud' (forge: bitbucket, with docker.platform: windows/amd64)",
            "account 'relay' (forge: kinhin-relay, with docker.platform: windows/amd64)",
            "runners_per_vm above 1 with docker.platform: windows/amd64",
            "runner_sandbox with docker.platform: windows/amd64",
        ]
    );
    let near = "{name: near, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}";
    let others = [
        "{name: a, forge: gitlab, scope: acme/api}",
        "{name: b, forge: buildkite, scope: acme/main}",
        "{name: c, forge: azuredevops, scope: Default, instance: 'https://dev.azure.com/acme'}",
    ];
    let all = format!("{GITHUB}, {near}, {}", others.join(", "));
    windows(HostOs::Windows, &all, "").unwrap();
}

#[test]
fn runners_in_windows_containers_say_what_they_are() {
    for (labels, expected) in [
        (
            "labels: [self-hosted, Linux, macos, arm64, Windows, big]",
            "self-hosted big windows kinhin-docker x64",
        ),
        ("labels: [self-hosted, x64]", "self-hosted x64 windows kinhin-docker"),
    ] {
        let fleet = windows(HostOs::Windows, GITHUB, labels).unwrap();
        assert_eq!(fleet.labels_on(RuntimeId::Docker, None).join(" "), expected);
    }
}

/// Hyper-V keeps the containers from the machine, but nothing keeps them from the network.
#[test]
fn strict_refuses_windows_containers() {
    let refusals = |isolation: &str| {
        let fleet = windows(HostOs::Windows, GITHUB, isolation).unwrap();
        (
            fleet.refusals(|_| OneJob::Held).refuse("hub", RuntimeId::Docker),
            fleet.strict_refusals(|_| false).entries,
        )
    };
    let (is_refused, entries) = refusals("isolation: strict");
    assert!(is_refused);
    let keys: Vec<_> = entries.iter().map(|(key, _)| key.as_str()).collect();
    assert_eq!(keys, ["docker"]);
    let why = &entries[0].1;
    assert!(why.contains("no firewall for Windows containers"), "{why}");
    assert_eq!(refusals("isolation: shared"), (false, Vec::new()));
}

/// A Windows PC with Hyper-V VMs of 4 CPUs and 8 GB, and with `more` in its config.
fn hyperv(entries: &str, more: &str) -> Result<Settings, Unsupported> {
    let text = format!("{}hyperv: {{image: 'C:\\base.vhdx'}}\n{more}", accounts(entries));
    Settings::on(HostOs::Windows, &config(&text, HostOs::Windows), &host())
}

#[test]
fn hyper_v_vms_need_github() {
    let near = "{name: near, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}";
    let more = "runners_per_vm: 2\nrunner_sandbox: true\nisolation: shared";
    let Unsupported(found) = hyperv(&format!("{GITHUB}, {near}"), more).unwrap_err();
    assert_eq!(
        found,
        [
            "account 'near' (forge: gitea, with hyperv)",
            "runners_per_vm above 1 with hyperv",
            "runner_sandbox with hyperv",
        ]
    );
}

#[test]
fn runners_in_hyper_v_vms_say_what_they_are() {
    let labels = |more: &str| {
        let fleet = hyperv(GITHUB, more).unwrap();
        assert_eq!(fleet.default_runtime(), RuntimeId::HyperV);
        fleet.labels_on(RuntimeId::HyperV, None).join(" ")
    };
    assert_eq!(
        labels("labels: [self-hosted, Linux, macos, arm64, Windows, big]"),
        "self-hosted big windows kinhin-hyperv x64"
    );
    // A job that asks for a general name expects Linux or macOS.
    let placed = "placement: {enabled: true, sizes: {small: {cpus: 1}}}";
    assert_eq!(labels(placed), "self-hosted windows kinhin-hyperv x64");
    let own = format!(
        "{}hyperv: {{image: 'C:\\base.vhdx', fleet_labels: false}}",
        accounts(GITHUB)
    );
    let own = Settings::on(HostOs::Windows, &config(&own, HostOs::Windows), &host()).unwrap();
    assert_eq!(
        own.labels_on(RuntimeId::HyperV, None).join(" "),
        "windows kinhin-hyperv x64"
    );
}

#[test]
fn strict_refuses_hyper_v_vms() {
    let refusals = |isolation: &str| {
        let fleet = hyperv(GITHUB, isolation).unwrap();
        let is_refused = fleet.refusals(|_| OneJob::Held).refuse("hub", RuntimeId::HyperV);
        (is_refused, fleet.strict_refusals(|_| false).entries)
    };
    let (is_refused, entries) = refusals("isolation: strict");
    assert!(is_refused);
    assert_eq!(entries[0].0, "hyperv");
    assert!(
        entries[0]
            .1
            .contains("nobody has shown yet that kinhin's rules keep Hyper-V VMs off the network")
    );
    assert_eq!(refusals("isolation: shared"), (false, Vec::new()));
}

/// The machine has 8 CPUs and 32 GB for them.
#[test]
fn hyper_v_vms_never_get_more_than_there_is() {
    let docker = "docker: {image: runner, platform: windows/amd64, cpus: 2, memory_gb: 4}\n";
    for (more, expected) in [
        ("", 2),
        ("reserve: {cpu: 6}", 1),
        ("reserve: {cpu: 8}", 0),
        (
            &*format!("{docker}runtimes: {{default: docker, routes: [{{pattern: acme/api, runtime: hyperV}}]}}"),
            2,
        ),
        (
            &*format!(
                "{docker}runtimes: {{default: docker, budget: {{hyperV: 0.5}}, routes: [{{pattern: acme/api, runtime: \
                 hyperV}}]}}"
            ),
            1,
        ),
    ] {
        let fleet = hyperv(GITHUB, more).unwrap();
        assert_eq!(fleet.shares.caps.get(&RuntimeId::HyperV), Some(&expected), "{more}");
        let full = "this machine has no room for a Hyper-V VM";
        let is_told = fleet.notes.iter().any(|note| note.starts_with(full));
        assert_eq!(is_told, expected == 0, "{more}");
    }
    let fleet = hyperv(GITHUB, "reserve: {cpu: 8}").unwrap();
    let why = fleet.no_room(fleet.pools.default());
    assert!(why.starts_with("Hyper-V has no room"), "{why}");
    assert!(why.contains("the size in `hyperv`"), "{why}");
}

/// It is for the runners outside a container. The plan goes by `disk_gb`, as a container has no limit.
#[test]
fn the_disk_in_the_docker_section_does_not_change_the_plan() {
    let sized = config(&gitea("docker: {image: runner, disk_gb: 9}"), HostOs::Linux);
    let plain = config(&gitea("docker: {image: runner}"), HostOs::Linux);
    assert_eq!(Settings::new(&sized, &host()), Settings::new(&plain, &host()));
}

#[test]
fn a_project_can_make_the_runners_of_its_account_stricter() {
    let isolation = |fleet: &str, project: &str| {
        let more = format!("isolation: {fleet}\nprojects: [{{pattern: acme/api, isolation: {project}}}]");
        settings_on(
            HostOs::Linux,
            "{name: lab, forge: gitea, instance: 'https://git.example.com', scope: acme}",
            &more,
        )
        .accounts[0]
            .isolation
    };
    assert_eq!(isolation("shared", "strict"), IsolationMode::Strict);
    // The jobs of the other repositories can land on the same runner.
    assert_eq!(isolation("strict", "none"), IsolationMode::Strict);
    assert_eq!(isolation("shared", "shared"), IsolationMode::Shared);
}

// ToolchainLabelsTests
#[test]
fn a_runner_has_the_labels_of_the_toolchains_in_its_image() {
    let text = "docker: {image: runner, base_image: 'debian:13', provision_script: /setup.sh, toolchains: {specs: \
                [node@22, go]}}\nimage_bake_timeout: 45m\nimage_updates: {mode: approve}";
    let settings = Settings::on(HostOs::Linux, &config(&gitea(text), HostOs::Linux), &host()).unwrap();
    assert!(
        settings
            .pools
            .default()
            .labels
            .ends_with(&["node".to_owned(), "node-22".to_owned()])
    );
    assert_eq!(settings.followed.len(), 1);
    let followed = &settings.followed[0];
    assert_eq!(
        (followed.image.image.as_str(), followed.image.reference.as_str()),
        ("docker:runner", "debian:13")
    );
    assert_eq!(followed.mode, ImageUpdateMode::Approve);
}

/// `ImageUpdateChecker.candidates`: every image of the pools, but for one whose base is fixed.
#[test]
fn the_images_of_the_pools_are_followed() {
    let text = "container: {base_image: 'debian:13', pools: {a: {image: one, labels: [a]}, b: {image: two, labels: [b], \
                base_image: 'ubuntu@sha256:aa'}, c: {image: one, labels: [c]}}}\nimage_updates: {mode: auto}";
    let settings = Settings::on(HostOs::MacOs, &config(&gitea(text), HostOs::MacOs), &host()).unwrap();
    // Only one has a base that can move.
    assert_eq!(settings.followed.len(), 1);
    let followed = &settings.followed[0];
    assert_eq!(
        (followed.image.image.as_str(), followed.image.reference.as_str()),
        ("container:one", "debian:13")
    );
    assert_eq!(followed.mode, ImageUpdateMode::Auto);
}

#[test]
fn a_config_for_a_mac_is_refused_in_one_error() {
    let github = accounts("{name: lab, forge: bitbucket, scope: acme/ci}");
    let routes = "[{pattern: acme/web, runtime: tart}]";
    let text = format!("{github}container: {{image: runner}}\nruntimes: {{default: appleContainer, routes: {routes}}}");
    let mut mac = config(&text, HostOs::MacOs);
    // A config file for Tart does not load here, but the engine does not trust that.
    mac.tart_enabled = true;
    let refusal = Settings::on(HostOs::Linux, &mac, &host()).unwrap_err();
    assert_eq!(
        refusal.to_string(),
        "the Rust engine only runs jobs in Docker, in Apple containers and Tart VMs on a Mac, in Hyper-V VMs on Windows or, for GitHub, GitLab, \
         Gitea, Forgejo and Bitbucket accounts, on the machine itself, and this config asks for more: a fleet without \
         docker:, Tart VMs (runtimes.tart.enabled), which only run on a Mac, container, runtimes.default, \
         runtimes.routes to a VM or an Apple container. Remove these settings or use the Swift engine"
    );
    let text = gitea("docker: {image: runner, enabled: false}");
    let refusal = Settings::on(HostOs::Linux, &config(&text, HostOs::MacOs), &host()).unwrap_err();
    assert_eq!(refusal.0[0], "a fleet without docker:");
}

#[test]
fn what_is_missing_for_a_forge_is_refused_by_name() {
    let hub = |more: &str| accounts(&format!("{{name: hub, forge: github, scope: acme/web{more}}}")) + DOCKER;
    let bucket = accounts("{name: bucket, forge: bitbucket, scope: acme/ci}");
    let to_host = "runtimes: {default: docker, routes: [{pattern: acme/api, runtime: host, consent: true}]}\n";
    let text = accounts("{name: lab, forge: gitlab, scope: acme/web}") + DOCKER + to_host;
    let refusal = Settings::on(HostOs::Linux, &config(&text, HostOs::Linux), &host()).unwrap_err();
    assert_eq!(
        refusal.0,
        ["account 'lab' (forge: gitlab, with a route to runtime: host, without isolation: shared or none)"]
    );
    let on_host = config(
        &(bucket.clone() + DOCKER + "isolation: shared\n" + to_host),
        HostOs::Linux,
    );
    assert!(
        Settings::on(HostOs::Linux, &on_host, &host()).is_ok()
            && Settings::on(HostOs::MacOs, &on_host, &host()).is_ok()
    );
    assert_eq!(
        Settings::on(HostOs::Windows, &on_host, &host()).unwrap_err().0,
        ["account 'bucket' (forge: bitbucket, with a route to runtime: host on Windows)"]
    );
    let mut cluster = on_host;
    cluster.accounts[0].forge = ForgeId::Buildkite;
    assert_eq!(
        Settings::on(HostOs::Linux, &cluster, &host()).unwrap_err().0,
        ["account 'bucket' (forge: buildkite, with a route to runtime: host)"]
    );
    let lab = accounts("{name: lab, forge: gitlab, scope: acme/web}") + DOCKER;
    for (text, is_on_host) in [
        (hub("") + to_host, true),
        (lab.clone() + "isolation: shared\n" + to_host, true),
        (lab, false),
    ] {
        let settings = Settings::on(HostOs::Linux, &config(&text, HostOs::Linux), &host()).unwrap();
        assert_eq!(settings.host.is_some(), is_on_host, "{text}");
    }
    let settings = Settings::on(
        HostOs::Linux,
        &config(&(hub("") + "labels: [Mine]"), HostOs::Linux),
        &host(),
    )
    .unwrap();
    assert_eq!(settings.fleet_labels, ["Mine"]);
    // A strict one is refused by itself, and keeps no other account from running.
    for isolation in ["strict", "shared", "none"] {
        let text = format!("{bucket}{DOCKER}isolation: {isolation}");
        Settings::on(HostOs::Linux, &config(&text, HostOs::Linux), &host()).unwrap();
    }
    for account in [
        "{name: kite, forge: buildkite, scope: acme/ci}",
        "{name: ado, forge: azuredevops, scope: Pool, labels: [kinhin], instance: 'https://dev.azure.com/acme'}",
    ] {
        let settings = Settings::on(
            HostOs::Linux,
            &config(&(accounts(account) + DOCKER), HostOs::Linux),
            &host(),
        )
        .unwrap();
        assert_eq!(settings.accounts[0].isolation, IsolationMode::Strict);
    }
}

/// `GitHubScaleSetForgeTests` on `scaleSetPlan`.
#[test]
fn each_place_where_jobs_run_has_a_scale_set() {
    let set = ScaleSet {
        name: "ci".to_owned(),
        runner_group: None,
    };
    let sets = |more: &str| {
        let sets = settings(&format!("{DOCKER}labels: [mine]\n{more}")).scale_sets(&set);
        let sets = sets.into_iter();
        sets.map(|set| (set.name, set.runtime, set.labels.join(" ")))
            .collect::<Vec<_>>()
    };
    let docker = |name: &str| (name.to_owned(), RuntimeId::Docker, "mine kinhin-docker x64".to_owned());
    assert_eq!(sets(""), [docker("ci")]);
    let to_host = "runtimes: {routes: [{pattern: acme/api, runtime: host, consent: true}]}";
    let on_host = ("ci-host".to_owned(), RuntimeId::Host, "mine kinhin-host".to_owned());
    assert_eq!(sets(to_host), [docker("ci-docker"), on_host]);
    // Its runners also have the general names, but a job of the set asks for none.
    let placed = "placement: {enabled: true, sizes: {small: {cpus: 1}}}";
    assert_eq!(sets(placed), [docker("ci")]);
    let general = settings(&format!("{DOCKER}{placed}"));
    let registered = general.labels_on(RuntimeId::Docker, None);
    assert!(registered.contains(&"kinhin-linux-small".to_owned()), "{registered:?}");
}

/// `RuntimeRoutingTests` on `labelsFor`.
#[test]
fn a_container_has_the_labels_of_the_fleet_that_fit_it() {
    for (more, labels) in [
        ("", vec!["self-hosted", "kinhin-docker", "x64"]),
        (
            "labels: [Linux, macOS, X64, kinhin-docker]",
            vec!["Linux", "X64", "kinhin-docker"],
        ),
    ] {
        assert_eq!(
            settings(&format!("{DOCKER}{more}")).pools.default().labels,
            labels,
            "{more}"
        );
    }
    let own = settings("docker: {image: runner, fleet_labels: false}");
    assert_eq!(own.pools.default().labels, ["x64", "kinhin-docker"]);
    let arm = settings("docker: {image: runner, platform: linux/arm64}");
    assert_eq!(arm.pools.default().labels, ["self-hosted", "arm64", "kinhin-docker"]);
}

/// `CapacityTests` and `RuntimeRoutingTests.testDockerPartitionRespectsMaxSlots`, for a fleet with one Docker pool.
#[test]
fn capacity_is_what_the_host_and_the_limits_leave() {
    // 10 cores and 36 GB, less the reserve of 2 and 4, in slots of 2 and 4.
    let base = "max_runners: 50\ndisk_gb: 0\n";
    for (more, docker_cap, capacity) in [
        ("disk_gb: 0\nmax_runners: 50\ndocker: {image: r}", 4, 4),
        ("disk_gb: 0\nmax_runners: 50\ndocker: {image: r, max_slots: 3}", 3, 3),
        ("disk_gb: 0\nmax_runners: 50\ndocker: {image: r, memory_gb: 16}", 2, 2),
        ("disk_gb: 0\nmax_runners: 1\ndocker: {image: r}", 4, 1),
        // The disk is looked at when an instance starts.
        ("disk_gb: 500\nmax_runners: 50\ndocker: {image: r}", 4, 4),
        ("disk_gb: 0\nreserve: {cpu: 64, memory_gb: 1}\ndocker: {image: r}", 0, 0),
    ] {
        let settings = settings(more);
        assert_eq!(
            (settings.shares.caps[&RuntimeId::Docker], settings.bounds.capacity),
            (docker_cap, capacity),
            "{more}"
        );
    }
    let default = settings(DOCKER);
    assert_eq!(default.pools.default().disk_gb, 8);
    assert_eq!(settings(&format!("{base}{DOCKER}")).pools.default().disk_gb, 0);
    assert_eq!(default.poll_interval, 20);
    assert_eq!(default.boot_timeout, Duration::from_mins(5));
}

#[test]
fn what_is_not_as_expected_is_pointed_out() {
    let image = "image: my-base is not used: it is for macOS VMs. Containers run docker.image";
    let emulated = LinuxPlatform::EMULATION_NOTICE;
    let no_room =
        "this machine has no room for a runner: `reserve` and the size in `docker` leave none, or `max_slots` is 0";
    for (config, expected) in [
        ("docker: {image: runner}", vec![]),
        ("docker: {image: runner, platform: linux/arm64}", vec![emulated]),
        ("docker: {image: runner}\nimage: my-base", vec![image]),
        ("docker: {image: runner}\nimage: tahoe-base", vec![]),
        (
            "docker: {image: runner}\nreserve: {cpu: 64, memory_gb: 1}",
            vec![no_room],
        ),
        (
            "docker: {image: runner}\nrunner_sandbox: true\nruntimes: {routes: [{pattern: acme/api, runtime: host, \
             consent: true}]}",
            vec!["runner_sandbox is on, but it is for containers: runners on this machine itself have none"],
        ),
    ] {
        assert_eq!(settings(config).notes, expected, "{config}");
    }
}

/// `IsolationEngineTests.testUnsetModeIsStrictBecauseTheJobsOriginIsUnknown` and
/// `testAnExplicitSharedFleetKeepsItsRunnersAndSudo`.
#[test]
fn isolation_decides_the_runners_and_what_they_may_do() {
    let strict = settings(DOCKER);
    assert_eq!(settings(&format!("{DOCKER}isolation: strict")), strict);
    let route = strict.route(
        IsolationPolicy::new(IsolationMode::Strict, false, JobOrigin::Unknown),
        strict.pools.default(),
    );
    assert_eq!(
        (strict.density.most(), strict.accounts()[0].isolation),
        (1, IsolationMode::Strict)
    );
    assert!(!route.runner_user_sudo && !route.runner_sandbox && route.ephemeral);
    assert_eq!(route.image, "runner");

    let shared = settings(&format!(
        "{DOCKER}isolation: shared\nrunners_per_vm: 3\nrunner_user_sudo: true"
    ));
    let policy = IsolationPolicy::new(IsolationMode::Shared, false, JobOrigin::Unknown);
    assert_eq!(shared.density.on(RuntimeId::Docker, None), 3);
    assert!(shared.route(policy, shared.pools.default()).runner_user_sudo);

    let sandboxed = settings(&format!("{DOCKER}isolation: shared\nrunner_sandbox: true"));
    assert!(
        sandboxed.route(policy, sandboxed.pools.default()).runner_sandbox
            && !sandboxed.route(policy, sandboxed.pools.default()).runner_user_sudo
    );
}

/// `IsolationStampTests`: turning on the sandbox or turning off sudo retires what was built otherwise.
#[test]
fn an_instance_must_have_what_the_guest_settings_ask() {
    let record = |runners, sandbox, sudo| {
        let created = Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
        VmRecord {
            runners,
            sandbox,
            runner_sudo: sudo,
            ..VmRecord::new("kinhin-1", VmPhase::Ready, created)
        }
    };
    let plain = settings(&format!("{DOCKER}isolation: shared"));
    let sandbox = settings(&format!("{DOCKER}isolation: shared\nrunner_sandbox: true"));
    let sudo = settings(&format!("{DOCKER}isolation: shared\nrunner_user_sudo: true"));
    for (settings, record, fits) in [
        (&plain, record(None, None, None), true),
        (&plain, record(Some(2), None, None), false),
        (&plain, record(Some(2), None, Some(false)), true),
        (&sudo, record(Some(2), None, None), true),
        (&sandbox, record(None, None, None), false),
        (&sandbox, record(None, Some(true), None), true),
    ] {
        assert_eq!(settings.meets_guest_settings(&record), fits, "{record:?}");
    }
}

/// `StrictForgeRefusalTests.testNoRunnerStartsAndTheStatusNamesTheAccount` and `testAnotherAccountStillGetsItsRunners`.
#[test]
fn a_strict_account_on_a_private_server_gets_no_runner() {
    let near = "{name: near, forge: forgejo, scope: acme, instance: 'https://10.0.0.5'}";
    let far = "{name: far, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}";
    let load = |entries: &str, more: &str| {
        let text = format!("{}{DOCKER}{more}", accounts(entries));
        Settings::on(HostOs::Linux, &config(&text, HostOs::Linux), &host()).unwrap()
    };
    let both = load(&format!("{near}, {far}"), "");
    let refused = |settings: &Settings, name| settings.refusals(|_| OneJob::Held).refuse_all_of(name);
    assert_eq!(
        both.account("near").unwrap().private_server.as_deref(),
        Some("10.0.0.5")
    );
    assert!(refused(&both, "near") && !refused(&both, "far"));
    assert_eq!(both.account("near").unwrap().name(), "near");
    assert!(both.account("other").is_none());
    assert!(refused(&load(near, ""), "near"));
    assert!(!refused(&load(near, "isolation: shared"), "near"));
}

const HOST: &str = "{pattern: acme/api, runtime: host, consent: true";

/// `HostSandboxModeTests`: the isolation of the route, else that of the fleet.
#[test]
fn a_host_route_says_how_its_jobs_run() {
    use HostSandboxMode::{Refuse, Unisolated, Warn};
    let warn = || Warn(vec!["acme/api".to_owned()]);
    for (fleet, route, expected) in [
        ("", "", warn()),
        ("isolation: shared", "", warn()),
        ("isolation: none", "", Unisolated),
        ("isolation: strict", "", Refuse("host route acme/api".to_owned())),
        ("isolation: strict", ", isolation: none", Unisolated),
        ("", ", isolation: none", Unisolated),
    ] {
        let settings = settings(&format!("{DOCKER}{fleet}\nruntimes: {{routes: [{HOST}{route}}}]}}"));
        assert_eq!(settings.host_sandbox(), expected, "{fleet} {route}");
        let is_refused = matches!(expected, Refuse(_));
        assert_eq!(settings.runs(RuntimeId::Host), !is_refused, "{fleet} {route}");
        assert_eq!(
            settings.host.unwrap().refusal().is_some(),
            is_refused,
            "{fleet} {route}"
        );
    }
    let none = settings(DOCKER);
    assert_eq!(none.host_sandbox(), Unisolated);
    assert!(!none.runs(RuntimeId::Host));
}

/// The strictest route decides, because the runners share their labels.
#[test]
fn one_route_that_needs_isolation_stops_them_all() {
    let routes = "[{pattern: acme/api@One, runtime: host, consent: true, isolation: none}, {pattern: acme/api@Two, \
                  runtime: host, consent: true}, {pattern: acme/api@Three, runtime: host, consent: true}]";
    let settings = settings(&format!("{DOCKER}isolation: strict\nruntimes: {{routes: {routes}}}"));
    assert_eq!(
        settings.host_sandbox(),
        HostSandboxMode::Refuse("host route acme/api@Two".to_owned())
    );
}

/// `RuntimeRouterTests`
#[test]
fn a_job_runs_where_its_route_or_its_label_says() {
    use RuntimeId::{Docker, Host, Tart};
    let routes = "[{pattern: Acme/API@Deploy, runtime: host, consent: true}, {pattern: acme/web, runtime: host, \
                  consent: true}, {pattern: acme/web@Lint, runtime: docker}, {pattern: 'acme/docs@', runtime: docker}]";
    let with_host = settings(&format!("{DOCKER}labels: [macos, big]\nruntimes: {{routes: {routes}}}"));
    assert_eq!(with_host.labels_on(Docker, None), ["big", "kinhin-docker", "x64"]);
    assert_eq!(with_host.labels_on(Host, None), ["macos", "big", "kinhin-host"]);
    assert_eq!(
        with_host.all_labels(),
        ["big", "kinhin-docker", "x64", "macos", "kinhin-host"]
    );
    let without = settings(DOCKER);
    assert_eq!(without.labels_on(Host, None), without.labels_on(Docker, None));
    for (repository, name, label, hint, expected) in [
        (Some("acme/api"), "deploy / production", "big", None, Host),
        (Some("acme/api"), "Deploy", "kinhin-docker", None, Host),
        (Some("acme/api"), "Build / Deploy", "big", None, Docker),
        (Some("acme/web"), "Build", "big", None, Host),
        (Some("acme/web"), "Lint", "kinhin-host", None, Docker),
        (Some("acme/docs"), "Build", "kinhin-host", None, Docker),
        (Some("acme/other"), "Build", "kinhin-host", None, Host),
        (Some("acme/other"), "Build", "kinhin-docker", None, Docker),
        (None, "Deploy", "big", None, Docker),
        (None, "Deploy", "big", Some(Host), Host),
        (Some("acme/web"), "Build", "big", Some(Tart), Host),
    ] {
        let job = ForgeJob {
            repository: repository.map(str::to_owned),
            labels: Some(vec![label.to_owned()]),
            runtime_hint: hint,
            ..ForgeJob::new(name)
        };
        assert_eq!(
            with_host.runtime_for("main", &job),
            Ok(expected),
            "{repository:?} {name} {label} {hint:?}"
        );
        assert_eq!(without.runtime_for("main", &job), Ok(Docker));
    }
}
