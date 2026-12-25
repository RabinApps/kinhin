//! The sections of the report that say more than their rows.

use kinhin_core::storage::{StoragePlace, StorageProblem, StorageState};
use kinhin_domain::{RuntimeHealth, RuntimeId};
use kinhin_fleet::PoolWithoutRoom;
use kinhin_images::InstalledImage;
use kinhin_plan::scale::Budget;
use kinhin_schema::rpc::{DoctorReply, DoctorReplyTartBaseImage};

use super::*;
use crate::{ContainerFindings, TartFindings};

fn on_a_mac(more: &str) -> Exam {
    Exam {
        os: HostOs::MacOs,
        config: ConfigFound::Good(Box::new(apple_config(more))),
        ..healthy()
    }
}

fn missing(tool: &str) -> RuntimeHealth {
    RuntimeHealth::Missing {
        tool: tool.to_owned(),
        fix: "install it".to_owned(),
    }
}

/// `DoctorReportTests` on `storage`
#[test]
fn a_folder_whose_disk_is_away_is_in_the_way() {
    assert_eq!(report(healthy()).storage, None);
    let state = |place: StoragePlace, problem: Option<&str>| StorageState {
        place,
        path: "/Volumes/big/folder".into(),
        mount_point: Some("/Volumes/big".into()),
        problem: problem.map(|problem| StorageProblem {
            place,
            path: "/Volumes/big/folder".into(),
            problem: problem.to_owned(),
            fix: "mount it".to_owned(),
        }),
    };
    let good = state(StoragePlace::TartHome, None);
    let bad = state(StoragePlace::ToolchainCache, Some("the volume is not mounted"));
    for (storage, is_ready) in [(vec![good.clone()], true), (vec![good, bad.clone()], false)] {
        let reply = report(Exam { storage, ..healthy() });
        assert_eq!(reply.ready, is_ready);
        let section = reply.storage.as_ref().unwrap();
        let first = &section.paths[0];
        assert_eq!(
            (section.ok, first.ok, first.key.as_str()),
            (is_ready, true, "tart_home")
        );
        assert_eq!((first.problem.as_ref(), first.fix.as_ref()), (None, None));
        assert!(first.mount_point.as_ref().unwrap().ends_with("big"));
        if let Some(second) = section.paths.get(1) {
            let said = (second.ok, second.problem.as_deref(), second.fix.as_deref());
            assert_eq!(said, (false, Some("the volume is not mounted"), Some("mount it")));
            let why = bad.problem.as_ref().unwrap().to_string();
            assert_eq!(row(&reply, "storage-toolchain_cache_path"), (false, why.as_str(), None));
        }
    }
}

#[test]
fn a_pool_that_never_fits_is_in_the_way() {
    let stuck = |key: &str, reason: &str| PoolWithoutRoom {
        key: key.to_owned(),
        container_pool: None,
        reason: reason.to_owned(),
    };
    let reply = report(Exam {
        stuck: vec![
            stuck("docker", "no room"),
            stuck("tart", "too big"),
            stuck("tart/xcode", "too big"),
        ],
        ..healthy()
    });
    assert!(!reply.ready);
    let rows = reply.checks.iter().filter(|check| check.id.starts_with("room-"));
    let rows: Vec<_> = rows.map(|row| (row.id.as_str(), row.detail.as_str())).collect();
    assert_eq!(rows, [("room-docker", "no room"), ("room-tart", "too big")]);
}

#[test]
fn images_are_only_known_when_every_runtime_said_its_own() {
    let image = InstalledImage {
        runtime: RuntimeId::Docker,
        name: "old".to_owned(),
        size_gb: Some(3),
        is_configured: false,
        is_owned: true,
        is_required: false,
        used_by: Vec::new(),
        toolchains: Vec::new(),
    };
    for is_complete in [true, false] {
        let reply = report(Exam {
            images: Some(ImageFindings {
                installed: BTreeMap::from([("docker", vec![image.clone()])]),
                is_complete,
            }),
            ..healthy()
        });
        assert_eq!(reply.image_total_gb, Some(BTreeMap::from([("docker".to_owned(), 3)])));
        assert_eq!(reply.image_prune.unwrap().count, 1);
        let is_named = |name: &str| reply.not_checked.iter().any(|other| other == name);
        assert_eq!([is_named("imagePrune"), is_named("imageTotalGB")], [!is_complete; 2]);
    }
}

/// `containerSection`
#[test]
fn the_containers_of_a_mac_have_a_section() {
    let section = |more: &str, found: ContainerFindings| {
        let reply = report(Exam {
            container: Some(found),
            stuck: vec![PoolWithoutRoom {
                key: "appleContainer/big".to_owned(),
                container_pool: Some("big".to_owned()),
                reason: "too big".to_owned(),
            }],
            container_budget: Some(Budget { cpu: 6, memory_gb: 24 }),
            ..on_a_mac(more)
        });
        reply.container.unwrap()
    };
    let one = "container: {image: runner}";
    let found = section(one, container_found());
    assert_eq!(
        (found.state.as_str(), found.ok, found.image_found),
        ("ready", true, true)
    );
    assert_eq!((found.image.as_str(), found.fix, found.pools), ("runner", None, None));

    let without = |image: &str| ContainerFindings {
        missing_images: Some(Ok(vec![image.to_owned()])),
        ..container_found()
    };
    let found = section(one, without("runner"));
    let prepare = "kinhin image prepare --container --target runner";
    assert_eq!((found.image_found, found.fix.as_deref()), (false, Some(prepare)));

    let pools = "container: {pools: {big: {image: a, cpus: 4, memory_gb: 8, labels: [b]}, small: {image: b, max: 2}}}";
    let found = section(pools, without("b"));
    let prepare = "kinhin image prepare --container --pool small";
    assert_eq!((found.image.as_str(), found.fix.as_deref()), ("b", Some(prepare)));
    let pools = found.pools.unwrap();
    let said = pools
        .iter()
        .map(|pool| (pool.name.as_str(), pool.fits, pool.image_found, pool.max));
    assert_eq!(
        said.collect::<Vec<_>>(),
        [("big", false, true, None), ("small", true, false, Some(2))]
    );
    let big = &pools[0];
    assert_eq!(
        (big.cpus, big.memory_gb, big.budget_cpu, big.budget_memory_gb),
        (4, 8, 6, 24)
    );
    assert!(!big.docker && big.platform == "linux/arm64");

    for (health, blocked, state, fix) in [
        (missing("container"), None, "missing", "install it"),
        (
            missing("container"),
            Some("macOS is too old"),
            "missing",
            "macOS is too old",
        ),
        (
            RuntimeHealth::Broken("it sleeps".to_owned()),
            None,
            "broken",
            "it sleeps",
        ),
        (
            RuntimeHealth::TimedOut("it is slow".to_owned()),
            None,
            "broken",
            "it is slow",
        ),
    ] {
        let found = section(
            one,
            ContainerFindings {
                health,
                blocked: blocked.map(str::to_owned),
                missing_images: None,
                ..container_found()
            },
        );
        assert_eq!((found.state.as_str(), found.fix.as_deref()), (state, Some(fix)));
        assert!(!found.ok && !found.image_found);
    }
}

fn with_tart(more: &str, found: TartFindings) -> DoctorReply {
    report(Exam {
        tart: Some(found),
        ..on_a_mac(more)
    })
}

/// `tartSection`
#[test]
fn tart_has_a_section() {
    let old = "Gatekeeper blocked the un-notarized binary (openai/homebrew-tools#27)";
    let repair = &["kinhin setup repair tart"][..];
    for (health, blocked, state, reason, commands) in [
        (RuntimeHealth::Ready, None, "healthy", None, &[][..]),
        (missing("tart"), None, "missing", None, repair),
        (missing("tart"), Some("too old"), "missing", Some("too old"), &[]),
        (
            missing("tart (notarization rollback)"),
            None,
            "killedOnLaunch",
            Some(old),
            repair,
        ),
        (
            RuntimeHealth::Broken("it crashed".to_owned()),
            None,
            "broken",
            Some("it crashed"),
            repair,
        ),
        (
            RuntimeHealth::TimedOut("it is slow".to_owned()),
            None,
            "timedOut",
            Some("it is slow"),
            &[],
        ),
    ] {
        let is_ready = health.is_ready();
        let found = TartFindings {
            health,
            blocked: blocked.map(str::to_owned),
            ..tart_found()
        };
        let tart = with_tart("image: base", found).tart.unwrap();
        assert_eq!(
            (tart.state.as_str(), tart.ok, tart.reason.as_deref()),
            (state, is_ready, reason)
        );
        assert_eq!(tart.repair_commands, commands);
    }
    assert_eq!(report(healthy()).tart, None);
}

/// `tartBaseImageSection` and `baseImageCheck`
#[test]
fn the_base_of_the_vms_is_looked_at() {
    let look = |base: &str, place| {
        let found = TartFindings {
            base: place,
            ..tart_found()
        };
        let reply = with_tart(&format!("base_image: '{base}'"), found);
        let row = reply.checks.iter().find(|check| check.id == "base-image");
        let row = row.map(|row| (row.ok, row.detail.clone(), row.action.clone()));
        reply.tart_base_image.zip(row)
    };
    let state = |base: &DoctorReplyTartBaseImage| (base.state.clone(), base.ok, base.pinned);
    let text = str::to_owned;

    let (base, row) = look("ubuntu", Some(TartImage::Registry)).unwrap();
    assert_eq!(
        (state(&base), base.reference.as_str()),
        ((text("known"), true, false), "ubuntu")
    );
    let drift = "tag is mutable (ghcr.io/cirruslabs/ubuntu:latest) — bakes may drift; pin a digest with `kinhin image \
                 digest ghcr.io/cirruslabs/ubuntu:latest`";
    assert_eq!(base.warning.as_deref(), Some(drift));
    assert_eq!(row, (true, format!("starts from the image ubuntu · {drift}"), None));

    let (base, row) = look("my-vm", Some(TartImage::Local)).unwrap();
    assert_eq!((state(&base), base.warning), ((text("local"), true, false), None));
    assert_eq!(row, (true, text("starts from local VM my-vm"), None));

    let pinned = format!("ghcr.io/me/base@sha256:{}", "a".repeat(64));
    let (base, _) = look(&pinned, Some(TartImage::Registry)).unwrap();
    assert_eq!(state(&base), (text("unknown"), true, true));
    let foreign = "kinhin does not know this image: the next prepare shows if it is there";
    assert_eq!(base.warning.as_deref(), Some(foreign));

    let (base, row) = look("my-vm", Some(TartImage::Missing)).unwrap();
    assert_eq!(state(&base), (text("unknown"), false, false));
    let fix = base.fix.unwrap();
    assert!(
        fix.starts_with("not a pre-configured image and no local VM named 'my-vm' — set base_image to"),
        "{fix}"
    );
    assert_eq!(row, (false, format!("my-vm — {fix}"), Some(text("fix_base_image"))));

    // Nobody could look.
    assert_eq!(look("my-vm", None), None);
}

#[test]
fn softnet_is_in_the_security_section() {
    let softnet = |more: &str, has_softnet| {
        let found = TartFindings {
            has_softnet,
            ..tart_found()
        };
        let security = with_tart(more, found).security.unwrap();
        [
            security.softnet_enabled,
            security.softnet_required,
            security.softnet_installed,
        ]
    };
    assert_eq!(softnet("isolation: strict", true), [Some(true); 3]);
    assert_eq!(softnet("isolation: shared", false), [Some(false); 3]);
    let everywhere = "isolation: shared\ntart_softnet: true";
    assert_eq!(softnet(everywhere, false), [Some(true), Some(true), Some(false)]);
    let security = report(healthy()).security.unwrap();
    assert_eq!((security.softnet_enabled, security.softnet_installed), (None, None));
}

#[test]
fn a_machine_that_takes_more_jobs_is_worth_a_warning() {
    let warns = |more: &str| {
        let exam = Exam {
            config: ConfigFound::Good(Box::new(config(more))),
            ..healthy()
        };
        let warnings = report(exam).security.unwrap().warnings;
        warnings.iter().any(|text| text.starts_with("vm.ephemeral is false: "))
    };
    assert!(warns("isolation: shared\nvm: {ephemeral: false}"));
    assert!(!warns("isolation: strict\nvm: {ephemeral: false}"));
    assert!(!warns("isolation: shared"));
}
