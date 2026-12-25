//! What a VM is kept away from: `TartSoftnetRulesTests`, `TartSoftnetTests`, `TartNetworkRetryTests` and
//! `TartHostDevicesTests`.

use std::env::split_paths;
use std::io;
use std::net::Ipv4Addr;
use std::time::Duration;

use kinhin_domain::{IsolationMode, IsolationPolicy, JobOrigin, RepoRoute, Runtime, RuntimeError};
use kinhin_runtimes::{Error, HostInterface, NetworkOverlap};
use tokio_util::sync::CancellationToken;

use super::{Mac, Run, provision, ready};
use crate::fake::{Answer, failure, ok};
use crate::{id, provider, route};

const REFUSED: &str = "Error: failed to create vmnet network: VMNET_FAILURE";

fn interface(name: &str, address: [u8; 4]) -> HostInterface {
    HostInterface {
        name: name.to_owned(),
        address: Ipv4Addr::from(address),
        prefix: 24,
    }
}

fn at_home() -> Vec<HostInterface> {
    // The same address on two interfaces.
    let office = [203, 0, 113, 7];
    vec![
        interface("en0", office),
        interface("en1", office),
        interface("en2", [10, 0, 0, 2]),
    ]
}

#[test]
fn a_network_of_vms_that_another_one_shares_is_found() {
    let mut mac = Mac::new();
    assert_eq!(mac.runtime().network_overlaps(), []);
    mac.bench.host.interfaces = || Err(io::Error::other("no answer"));
    assert_eq!(mac.runtime().network_overlaps(), []);
    let logged = "tart: could not compare the network of the VMs with those of this Mac: no answer";
    assert_eq!(mac.bench.logged(), [logged]);

    mac.bench.host.interfaces = || {
        let mut all = at_home();
        all.extend([
            interface("bridge100", [192, 168, 64, 1]),
            interface("bridge101", [10, 0, 0, 1]),
            interface("bridge0", [10, 1, 0, 2]),
            interface("bridgehead", [10, 1, 0, 1]),
        ]);
        Ok(all)
    };
    let overlap = NetworkOverlap {
        vms: "10.0.0.0/24 (bridge101)".to_owned(),
        other: "10.0.0.0/24 (en2)".to_owned(),
    };
    assert_eq!(mac.runtime().network_overlaps(), [overlap]);
}

fn strict() -> RepoRoute {
    route(IsolationMode::Strict)
}

/// A shared VM that was behind Softnet before.
fn behind_softnet() -> RepoRoute {
    RepoRoute {
        isolation: IsolationPolicy::new(IsolationMode::Shared, true, JobOrigin::Trusted).requiring_softnet(),
        ..route(IsolationMode::Shared)
    }
}

#[tokio::test(start_paused = true)]
async fn a_strict_vm_is_sealed_from_the_mac_its_addresses_and_multicast() {
    let mut mac = Mac::new();
    mac.bench.host.interfaces = || Ok(at_home());
    provision(&mac.runtime(), "kinhin-1", &strict()).await.unwrap();
    let expected = [
        "run",
        "--no-graphics",
        "--no-clipboard",
        "--no-audio",
        "--net-softnet",
        "--net-softnet-block=out @host,in 0.0.0.0/0,out 224.0.0.0/4,out 10.0.0.2/32,out 203.0.113.7/32",
        "--net-softnet-allow=out proto udp @host port 53,out proto tcp @host port 53,out proto udp @host port 67,in @host",
        "kinhin-1",
    ];
    assert_eq!(mac.started()[0].arguments, expected);
    // It always gets the options about the devices.
    assert!(!mac.lines().contains(&"run --help".to_owned()));
}

#[tokio::test(start_paused = true)]
async fn other_vms_are_behind_softnet_when_asked_for() {
    for (route, softnet, expected) in [
        (route(IsolationMode::Shared), false, false),
        (route(IsolationMode::Off), false, false),
        (route(IsolationMode::Shared), true, true),
        (behind_softnet(), false, true),
    ] {
        let mut mac = Mac::new();
        mac.settings.softnet = softnet;
        provision(&mac.runtime(), "kinhin-1", &route).await.unwrap();
        let mut run = vec!["run", "--no-graphics", "--no-clipboard", "--no-audio"];
        run.extend(expected.then_some("--net-softnet"));
        run.push("kinhin-1");
        assert_eq!(mac.started()[0].arguments, run);
    }
}

/// Tart takes the first Softnet on the path, which must be the one that was found.
#[tokio::test(start_paused = true)]
async fn the_softnet_that_was_found_is_first_on_the_path() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    provision(&runtime, "kinhin-1", &strict()).await.unwrap();
    let path: Vec<_> = split_paths(&mac.started()[0].path).collect();
    let folder = runtime.softnet().unwrap().parent().unwrap().to_owned();
    let early = mac.bench.disk.path().join("early");
    assert_eq!(path, [folder.clone(), early, folder]);
}

#[tokio::test(start_paused = true)]
async fn a_vm_never_starts_with_less_than_it_was_asked_for() {
    let mut mac = Mac::new();
    mac.bench.host.path = None;
    mac.settings.softnet = true;
    for (route, reason) in [
        (strict(), "isolation: strict"),
        (route(IsolationMode::Shared), "tart_softnet: true"),
    ] {
        let error = provision(&mac.runtime(), "kinhin-1", &route).await.unwrap_err();
        let expected =
            format!("softnet was not found, and {reason} needs it; install it with: brew install openai/tools/softnet");
        assert_eq!(error.to_string(), expected);
    }
    let mut mac = Mac::new();
    mac.bench.host.interfaces = || Err(io::Error::other("no answer"));
    let error = provision(&mac.runtime(), "kinhin-1", &strict()).await.unwrap_err();
    assert!(matches!(provider(&error), Error::HostAddresses(_)), "{error}");
    assert_eq!(mac.lines(), [""; 0]);
}

#[tokio::test(start_paused = true)]
async fn a_refused_network_is_tried_again_and_nothing_else_is() {
    let mac = Mac::new();
    mac.plan([Run::Ends(false, REFUSED), Run::Ends(false, REFUSED), Run::Goes]);
    provision(&mac.runtime(), "kinhin-1", &strict()).await.unwrap();
    assert_eq!(mac.started().len(), 3);
    assert_eq!(
        mac.bench.logged()[1..],
        [
            "kinhin-1: macOS refused the VM's network (1/6)",
            "kinhin-1: macOS refused the VM's network (2/6)"
        ]
    );

    let mac = Mac::new();
    mac.plan((0..7).map(|_| Run::Ends(false, REFUSED)));
    let error = provision(&mac.runtime(), "kinhin-1", &strict()).await.unwrap_err();
    assert!(
        error
            .to_string()
            .starts_with("tart run kinhin-1 failed: macOS refused 6 networks"),
        "{error}"
    );
    assert_eq!(mac.started().len(), 6);

    for (said, message) in [
        (
            "softnet: not root",
            "tart run kinhin-1 failed: exit status: 1: softnet: not root",
        ),
        ("", "tart run kinhin-1 failed: exit status: 1"),
    ] {
        let mac = Mac::new();
        mac.plan([Run::Ends(false, said)]);
        let error = provision(&mac.runtime(), "kinhin-1", &strict()).await.unwrap_err();
        assert_eq!(error.to_string(), message);
    }

    // A VM that was shut down at once.
    let mac = Mac::new();
    mac.plan([Run::Ends(true, "")]);
    provision(&mac.runtime(), "kinhin-1", &strict()).await.unwrap();
}

#[tokio::test(start_paused = true)]
async fn a_start_that_is_watched_can_be_cancelled() {
    let mac = Mac::new();
    let (runtime, id, cancel) = (mac.runtime(), id("kinhin-1"), CancellationToken::new());
    let route = strict();
    let (result, ()) = tokio::join!(runtime.provision(&id, &route, &cancel), async {
        tokio::time::sleep(Duration::from_millis(120)).await;
        cancel.cancel();
    });
    assert!(matches!(result, Err(RuntimeError::Cancelled)), "{result:?}");
    assert_eq!(mac.started().len(), 1);
    // Not started again after that either.
    let (mac, cancel) = (Mac::new(), CancellationToken::new());
    mac.plan([Run::Cancelled(cancel.clone(), REFUSED)]);
    let result = mac.runtime().provision(&id, &route, &cancel).await;
    assert!(matches!(result, Err(RuntimeError::Cancelled)), "{result:?}");
    assert_eq!(mac.started().len(), 1);
}

#[tokio::test(start_paused = true)]
async fn an_old_tart_is_not_given_an_option_it_does_not_know() {
    let too_old = "this tart is too old to keep VMs off this Mac's clipboard and microphone: upgrade it (brew upgrade \
                   openai/tools/tart)";
    for (help, options, warning) in [
        (Answer::Result(ok("--no-audio")), vec!["--no-audio"], too_old),
        (
            Answer::Result(failure("no")),
            vec!["--no-clipboard", "--no-audio"],
            "could not ask tart for its options: tart run --help failed: no",
        ),
    ] {
        let mac = Mac::new();
        mac.tool().next("run --help", [help]);
        provision(&mac.runtime(), "kinhin-1", &route(IsolationMode::Shared))
            .await
            .unwrap();
        let arguments = mac.started()[0].arguments.clone();
        assert_eq!(arguments[2..arguments.len() - 1], options);
        assert_eq!(mac.bench.logged()[1], format!("tart: {warning}"));
    }
}

/// A new kinhin finds the VM of the last one, and still knows its key.
#[tokio::test(start_paused = true)]
async fn a_strict_vm_is_taken_over_with_its_key() {
    let mac = Mac::new();
    provision(&mac.runtime(), "kinhin-1", &strict()).await.unwrap();
    ready(&mac.runtime(), "kinhin-1").await.unwrap();
    let next = mac.runtime();
    next.require_verified_connections(&id("kinhin-1"));
    provision(&next, "kinhin-1", &strict()).await.unwrap();
    mac.tool().always("exec", failure("no agent"));
    ready(&next, "kinhin-1").await.unwrap();
    assert_eq!(mac.started().len(), 1);
    let logged = mac.bench.logged();
    let kept = "kinhin-1: could not renew the guest's SSH host key (tart exec kinhin-1 bash failed: no agent); keeping \
                the pinned one";
    assert_eq!(logged.last().unwrap(), kept);
}
