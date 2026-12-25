//! Containers under `isolation: strict`: the parts of `GuestFirewallTests`, `StrictKernelSurfaceTests`,
//! `StrictRefusalTests` and `ContainerNetworksTests` about Apple containers.

use std::path::PathBuf;
use std::time::Duration;

use kinhin_domain::{IsolationMode, Runtime, RuntimeError, ShellResult, Timestamp};
use kinhin_runtimes::{Error, HostInterface, firewall_init_image};
use tokio_util::sync::CancellationToken;

use super::{Mac, VMINIT};
use crate::fake::{Answer, failure, ok};
use crate::{id, provider, route};

const HARDENED: &str = "--cap-drop ALL --cap-add CHOWN --cap-add DAC_OVERRIDE --cap-add FOWNER --cap-add FSETID \
    --cap-add KILL --cap-add SETGID --cap-add SETUID --cap-add NET_BIND_SERVICE";
const KERNEL: &str = "--kernel-arg sysctl.user.max_user_namespaces=0 \
    --kernel-arg sysctl.kernel.unprivileged_bpf_disabled=1 --kernel-arg sysctl.kernel.io_uring_disabled=2";

fn mac() -> Mac {
    let mut mac = Mac::new();
    mac.bench.host.interfaces = || {
        let interface = |name: &str, address: [u8; 4], prefix| HostInterface {
            name: name.to_owned(),
            address: address.into(),
            prefix,
        };
        Ok(vec![
            interface("bridge100", [192, 168, 64, 1], 24),
            interface("en0", [203, 0, 113, 20], 28),
        ])
    };
    mac
}

async fn provision(mac: &Mac, cancel: &CancellationToken) -> Result<(), RuntimeError> {
    let route = route(IsolationMode::Strict);
    mac.runtime().provision(&id("kinhin-1"), &route, cancel).await
}

fn assert_nothing_left(mac: &Mac, step: &str) {
    assert_eq!(mac.tool().containers(), [""; 0], "{step}");
    assert_eq!(mac.tool().networks(), [""; 0], "{step}");
    assert_eq!(mac.bench.leftovers(), [""; 0].map(PathBuf::from), "{step}");
}

/// testAStrictAppleContainerBootsTheInitImageWithThisMacsNetworks, testAStrictAppleContainerTurnsTheKernelFeaturesOff and
/// `testStrictContainersGetTheirOwnNetwork`, whole and in order.
#[tokio::test]
async fn it_starts_with_the_firewall_a_network_of_its_own_and_a_smaller_kernel() {
    let mac = mac();
    let cancel = CancellationToken::new();
    provision(&mac, &cancel).await.unwrap();
    let tag = firewall_init_image(VMINIT);
    let calls = mac.tool().calls();
    let build = &calls[4];
    let context = build.arguments.last().unwrap();
    let file = std::path::Path::new(context).join("Dockerfile").display().to_string();
    let archive = std::path::Path::new(context).join("vminit.oci.tar");
    assert_eq!(calls[3].arguments[..4], ["image", "save", VMINIT, "--output"]);
    assert_eq!(calls[3].arguments[4], archive.display().to_string());
    assert_eq!(
        build.arguments,
        [
            "build",
            "--file",
            &file,
            "--target",
            "initfs",
            "--platform",
            "linux/arm64",
            "--tag",
            &tag,
            context
        ]
    );
    assert_eq!(build.timeout, Duration::from_mins(15));
    let lines = mac.lines();
    assert_eq!(
        lines[..3],
        [
            "list --all --quiet".to_owned(),
            "system property list --format json".to_owned(),
            format!("image inspect {tag}"),
        ]
    );
    assert_eq!(
        lines[5..],
        [
            "network create --label com.rabinapps.kinhin.instance=kinhin-1 kinhin-net-kinhin-1".to_owned(),
            format!(
                "run --detach --name kinhin-1 --cpus 4 --memory 8192M {HARDENED} --init-image {tag} --kernel-arg \
                 kinhin_block=192.168.64.0/24,203.0.113.16/28 {KERNEL} --dns 1.1.1.1 --dns 1.0.0.1 --network \
                 kinhin-net-kinhin-1 --rm img /bin/bash -lc"
            ),
            "exec kinhin-1 /bin/bash -c".to_owned(),
        ]
    );
    let probe = calls.last().unwrap().arguments.last().unwrap();
    assert!(
        probe.contains("for address in \"$gateway\" 203.0.113.20 192.168.64.1; do"),
        "{probe}"
    );
    assert!(probe.contains("/proc/sys/user/max_user_namespaces"), "{probe}");
    assert!(!probe.contains("Seccomp"), "{probe}");

    // The image is there now, and goes with the container.
    let runtime = mac.runtime();
    runtime
        .provision(&id("kinhin-2"), &route(IsolationMode::Strict), &cancel)
        .await
        .unwrap();
    assert_eq!(mac.lines().iter().filter(|line| line.starts_with("build")).count(), 1);
    for name in ["kinhin-1", "kinhin-2"] {
        runtime.teardown(&id(name)).await.unwrap();
    }
    assert_nothing_left(&mac, "the end");
}

// testOtherModesGetNoFirewall, testOtherModesKeepTheKernelsDefaults
#[tokio::test]
async fn other_modes_get_none_of_it() {
    let mac = mac();
    for (name, mode) in [("kinhin-1", IsolationMode::Shared), ("kinhin-2", IsolationMode::Off)] {
        let cancel = CancellationToken::new();
        mac.runtime().provision(&id(name), &route(mode), &cancel).await.unwrap();
    }
    let start = "run --detach --name kinhin-1 --cpus 4 --memory 8192M --rm img /bin/bash -lc";
    let lines = mac.lines();
    assert_eq!((lines.len(), lines[1].as_str()), (4, start));
}

/// testAStrictContainerIsNotStartedWithWideningFlags, testAStrictContainerIsNotStartedWithDockerInside
#[tokio::test]
async fn a_pool_with_more_access_starts_no_strict_container() {
    let mut mac = mac();
    mac.settings.default_pool.flags = vec!["--ssh".to_owned()];
    let cancel = CancellationToken::new();
    let error = provision(&mac, &cancel).await.unwrap_err();
    assert!(matches!(provider(&error), Error::StrictRefused(_)));
    assert_eq!(
        error.to_string(),
        "isolation: strict refuses this: flags: --ssh widens its access. Remove it, or set isolation: shared for the \
         repositories that need it (docs/isolation.md)"
    );
    // Not even one that is there already.
    mac.tool().put_container("kinhin-1", true);
    mac.settings.default_pool.flags.clear();
    mac.settings.default_pool.docker = true;
    let error = provision(&mac, &cancel).await.unwrap_err();
    assert!(error.to_string().contains("(docker: true)"), "{error}");
    assert_eq!(mac.lines(), [""; 0]);
}

// testAContainerTheRulesDoNotHoldInIsRemovedAndFailsProvision, testAFailedRunRemovesTheNetwork
#[tokio::test]
async fn whatever_fails_leaves_nothing_behind() {
    let leak = ShellResult {
        exit_code: 1,
        stdout: "not blocked: 192.168.64.1: Connection refused\n".to_owned(),
        stderr: String::new(),
    };
    let no = || failure("no");
    for (step, results, message) in [
        (
            "kinhin-firewall-holds",
            vec![leak],
            "isolation: strict firewall: kinhin-1 is not held in: not blocked: 192.168.64.1: Connection refused",
        ),
        ("run", vec![no()], "container: starting a container from img failed: no"),
        (
            "network create",
            vec![no()],
            "container: creating network kinhin-net-kinhin-1, which isolation: strict needs (macOS 26 or later); the \
             container was not started failed: no",
        ),
        (
            "property list",
            vec![ok("{}")],
            "isolation: strict firewall: `container system property list` names no init image (vminit): kinhin needs \
             Apple container 1.7 or later for isolation: strict. no error output (exit 0)",
        ),
        (
            "property list",
            vec![no()],
            "isolation: strict firewall: `container system property list` names no init image (vminit): kinhin needs \
             Apple container 1.7 or later for isolation: strict. no",
        ),
    ] {
        let mac = mac();
        mac.tool().next(step, results.into_iter().map(Answer::Result));
        let error = provision(&mac, &CancellationToken::new()).await.unwrap_err();
        assert_eq!(error.to_string(), message);
        assert_nothing_left(&mac, step);
    }
    for (answers, end) in [
        (vec![no(), no()], format!("pulling {VMINIT} failed: no")),
        (vec![no(), ok(""), no()], format!("saving {VMINIT} failed: no")),
        (vec![ok("")], "unpacking the init image failed: ".to_owned()),
    ] {
        let mac = mac();
        let mut answers = answers.into_iter().map(Answer::Result);
        mac.tool().next("image save", answers.next());
        mac.tool().next("image pull", answers.next());
        mac.tool().next("image save", answers.next());
        let error = provision(&mac, &CancellationToken::new()).await.unwrap_err();
        assert!(matches!(provider(&error), Error::Firewall(_)));
        assert!(error.to_string().contains(&end), "{error}");
        assert_nothing_left(&mac, &end);
    }
    let mac = mac();
    mac.tool().next("build", [Answer::Result(no())]);
    let error = provision(&mac, &CancellationToken::new()).await.unwrap_err();
    let tag = firewall_init_image(VMINIT);
    assert_eq!(
        error.to_string(),
        format!("isolation: strict firewall: building {tag} failed: no (kinhin's log has the whole output)")
    );
    assert_nothing_left(&mac, "build");
}

#[tokio::test]
async fn the_init_image_is_downloaded_when_it_is_not_there() {
    let mac = mac();
    mac.tool().next("image save", [Answer::Result(failure("not found"))]);
    mac.tool().next("image pull", [Answer::Result(ok(""))]);
    provision(&mac, &CancellationToken::new()).await.unwrap();
    assert_eq!(mac.lines()[4], format!("image pull {VMINIT}"));
}

#[tokio::test]
async fn cancelling_at_any_step_leaves_nothing_behind() {
    for step in [
        "property list",
        "image inspect",
        "image save",
        "build",
        "network create",
        "run",
        "kinhin-firewall-holds",
    ] {
        let mac = mac();
        mac.tool().next(step, [Answer::Hangs]);
        let cancel = CancellationToken::new();
        let (result, ()) = tokio::join!(provision(&mac, &cancel), async {
            let calls = || mac.tool().calls();
            while !calls().last().is_some_and(|call| call.line().contains(step)) {
                tokio::task::yield_now().await;
            }
            cancel.cancel();
        });
        assert!(matches!(result, Err(RuntimeError::Cancelled)), "{step}");
        assert_nothing_left(&mac, step);
    }
    for pulled in [Answer::Missing, Answer::Result(ok(""))] {
        let mac = mac();
        let saved = [Answer::Result(failure("no")), Answer::Missing];
        mac.tool().next("image save", saved);
        mac.tool().next("image pull", [pulled]);
        let error = provision(&mac, &CancellationToken::new()).await.unwrap_err();
        assert!(matches!(provider(&error), Error::Command(_)));
        assert_nothing_left(&mac, "image");
    }
}

// testARecoveredStrictContainerIsProbedToo
#[tokio::test]
async fn a_container_that_was_there_is_probed_again() {
    let mac = mac();
    mac.tool().put_container("kinhin-1", false);
    provision(&mac, &CancellationToken::new()).await.unwrap();
    assert_eq!(
        mac.lines(),
        ["list --all --quiet", "start kinhin-1", "exec kinhin-1 /bin/bash -c"]
    );
    mac.tool().always("kinhin-firewall-holds", ok("reached 192.168.64.1\n"));
    mac.tool().always("delete --force", failure("busy"));
    let error = provision(&mac, &CancellationToken::new()).await.unwrap_err();
    assert!(error.to_string().ends_with("is not held in: reached 192.168.64.1"));
    assert_eq!(
        mac.bench.logged().last().unwrap(),
        "kinhin-1: removing the container its firewall does not hold in failed: container: removing container kinhin-1 \
         failed: busy"
    );
}

#[tokio::test]
async fn a_network_that_cannot_be_removed_is_left_to_the_sweep() {
    let mut mac = mac();
    mac.bench.host.interfaces = || Ok(Vec::new());
    mac.tool().next("run", [Answer::Result(failure("no"))]);
    mac.tool().next("network delete", [Answer::Result(failure("busy"))]);
    assert!(provision(&mac, &CancellationToken::new()).await.is_err());
    let run = mac.lines().into_iter().find(|line| line.starts_with("run")).unwrap();
    assert!(!run.contains("kinhin_block"), "this Mac has no address: {run}");
    assert_eq!(
        mac.bench.logged().last().unwrap(),
        "kinhin-1: removing its network failed: container: deleting network kinhin-net-kinhin-1 failed: busy"
    );
    assert_eq!(mac.tool().networks(), ["kinhin-net-kinhin-1"]);

    // testTheSweepRemovesOrphans
    let now = Timestamp::parse_iso8601("2026-01-01T00:10:00Z").unwrap();
    let runtime = mac.runtime();
    runtime.sweep_leftovers(Duration::from_mins(20), now).await.unwrap();
    assert_eq!(mac.tool().networks().len(), 1, "too young");
    runtime.sweep_leftovers(Duration::from_mins(5), now).await.unwrap();
    assert_nothing_left(&mac, "the sweep");
}
