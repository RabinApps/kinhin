//! `ContainerNetworksTests` in Swift, without the container runtime around it.

use std::future::{Ready, ready};
use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{HostOs, InstanceId, InstanceNaming, RuntimeError, Timestamp};
use kinhin_runtimes::{ContainerNetworks, Error, OrphanSweep, Tool};
use kinhin_testkit::control::FakeError;
use tokio_util::sync::CancellationToken;

use crate::fake::{Answer, FakeDocker, failure, ok};
use crate::{Bench, id, provider};

const CREATE: &str = "network create --label com.rabinapps.kinhin.instance=kinhin-1 kinhin-net-kinhin-1";
const LIST: &str = "network list --format json";
const DELETE: &str = "network delete kinhin-net-kinhin-1";
const TAKEN: &str = "Error: network kinhin-net-kinhin-1 Already Exists";

fn networks(bench: &Bench) -> ContainerNetworks {
    ContainerNetworks::new(Tool::new("/usr/local/bin/container".into(), bench.services.clone()))
}

/// One entry as `container network list --format json` prints it (1.7.1).
fn entry(name: &str, instance: Option<&str>, created: &str) -> String {
    let labels = instance.map(|instance| format!(r#""com.rabinapps.kinhin.instance":"{instance}""#));
    format!(
        r#"{{"configuration":{{"creationDate":"{created}","labels":{{{}}},"mode":"nat","name":"{name}"}},"id":"{name}"}}"#,
        labels.unwrap_or_default()
    )
}

fn listing(entries: &[String]) -> kinhin_domain::ShellResult {
    ok(&format!("[{}]", entries.join(",")))
}

fn ours() -> kinhin_domain::ShellResult {
    listing(&[entry("kinhin-net-kinhin-1", Some("kinhin-1"), "2026-01-01T00:00:00Z")])
}

fn foreign() -> kinhin_domain::ShellResult {
    listing(&[entry("kinhin-net-kinhin-1", None, "2026-01-01T00:00:00Z")])
}

fn lines(docker: &Arc<FakeDocker>) -> Vec<String> {
    docker.calls().iter().map(crate::fake::Call::line).collect()
}

#[tokio::test]
async fn an_instance_gets_a_network_named_and_labelled_after_it() {
    let bench = Bench::new(HostOs::MacOs);
    bench.docker.always("create", ok("kinhin-net-kinhin-1\n"));
    let name = networks(&bench)
        .create(&id("kinhin-1"), &CancellationToken::new())
        .await
        .unwrap();
    assert_eq!(name, "kinhin-net-kinhin-1");
    assert_eq!(lines(&bench.docker), [CREATE]);
    assert_eq!(bench.docker.calls()[0].program, "/usr/local/bin/container");
}

/// testAnEarlierNetworkOfTheSameInstanceIsReused, testSomeoneElsesNetworkOfThatNameIsNotUsed and
/// testNoNetworkMeansNoContainer
#[tokio::test]
async fn a_taken_name_is_used_only_when_it_is_the_instances_own() {
    let run = async |created, list| {
        let bench = Bench::new(HostOs::MacOs);
        bench.docker.always("create", created);
        bench.docker.always("list", list);
        let result = networks(&bench)
            .create(&id("kinhin-1"), &CancellationToken::new())
            .await;
        (result.map_err(|error| error.to_string()), lines(&bench.docker).len())
    };
    let refused = |detail: &str| {
        Err(format!(
            "container: creating network kinhin-net-kinhin-1, which isolation: strict needs (macOS 26 or later); the \
             container was not started failed: {detail}"
        ))
    };
    assert_eq!(
        run(failure(TAKEN), ours()).await,
        (Ok("kinhin-net-kinhin-1".to_owned()), 2)
    );
    assert_eq!(run(failure(TAKEN), foreign()).await, (refused(TAKEN), 2));
    let no_subnet = "Error: no free subnet";
    assert_eq!(run(failure(no_subnet), ours()).await, (refused(no_subnet), 1));
    let unlisted = Err("container: listing networks failed: XPC error".to_owned());
    assert_eq!(run(failure(TAKEN), failure("XPC error")).await, (unlisted, 2));

    let bench = Bench::new(HostOs::MacOs);
    bench.docker.next("", [Answer::Missing]);
    let error = networks(&bench)
        .create(&id("kinhin-1"), &CancellationToken::new())
        .await;
    assert!(matches!(provider(&error.unwrap_err()), Error::Command(_)));
}

/// testTeardownDeletesTheContainerThenItsNetwork, testTeardownLeavesNetworksKinhinDidNotCreate and
/// testTeardownFailsWhileTheNetworkCannotBeDeleted
#[tokio::test]
async fn only_the_instances_own_network_is_removed() {
    let run = async |answers: Vec<(&str, Answer)>| {
        let bench = Bench::new(HostOs::MacOs);
        for (command, answer) in answers {
            bench.docker.next(command, [answer]);
        }
        let result = networks(&bench)
            .remove(&id("kinhin-1"), &CancellationToken::new())
            .await;
        (
            result.map_err(|error| error.to_string()),
            lines(&bench.docker),
            bench.logged(),
        )
    };
    let answer = |command, result| (command, Answer::Result(result));

    let (result, calls, _) = run(vec![answer("list", ours()), answer("delete", ok(""))]).await;
    assert_eq!((result, calls), (Ok(()), vec![LIST.to_owned(), DELETE.to_owned()]));
    let (result, calls, _) = run(vec![answer("list", foreign())]).await;
    assert_eq!((result, calls), (Ok(()), vec![LIST.to_owned()]));

    let busy = || answer("delete", failure("busy"));
    let (result, ..) = run(vec![answer("list", ours()), busy(), answer("list", ours())]).await;
    let message = "container: deleting network kinhin-net-kinhin-1 failed: busy";
    assert_eq!(result, Err(message.to_owned()));
    let (result, ..) = run(vec![answer("list", ours()), busy(), answer("list", ok(" "))]).await;
    assert_eq!(result, Ok(()), "someone else deleted it meanwhile");
    let (result, ..) = run(vec![
        answer("list", ours()),
        busy(),
        answer("list", failure("XPC error")),
    ])
    .await;
    assert!(result.is_err());
    let (result, ..) = run(vec![answer("list", ours()), ("delete", Answer::Missing)]).await;
    assert!(result.is_err());

    // The sweep comes back to it.
    let (result, _, logged) = run(vec![answer("list", ok("no networks"))]).await;
    assert_eq!(result, Ok(()));
    assert_eq!(
        logged,
        [
            "kinhin-1: could not look for network kinhin-net-kinhin-1: container: listing networks failed: unexpected output shape"
        ]
    );
}

#[tokio::test]
async fn a_cancelled_removal_is_cancelled() {
    let bench = Bench::new(HostOs::MacOs);
    let cancel = CancellationToken::new();
    cancel.cancel();
    let removed = networks(&bench).remove(&id("kinhin-1"), &cancel).await;
    assert!(matches!(removed, Err(RuntimeError::Cancelled)));
}

fn sweep(naming: &InstanceNaming) -> OrphanSweep<'_> {
    OrphanSweep {
        naming,
        grace: Duration::from_mins(10),
        now: Timestamp::parse_iso8601("2026-01-02T00:00:00Z").unwrap(),
    }
}

fn containers(names: &[&str]) -> Ready<Result<Vec<InstanceId>, RuntimeError>> {
    ready(Ok(names.iter().map(|name| id(name)).collect()))
}

// testTheSweepRemovesOnlyOldNetworksOfOursWithoutAContainer
#[tokio::test]
async fn the_sweep_removes_only_old_networks_of_ours_without_a_container() {
    let (naming, cancel) = (InstanceNaming::default(), CancellationToken::new());
    let bench = Bench::new(HostOs::MacOs);
    let old = "2026-01-01T00:00:00Z";
    let ours = |name: &str, created| entry(&format!("kinhin-net-{name}"), Some(name), created);
    bench.docker.always(
        "list",
        listing(&[
            ours("kinhin-dead", old),
            ours("kinhin-stuck", old),
            ours("kinhin-live", old),
            ours("kinhin-new", "2026-01-01T23:59:00Z"),
            ours("kinhin-undated", "yesterday"),
            ours("other-1", old),
            entry("kinhin-net-kinhin-unlabelled", None, old),
            entry("kinhin-net-kinhin-mislabelled", Some("kinhin-something-else"), old),
            entry("openbao", Some("kinhin-dead"), old),
            entry("default", None, old),
        ]),
    );
    bench.docker.always("delete kinhin-net-kinhin-stuck", failure("busy"));
    bench.docker.always("delete", ok(""));
    let networks = networks(&bench);
    networks
        .sweep(sweep(&naming), containers(&["kinhin-live"]), &cancel)
        .await
        .unwrap();
    let deleted: Vec<_> = lines(&bench.docker)
        .into_iter()
        .filter(|line| line.contains("delete"))
        .collect();
    assert_eq!(
        deleted,
        [
            "network delete kinhin-net-kinhin-dead",
            "network delete kinhin-net-kinhin-stuck"
        ]
    );
    assert_eq!(
        bench.logged(),
        [
            "engine: removing orphaned container network kinhin-net-kinhin-dead: no container kinhin-dead",
            "engine: removing orphaned container network kinhin-net-kinhin-stuck: no container kinhin-stuck",
            "engine: container: deleting network kinhin-net-kinhin-stuck failed: busy",
        ]
    );
}

// testTheSweepKeepsEverythingWhenContainersCannotBeListed
#[tokio::test]
async fn the_sweep_keeps_everything_when_it_cannot_look() {
    let (naming, cancel) = (InstanceNaming::default(), CancellationToken::new());
    let down = async || Err::<Vec<InstanceId>, _>(FakeError::new("the daemon is down").into());

    let bench = Bench::new(HostOs::MacOs);
    bench.docker.next(
        "list",
        [
            Answer::Result(ours()),
            Answer::Result(failure("XPC error")),
            Answer::Result(ok("[]")),
        ],
    );
    let error = networks(&bench)
        .sweep(sweep(&naming), down(), &cancel)
        .await
        .unwrap_err();
    assert_eq!(error.to_string(), "the daemon is down");
    let error = networks(&bench)
        .sweep(sweep(&naming), down(), &cancel)
        .await
        .unwrap_err();
    assert_eq!(error.to_string(), "container: listing networks failed: XPC error");
    // Without a network there is nothing to ask about.
    networks(&bench).sweep(sweep(&naming), down(), &cancel).await.unwrap();
    assert_eq!(lines(&bench.docker), [LIST; 3]);
}

#[tokio::test]
async fn a_cancelled_sweep_stops() {
    let (naming, cancel) = (InstanceNaming::default(), CancellationToken::new());
    let bench = Bench::new(HostOs::MacOs);
    bench.docker.always("list", ours());
    let networks = networks(&bench);
    // Cancelled after the listing, so the deletion is what stops.
    let asked = async {
        cancel.cancel();
        containers(&[]).await
    };
    let swept = networks.sweep(sweep(&naming), asked, &cancel).await;
    assert!(matches!(swept, Err(RuntimeError::Cancelled)));
    assert_eq!(lines(&bench.docker), [LIST, DELETE]);
}
