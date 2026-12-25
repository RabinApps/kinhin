//! The start of a VM, step by step.

use std::time::Duration;

use kinhin_domain::{InstanceState, IsolationMode, RepoRoute, Runtime, VmPhases};
use tokio_util::sync::CancellationToken;

use super::{Mac, Run, provision, ready};
use crate::fake::{Answer, failure};
use crate::{id, route};

const WAIT: Duration = Duration::from_mins(1);

#[tokio::test(start_paused = true)]
async fn a_vm_starts_step_by_step_and_again_after_a_stop() {
    let mac = Mac::new();
    let (runtime, shared) = (mac.runtime(), route(IsolationMode::Shared));
    let (vm, go) = (id("kinhin-a"), CancellationToken::new());
    runtime.clone_image(&vm, &shared, &go).await.unwrap();
    assert_eq!(runtime.state(&vm).await.unwrap(), InstanceState::Stopped);
    assert!(mac.started().is_empty());
    for _ in 0..2 {
        provision(&runtime, "kinhin-a", &shared).await.unwrap();
        assert_eq!(runtime.address(&vm, WAIT, &go).await.unwrap(), "192.168.64.3");
        ready(&runtime, "kinhin-a").await.unwrap();
        runtime.stop(&vm, &go).await.unwrap();
        assert_eq!(runtime.state(&vm).await.unwrap(), InstanceState::Stopped);
    }
    assert_eq!(mac.started().len(), 2);
    let clones = mac.lines().iter().filter(|line| line.starts_with("clone")).count();
    assert_eq!(clones, 1);
    runtime.teardown(&vm).await.unwrap();
    assert_eq!(mac.tool().containers(), ["tahoe-base"]);
}

#[tokio::test(start_paused = true)]
async fn each_step_says_why_it_failed() {
    let mac = Mac::new();
    let (runtime, shared) = (mac.runtime(), route(IsolationMode::Shared));
    let (vm, go) = (id("kinhin-a"), CancellationToken::new());
    let unknown = RepoRoute {
        image: "nope".to_owned(),
        ..shared.clone()
    };
    assert!(runtime.clone_image(&vm, &unknown, &go).await.is_err());
    mac.tool().next("clone", [Answer::Result(failure("no space"))]);
    let error = runtime.clone_image(&vm, &shared, &go).await.unwrap_err().to_string();
    assert!(error.ends_with("no space"), "{error}");
    assert!(runtime.stop(&vm, &go).await.is_err());
    runtime.clone_image(&vm, &shared, &go).await.unwrap();
    mac.plan([Run::Ends(false, "no room for a VM")]);
    provision(&runtime, "kinhin-a", &shared).await.unwrap();
    let error = runtime.address(&vm, WAIT, &go).await.unwrap_err().to_string();
    assert!(error.contains("no room for a VM"), "{error}");
}

#[tokio::test(start_paused = true)]
async fn a_cancelled_step_does_nothing_more() {
    let mac = Mac::new();
    let (runtime, vm, cancelled) = (mac.runtime(), id("kinhin-a"), CancellationToken::new());
    cancelled.cancel();
    let shared = route(IsolationMode::Shared);
    assert!(runtime.clone_image(&vm, &shared, &cancelled).await.is_err());
    assert_eq!(mac.tool().containers().len(), 0);
}
