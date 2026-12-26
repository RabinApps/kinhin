//! `HealingPlaybookTests`.

use super::*;

fn everything() -> Abilities {
    Abilities {
        ruled_out: BTreeSet::new(),
        installs_docker: true,
        can: |_| true,
    }
}

fn on_linux() -> Abilities {
    Abilities {
        installs_docker: false,
        ..everything()
    }
}

fn without(kinds: &[Kind]) -> Abilities {
    Abilities {
        ruled_out: kinds.iter().copied().collect(),
        ..everything()
    }
}

/// `kind` or `kind:subject` of each.
fn names(fixes: &[Remediation]) -> Vec<String> {
    let name = |fix: &Remediation| super::super::signal::key(fix.kind.as_str(), fix.subject.as_deref());
    fixes.iter().map(name).collect()
}

fn rules(signal: &Signal) -> Vec<String> {
    names(&remediations(signal, &everything()))
}

#[test]
fn each_problem_has_its_repairs() {
    let table: [(_, _, &[&str]); 9] = [
        (SignalKind::InstanceGone, "i", &["recycle_instance:i"]),
        (SignalKind::TeardownStuck, "i", &["inspect_instance:i"]),
        (SignalKind::AccountDetached, "a", &["retry_forge_attach:a"]),
        (SignalKind::Credentials, "a", &["replace_token:a"]),
        (SignalKind::QueueUnreadable, "a", &[]),
        (SignalKind::ReconcileFailing, "a", &[]),
        (SignalKind::ImageStale, "x", &["update_image:x"]),
        (SignalKind::HostPressure, "cpu", &["reclaim_idle_instances:cpu"]),
        (SignalKind::FleetIdle, "x", &["reclaim_idle_instances"]),
    ];
    for (kind, subject, expected) in table {
        assert_eq!(rules(&Signal::new(kind, "x").about(subject)), expected);
    }
    let mut refused = Signal::new(SignalKind::AccountDetached, "401").about("a");
    refused.evidence = Some(Evidence::AuthRejected);
    assert_eq!(rules(&refused), ["replace_token:a"]);
}

#[test]
fn a_full_disk_loses_its_caches_before_its_images() {
    let full = Signal::new(SignalKind::DiskPressure, "full");
    assert_eq!(
        rules(&full),
        ["prune_toolchain_cache", "prune_tart_cache", "prune_images"]
    );
    let bounded = without(&[Kind::PruneToolchainCache]);
    assert_eq!(
        names(&remediations(&full, &bounded)),
        ["prune_tart_cache", "prune_images"]
    );
    assert_eq!(
        names(&candidates(&full, &bounded)),
        ["prune_tart_cache", "prune_images"]
    );
}

#[test]
fn failing_starts_follow_what_the_runtime_says() {
    let failing = |runtime: &str, evidence| {
        let mut signal = Signal::new(SignalKind::SpawnFailures, "x").about(runtime);
        signal.evidence = evidence;
        signal
    };
    let table: [(_, _, &[&str]); 8] = [
        ("docker", Some(Evidence::RuntimeMissing), &["repair_runtime:docker"]),
        ("host", Some(Evidence::RuntimeMissing), &["repair_runtime:host"]),
        // It is a part of Windows, which only the user turns on.
        ("hyperV", Some(Evidence::RuntimeMissing), &[]),
        (
            "appleContainer",
            Some(Evidence::ContainerSystemStopped),
            &["start_container_system"],
        ),
        ("tart", Some(Evidence::TartKilledOnLaunch), &["repair_tart"]),
        ("tart", Some(Evidence::TartBroken), &["repair_tart"]),
        ("docker", Some(Evidence::RuntimeBroken), &[]),
        ("docker", None, &[]),
    ];
    for (runtime, evidence, expected) in table {
        assert_eq!(rules(&failing(runtime, evidence)), expected);
    }
    assert_eq!(
        names(&candidates(&failing("hyperV", None), &everything())),
        ["prune_images"]
    );
    let missing = failing("docker", Some(Evidence::RuntimeMissing));
    assert_eq!(
        names(&remediations(&missing, &on_linux())),
        ["review_setup:install_docker"]
    );
}

#[test]
fn each_setup_step_has_its_repair() {
    let step = |check: &str, action: Option<&str>| {
        let mut signal = Signal::new(SignalKind::SetupCheck, "x").about(check);
        signal.setup_action = action.map(str::to_owned);
        signal
    };
    for (check, action, expected) in [
        ("container-cli", "start_container_system", "start_container_system"),
        ("tart", "install_tart", "repair_runtime:tart"),
        ("tart", "reinstall_tart", "repair_tart"),
        ("tart-rollback", "rollback_tart", "repair_tart"),
        ("docker-cli", "install_docker", "repair_runtime:docker"),
        (
            "container-cli",
            "install_container_cli",
            "repair_runtime:appleContainer",
        ),
        ("host-agent", "install_host_agent", "repair_runtime:host"),
        ("account-token-work", "replace_account_token", "replace_token:work"),
        ("work", "enter_account_token", "replace_token:work"),
        ("image", "prepare_image", "prepare_image:image"),
        ("docker-image", "prepare_docker_image", "prepare_image:docker-image"),
        (
            "container-image",
            "prepare_container_image",
            "prepare_image:container-image",
        ),
        (
            "container-kernel",
            "install_container_kernel",
            "review_setup:install_container_kernel",
        ),
    ] {
        assert_eq!(rules(&step(check, Some(action))), [expected]);
    }
    assert!(rules(&step("x", None)).is_empty());
}

#[test]
fn slow_problems_wait_before_anything_is_done() {
    let ages: Vec<_> = SignalKind::ALL.iter().map(|kind| minimum_age(*kind)).collect();
    assert_eq!(ages, [0, 600, 0, 0, 60, 0, 120, 120, 0, 0, 0, 0]);
}

#[test]
fn a_model_chooses_from_what_fits_the_subject() {
    let failing = |runtime: &str| Signal::new(SignalKind::SpawnFailures, "x").about(runtime);
    let table: [(_, &[&str]); 5] = [
        ("docker", &["repair_runtime:docker", "prune_images"]),
        ("host", &["repair_runtime:host", "prune_images"]),
        (
            "appleContainer",
            &[
                "repair_runtime:appleContainer",
                "start_container_system",
                "prune_images",
            ],
        ),
        ("tart", &["repair_runtime:tart", "repair_tart", "prune_images"]),
        ("vmware", &[]),
    ];
    for (runtime, expected) in table {
        assert_eq!(names(&candidates(&failing(runtime), &everything())), expected);
    }
    assert_eq!(names(&candidates(&failing("docker"), &on_linux())), ["prune_images"]);
    let gone = Signal::new(SignalKind::InstanceGone, "x").about("i");
    assert_eq!(names(&candidates(&gone, &everything())), ["recycle_instance:i"]);
    let queue = Signal::new(SignalKind::QueueUnreadable, "x").about("a");
    assert_eq!(names(&candidates(&queue, &everything())), ["retry_forge_attach:a"]);
}

#[test]
fn a_model_is_never_offered_what_only_the_user_can_do() {
    let mut offered = 0;
    for kind in SignalKind::ALL {
        for fix in candidates(&Signal::new(*kind, "x").about("docker"), &on_linux()) {
            assert_ne!(fix.kind.tier(), Tier::Manual);
            offered += 1;
        }
    }
    assert_eq!(offered, 10);
}

#[test]
fn a_ruled_out_repair_is_never_proposed() {
    let idle = Signal::new(SignalKind::FleetIdle, "idle");
    assert!(remediations(&idle, &without(&[Kind::ReclaimIdleInstances])).is_empty());
}

#[test]
fn the_user_is_told_what_to_do() {
    let signal = Signal::new(SignalKind::SetupCheck, "bad");
    let text = |kind, subject: Option<&str>| {
        let fix = Remediation::new(kind, subject.map(str::to_owned));
        instructions(&fix, &signal)
    };
    for (kind, subject, expected) in [
        (Kind::ReplaceToken, None, "store a new token with `kinhin auth set`"),
        (
            Kind::ReplaceToken,
            Some("a"),
            "store a new token with `kinhin auth set --account a`",
        ),
        (
            Kind::PrepareImage,
            Some("docker-image"),
            "prepare it with `kinhin image prepare --docker`",
        ),
        (
            Kind::PrepareImage,
            Some("container-image"),
            "prepare it with `kinhin image prepare --container`",
        ),
        (
            Kind::PrepareImage,
            Some("image"),
            "prepare it with `kinhin image prepare`",
        ),
        (
            Kind::ReviewSetup,
            Some("install_docker"),
            "run `kinhin setup repair docker` in a terminal (it needs sudo)",
        ),
        (
            Kind::ReviewSetup,
            Some("x"),
            "run `kinhin setup status` and use the fix it lists",
        ),
        (Kind::RepairTart, None, "repair tart"),
    ] {
        assert_eq!(text(kind, subject), format!("bad — {expected}"));
    }
    for (subject, name) in [(None, "the instance"), (Some("i"), "i")] {
        let start = format!("bad — kinhin cannot remove {name}; delete it with its runtime (`tart delete`,");
        assert!(text(Kind::InspectInstance, subject).starts_with(&start));
    }
}
