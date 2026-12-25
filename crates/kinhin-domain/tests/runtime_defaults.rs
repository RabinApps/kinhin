//! What a [`Runtime`] that only has the required methods answers.
#![expect(clippy::unwrap_used, reason = "helpers of these tests")]

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Mutex;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{
    InstanceId, InstanceNaming, InstanceState, OutputSink, RegistrationRequest, RepoRoute, Runtime, RuntimeError,
    RuntimeHealth, RuntimeId, Secret, ShellResult, Timestamp,
};
use tokio_util::sync::CancellationToken;

/// Lists `present`, or cannot be asked when it is `None`.
struct Minimal {
    present: Option<Vec<InstanceId>>,
}

#[async_trait]
impl Runtime for Minimal {
    fn id(&self) -> RuntimeId {
        RuntimeId::Docker
    }

    async fn health(&self) -> RuntimeHealth {
        RuntimeHealth::Ready
    }

    async fn provision(
        &self,
        _id: &InstanceId,
        _route: &RepoRoute,
        _cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        Ok(())
    }

    async fn await_ready(
        &self,
        _id: &InstanceId,
        _timeout: Duration,
        _cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        Ok(None)
    }

    async fn exec_registration(
        &self,
        _id: &InstanceId,
        _ip: Option<&str>,
        _script: Secret<String>,
        _timeout: Duration,
        _cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        Ok(ShellResult::default())
    }

    async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        self.present.clone().ok_or(RuntimeError::Cancelled)
    }

    async fn registration_script(&self, _request: RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError> {
        Ok(Secret::new(String::new()))
    }

    async fn teardown(&self, _id: &InstanceId) -> Result<(), RuntimeError> {
        Ok(())
    }
}

fn id(name: &str) -> InstanceId {
    InstanceNaming::default().instance_id(name).unwrap()
}

#[tokio::test]
async fn a_listed_instance_is_running_and_any_other_gone() {
    let runtime = Minimal {
        present: Some(vec![id("kinhin-1")]),
    };
    runtime.require_verified_connections(&id("kinhin-1"));
    assert_eq!(runtime.state(&id("kinhin-1")).await.unwrap(), InstanceState::Running);
    assert_eq!(runtime.state(&id("kinhin-2")).await.unwrap(), InstanceState::Gone);
    let states = runtime
        .states(&[id("kinhin-2"), id("kinhin-1"), id("kinhin-1")])
        .await
        .unwrap();
    let expected = BTreeMap::from([
        (id("kinhin-1"), InstanceState::Running),
        (id("kinhin-2"), InstanceState::Gone),
    ]);
    assert_eq!(states, expected);
}

#[tokio::test]
async fn a_failed_listing_never_reads_as_gone() {
    let runtime = Minimal { present: None };
    assert!(matches!(
        runtime.state(&id("kinhin-1")).await,
        Err(RuntimeError::Cancelled)
    ));
    assert!(matches!(
        runtime.states(&[id("kinhin-1")]).await,
        Err(RuntimeError::Cancelled)
    ));
}

#[tokio::test]
async fn a_runtime_measures_nothing_unless_it_says_so() {
    let runtime = Minimal {
        present: Some(vec![id("kinhin-1")]),
    };
    let usage = runtime.usage(&CancellationToken::new()).await.unwrap();
    assert_eq!(usage, BTreeMap::new());
}

#[tokio::test]
async fn a_runtime_has_one_pool_and_leaves_nothing_unless_it_says_so() {
    let runtime = Minimal { present: None };
    assert_eq!(runtime.pools_without_image().await.unwrap(), BTreeSet::new());
    let missing = runtime.vm_images_missing(&["base".to_owned()]).await.unwrap();
    assert_eq!(missing, BTreeSet::new());
    assert_eq!(runtime.vm_image_version("base").await, None);
    assert!(!runtime.keeps_runner_outside(&id("kinhin-1")));
    let now = Timestamp::from_reference_seconds(0.0).unwrap();
    runtime.sweep_leftovers(Duration::ZERO, now).await.unwrap();
}

#[tokio::test]
async fn a_runtime_shares_no_instance_between_strict_runners_unless_it_says_so() {
    let runtime = Minimal { present: Some(vec![]) };
    assert_eq!(runtime.guest_os("image").await, None);
    let (id, cancel) = (id("kinhin-1"), CancellationToken::new());
    let removed = runtime.remove_runner(&id, None, 1, Duration::ZERO, &cancel).await;
    assert_eq!(
        removed.unwrap_err().to_string(),
        "this runtime cannot remove one runner of an instance"
    );
}

#[tokio::test]
async fn a_runtime_has_no_live_output_unless_it_says_so() {
    let runtime = Minimal { present: Some(vec![]) };
    let written = Mutex::new(String::new());
    let sink = |chunk: &str| written.lock().unwrap().push_str(chunk);
    let result = runtime
        .stream_exec(
            &id("kinhin-1"),
            None,
            "tail",
            Duration::from_secs(1),
            &CancellationToken::new(),
            &sink,
        )
        .await;
    assert!(matches!(result, Err(RuntimeError::StreamUnsupported)));
    assert_eq!(*written.lock().unwrap(), "");
    OutputSink::write(&sink, "a function is a sink");
    assert_eq!(*written.lock().unwrap(), "a function is a sink");
}
