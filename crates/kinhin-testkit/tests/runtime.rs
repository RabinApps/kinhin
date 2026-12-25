//! The fake runtime, the suite it passes, and proof that the suite notices a runtime that breaks a rule.
#![expect(clippy::unwrap_used, reason = "helpers of these tests")]

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{
    ErrorCategory, InstanceId, InstanceNaming, InstanceState, OutputSink, RegistrationRequest, RepoRoute,
    ResourceUsage, Runtime, RuntimeError, RuntimeHealth, RuntimeId, Secret, ShellResult, VmPhases,
};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::FakeForge;
use kinhin_testkit::runtime::conformance::{
    EXIT_SCRIPT, OUTPUT, OUTPUT_SCRIPT, Subject, Violation, check_lifecycle, check_unreachable,
};
use kinhin_testkit::runtime::{FakeRuntime, RuntimeOperation};
use tokio_util::sync::CancellationToken;

const TIMEOUT: Duration = Duration::from_secs(1);

fn id(name: &str) -> InstanceId {
    InstanceNaming::default().instance_id(name).unwrap()
}

fn route() -> RepoRoute {
    RepoRoute::new("acme/widgets", "tahoe-base", true, Duration::from_mins(5))
}

fn output(exit_code: i32, stdout: &str) -> ShellResult {
    ShellResult {
        exit_code,
        stdout: stdout.to_owned(),
        stderr: String::new(),
    }
}

/// A fake that answers the suite's scripts as a shell would.
fn conforming(runtime: RuntimeId) -> FakeRuntime {
    let fake = FakeRuntime::new(runtime);
    fake.respond_to(OUTPUT_SCRIPT, output(0, OUTPUT));
    fake.respond_to(EXIT_SCRIPT, output(3, ""));
    fake
}

async fn lifecycle(runtime: &dyn Runtime) -> Result<(), Violation> {
    let (first, second) = (id("kinhin-1"), id("kinhin-2"));
    check_lifecycle(&Subject {
        runtime,
        route: &route(),
        ids: [&first, &second],
    })
    .await
}

async fn unreachable(runtime: &dyn Runtime) -> Result<(), Violation> {
    let (first, second) = (id("kinhin-1"), id("kinhin-2"));
    check_unreachable(&Subject {
        runtime,
        route: &route(),
        ids: [&first, &second],
    })
    .await
}

// The suite

#[tokio::test]
async fn the_fake_passes_as_every_runtime() {
    for runtime in RuntimeId::ALL {
        let fake = conforming(*runtime);
        assert_eq!(lifecycle(&fake).await, Ok(()), "{runtime:?}");
        assert_eq!(
            unreachable(&FakeRuntime::unreachable(*runtime)).await,
            Ok(()),
            "{runtime:?}"
        );

        let fake = conforming(*runtime);
        fake.set_live_output(&["kinhin-", "conformance"]);
        assert_eq!(lifecycle(&fake).await, Ok(()), "{runtime:?} with live output");
    }
}

#[tokio::test]
async fn a_failure_of_any_single_call_is_a_violation() {
    let clean = conforming(RuntimeId::Docker);
    clean.set_live_output(&[OUTPUT]);
    lifecycle(&clean).await.unwrap();
    for operation in RuntimeOperation::ALL {
        for successes in 0..clean.control().count(operation) {
            let fake = conforming(RuntimeId::Docker);
            fake.set_live_output(&[OUTPUT]);
            fake.control()
                .fail_after(operation, successes, || FakeError::new("injected failure").into());
            let violation = lifecycle(&fake).await.unwrap_err();
            assert_eq!(violation.found, "injected failure", "{operation:?} after {successes}");
        }
    }
}

#[tokio::test]
async fn what_the_suite_made_is_removed_after_a_violation() {
    let fake = FakeRuntime::new(RuntimeId::Docker);
    let violation = lifecycle(&fake).await.unwrap_err();
    assert!(
        violation
            .to_string()
            .starts_with("a script's output comes back: ShellResult"),
        "{violation}"
    );
    assert_eq!(fake.existing_instance_ids().await.unwrap(), []);
}

#[tokio::test]
async fn wrong_script_results_are_violations() {
    let fake = FakeRuntime::new(RuntimeId::Docker);
    fake.respond_to(OUTPUT_SCRIPT, output(0, OUTPUT));
    assert_eq!(
        lifecycle(&fake).await.unwrap_err().rule,
        "a failing script is a result with its exit code"
    );

    let fake = conforming(RuntimeId::Docker);
    fake.set_live_output(&["kinhin-"]);
    let cut = Violation {
        rule: "the followed output is complete",
        found: "\"kinhin-\"".to_owned(),
    };
    assert_eq!(lifecycle(&fake).await, Err(cut));
}

/// A way to break the contract that no planned failure shows.
#[derive(Clone, Copy, Debug)]
enum Flaw {
    LeavesNewInstancesStopped,
    ForgetsToAnswerForAnId,
    ListsNothing,
    MakesASecondCopy,
    KeepsRemovedInstances,
    RemovesEverything,
    IgnoresCancelling,
}

struct Flawed {
    fake: FakeRuntime,
    flaw: Flaw,
    provisioned: Mutex<Vec<InstanceId>>,
}

#[async_trait]
impl Runtime for Flawed {
    fn id(&self) -> RuntimeId {
        self.fake.id()
    }

    async fn health(&self) -> RuntimeHealth {
        self.fake.health().await
    }

    async fn provision(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.fake.provision(id, route, cancel).await?;
        self.provisioned.lock().unwrap().push(id.clone());
        Ok(())
    }

    async fn await_ready(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        let ip = self.fake.await_ready(id, timeout, cancel).await?;
        if matches!(self.flaw, Flaw::LeavesNewInstancesStopped) {
            self.fake.set_state(id, InstanceState::Stopped);
        }
        Ok(ip)
    }

    async fn exec_registration(
        &self,
        id: &InstanceId,
        ip: Option<&str>,
        script: Secret<String>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let ignored = CancellationToken::new();
        let cancel = if matches!(self.flaw, Flaw::IgnoresCancelling) {
            &ignored
        } else {
            cancel
        };
        self.fake.exec_registration(id, ip, script, timeout, cancel).await
    }

    async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        match self.flaw {
            Flaw::ListsNothing => Ok(vec![]),
            Flaw::MakesASecondCopy => Ok(self.provisioned.lock().unwrap().clone()),
            _ => self.fake.existing_instance_ids().await,
        }
    }

    async fn state(&self, id: &InstanceId) -> Result<InstanceState, RuntimeError> {
        self.fake.state(id).await
    }

    async fn states(&self, ids: &[InstanceId]) -> Result<BTreeMap<InstanceId, InstanceState>, RuntimeError> {
        match self.flaw {
            Flaw::ForgetsToAnswerForAnId => Ok(BTreeMap::new()),
            _ => self.fake.states(ids).await,
        }
    }

    async fn registration_script(&self, request: RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError> {
        self.fake.registration_script(request).await
    }

    async fn teardown(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        match self.flaw {
            Flaw::KeepsRemovedInstances => Ok(()),
            Flaw::RemovesEverything => {
                let all = self.fake.existing_instance_ids().await?;
                for id in &all {
                    self.fake.set_state(id, InstanceState::Gone);
                }
                Ok(())
            }
            _ => self.fake.teardown(id).await,
        }
    }
}

#[tokio::test]
async fn every_flaw_is_noticed() {
    for (flaw, rule) in [
        (Flaw::LeavesNewInstancesStopped, "a new instance runs"),
        (Flaw::ForgetsToAnswerForAnId, "an instance nobody made is gone"),
        (Flaw::ListsNothing, "a new instance runs"),
        (Flaw::MakesASecondCopy, "provisioning again leaves one running instance"),
        (Flaw::KeepsRemovedInstances, "a removed instance is gone"),
        (Flaw::RemovesEverything, "removing one instance leaves the others"),
        (Flaw::IgnoresCancelling, "a cancelled script is reported as cancelled"),
    ] {
        let runtime = Flawed {
            fake: conforming(RuntimeId::Docker),
            flaw,
            provisioned: Mutex::default(),
        };
        assert_eq!(lifecycle(&runtime).await.unwrap_err().rule, rule, "{flaw:?}");
    }
}

#[tokio::test]
async fn a_runtime_that_hides_that_it_cannot_be_asked_is_noticed() {
    let working = conforming(RuntimeId::Docker);
    let violation = unreachable(&working).await.unwrap_err();
    assert_eq!(violation.to_string(), "an unreachable runtime is not ready: Ready");

    for (hidden, rule) in [
        (vec![], "a listing that failed is an error"),
        (
            vec![RuntimeOperation::List],
            "an instance that cannot be made is an error",
        ),
        (
            vec![RuntimeOperation::List, RuntimeOperation::Provision],
            "a removal that cannot be done is an error",
        ),
    ] {
        let fake = FakeRuntime::new(RuntimeId::Docker);
        fake.set_health(RuntimeHealth::Broken("down".to_owned()));
        for operation in hidden {
            fake.control().fail_always(operation, || FakeError::new("down").into());
        }
        assert_eq!(unreachable(&fake).await.unwrap_err().rule, rule);
    }

    for (failures, rule) in [
        (1, "a state that cannot be read is an error"),
        (2, "states that cannot be read are an error"),
    ] {
        let fake = FakeRuntime::new(RuntimeId::Docker);
        fake.set_health(RuntimeHealth::Broken("down".to_owned()));
        for _ in 0..failures {
            fake.control()
                .fail_next(RuntimeOperation::List, || FakeError::new("down").into());
        }
        assert_eq!(unreachable(&fake).await.unwrap_err().rule, rule);
    }
}

// The fake

// RuntimeTests.testProvisionClonesAndBoots and testProvisionResumesAStoppedCloneWithSizingAndBoot, at trait level.
#[tokio::test]
async fn provisioning_makes_an_instance_or_starts_a_stopped_one() {
    let fake = FakeRuntime::new(RuntimeId::Tart);
    fake.provision(&id("kinhin-1"), &route(), &CancellationToken::new())
        .await
        .unwrap();
    fake.set_state(&id("kinhin-2"), InstanceState::Stopped);
    assert_eq!(fake.state(&id("kinhin-2")).await.unwrap(), InstanceState::Stopped);
    fake.provision(&id("kinhin-2"), &route(), &CancellationToken::new())
        .await
        .unwrap();
    assert_eq!(fake.state(&id("kinhin-2")).await.unwrap(), InstanceState::Running);
    assert_eq!(
        fake.control().subjects(RuntimeOperation::Provision),
        ["kinhin-1", "kinhin-2"]
    );
    assert_eq!(fake.routes(), [route(), route()]);
}

// RuntimeTests.testProvisionDoesNotRunWhenSettingResourcesFails, at trait level.
#[tokio::test]
async fn a_failed_provision_makes_nothing_and_the_next_one_works() {
    let fake = FakeRuntime::new(RuntimeId::Tart);
    fake.control()
        .fail_next(RuntimeOperation::Provision, || FakeError::new("tart set failed").into());
    let error = fake
        .provision(&id("kinhin-1"), &route(), &CancellationToken::new())
        .await
        .unwrap_err();
    assert_eq!(
        (error.to_string().as_str(), error.category()),
        ("tart set failed", ErrorCategory::Runtime)
    );
    assert_eq!(fake.existing_instance_ids().await.unwrap(), []);
    fake.provision(&id("kinhin-1"), &route(), &CancellationToken::new())
        .await
        .unwrap();
    assert_eq!(fake.existing_instance_ids().await.unwrap(), [id("kinhin-1")]);
}

#[tokio::test]
async fn a_parked_provision_has_not_made_its_instance_yet() {
    let fake = Arc::new(FakeRuntime::new(RuntimeId::Docker));
    let mut parked = fake.control().park_next(RuntimeOperation::Provision);
    let provision = tokio::spawn({
        let fake = Arc::clone(&fake);
        async move {
            fake.provision(&id("kinhin-1"), &route(), &CancellationToken::new())
                .await
        }
    });
    parked.reached().await;
    assert_eq!(fake.existing_instance_ids().await.unwrap(), []);
    parked.release_with(RuntimeError::Cancelled);
    assert!(matches!(provision.await.unwrap(), Err(RuntimeError::Cancelled)));
    assert_eq!(fake.existing_instance_ids().await.unwrap(), []);
}

#[tokio::test]
async fn a_parked_call_can_be_cancelled() {
    let fake = FakeRuntime::new(RuntimeId::Docker);
    let mut parked = fake.control().park_next(RuntimeOperation::Provision);
    let cancel = CancellationToken::new();
    let (instance, route) = (id("kinhin-1"), route());
    let (result, ()) = tokio::join!(fake.provision(&instance, &route, &cancel), async {
        parked.reached().await;
        cancel.cancel();
    });
    assert!(matches!(result, Err(RuntimeError::Cancelled)));
    assert_eq!(fake.existing_instance_ids().await.unwrap(), []);
}

#[tokio::test]
async fn only_tart_instances_have_an_address() {
    for runtime in RuntimeId::ALL {
        let fake = FakeRuntime::new(*runtime);
        fake.provision(&id("kinhin-1"), &route(), &CancellationToken::new())
            .await
            .unwrap();
        let ip = fake
            .await_ready(&id("kinhin-1"), TIMEOUT, &CancellationToken::new())
            .await
            .unwrap();
        assert_eq!(ip.is_some(), *runtime == RuntimeId::Tart, "{runtime:?}");
        assert_eq!(fake.id(), *runtime);
    }
}

#[tokio::test]
async fn nothing_runs_in_an_instance_that_is_not_running() {
    let fake = FakeRuntime::new(RuntimeId::Docker);
    let stopped = id("kinhin-1");
    fake.set_state(&stopped, InstanceState::Stopped);
    let sink = |_: &str| {};
    sink.write("");
    let errors = [
        fake.await_ready(&stopped, TIMEOUT, &CancellationToken::new())
            .await
            .unwrap_err(),
        fake.exec_registration(
            &stopped,
            None,
            Secret::new("true".to_owned()),
            TIMEOUT,
            &CancellationToken::new(),
        )
        .await
        .unwrap_err(),
        fake.stream_exec(&stopped, None, "true", TIMEOUT, &CancellationToken::new(), &sink)
            .await
            .unwrap_err(),
    ];
    assert!(
        errors
            .iter()
            .all(|error| error.to_string() == "kinhin-1 is not running"),
        "{errors:?}"
    );
    assert!(fake.scripts().is_empty());
}

#[tokio::test]
async fn a_sweep_over_many_instances_lists_once() {
    let fake = FakeRuntime::new(RuntimeId::Tart);
    fake.set_state(&id("kinhin-1"), InstanceState::Stopped);
    let states = fake.states(&[id("kinhin-1"), id("kinhin-2")]).await.unwrap();
    let expected = BTreeMap::from([
        (id("kinhin-1"), InstanceState::Stopped),
        (id("kinhin-2"), InstanceState::Gone),
    ]);
    assert_eq!(states, expected);
    assert_eq!(fake.control().count(RuntimeOperation::List), 1);
}

#[tokio::test]
async fn the_registration_script_is_built_from_the_request_and_recorded_when_it_runs() {
    let fake = FakeRuntime::new(RuntimeId::Docker);
    let (instance, route) = (id("kinhin-1"), route());
    fake.provision(&instance, &route, &CancellationToken::new())
        .await
        .unwrap();
    fake.require_verified_connections(&instance);
    assert_eq!(fake.control().count(RuntimeOperation::RequireVerifiedConnections), 1);

    let request = RegistrationRequest {
        forge: &FakeForge::gitea(),
        token: &Secret::new("gt".to_owned()),
        runner_tokens: &BTreeMap::new(),
        instance: &instance,
        runner_count: 2,
        route: &route,
        labels: None,
    };
    let script = fake.registration_script(request).await.unwrap();
    assert_eq!(
        script.expose(),
        "register kinhin-1 x2 at https://gitea.example.com with gt"
    );
    let result = fake
        .exec_registration(&instance, None, script, TIMEOUT, &CancellationToken::new())
        .await
        .unwrap();
    assert!(result.succeeded());
    assert_eq!(
        fake.scripts(),
        ["register kinhin-1 x2 at https://gitea.example.com with gt"]
    );

    fake.control()
        .fail_next(RuntimeOperation::RegistrationScript, || RuntimeError::Cancelled);
    assert!(matches!(
        fake.registration_script(request).await,
        Err(RuntimeError::Cancelled)
    ));
}

#[tokio::test]
async fn usage_is_what_the_test_says() {
    let fake = FakeRuntime::new(RuntimeId::Docker);
    let usage = ResourceUsage {
        cpu_percent: Some(12.5),
        ..ResourceUsage::default()
    };
    fake.set_usage(&id("kinhin-1"), usage);
    let cancel = CancellationToken::new();
    let found = fake.usage(&cancel).await.unwrap();
    assert_eq!(found, BTreeMap::from([(id("kinhin-1"), usage)]));

    fake.control()
        .fail_next(RuntimeOperation::Usage, || FakeError::new("down").into());
    assert_eq!(fake.usage(&cancel).await.unwrap_err().to_string(), "down");
    cancel.cancel();
    assert!(matches!(fake.usage(&cancel).await, Err(RuntimeError::Cancelled)));
}

#[tokio::test]
async fn an_image_can_be_missing() {
    let fake = FakeRuntime::new(RuntimeId::Tart);
    let images = ["a", "b"].map(str::to_owned);
    assert!(fake.vm_images_missing(&images).await.unwrap().is_empty());
    fake.lose_image("b");
    let missing = fake.vm_images_missing(&images).await.unwrap();
    assert_eq!(missing.into_iter().collect::<Vec<_>>(), ["b"]);
}

#[tokio::test]
async fn a_reply_can_be_given_once() {
    let (fake, name, go) = (
        FakeRuntime::new(RuntimeId::Docker),
        id("kinhin-1"),
        CancellationToken::new(),
    );
    fake.provision(&name, &route(), &go).await.unwrap();
    fake.respond_to("version", output(0, "2"));
    fake.respond_once_to("version", output(1, "1"));
    let mut codes = Vec::new();
    for script in ["other", "version", "version"] {
        let script = Secret::new(script.to_owned());
        let result = fake.exec_registration(&name, None, script, TIMEOUT, &go).await;
        codes.push(result.unwrap().stdout);
    }
    assert_eq!(codes, ["", "1", "2"]);
}

#[tokio::test]
async fn an_instance_can_start_in_steps() {
    let (fake, vm, go) = (
        FakeRuntime::new(RuntimeId::Tart),
        id("kinhin-1"),
        CancellationToken::new(),
    );
    assert!(fake.stop(&vm, &go).await.is_err());
    fake.clone_image(&vm, &route(), &go).await.unwrap();
    assert_eq!(fake.state(&vm).await.unwrap(), InstanceState::Stopped);
    assert!(fake.address(&vm, TIMEOUT, &go).await.is_err());
    fake.provision(&vm, &route(), &go).await.unwrap();
    assert_eq!(fake.address(&vm, TIMEOUT, &go).await.unwrap(), "192.168.64.5");
    fake.stop(&vm, &go).await.unwrap();
    assert_eq!(fake.state(&vm).await.unwrap(), InstanceState::Stopped);
    go.cancel();
    let clone = fake.clone_image(&vm, &route(), &go).await.unwrap_err();
    let address = fake.address(&vm, TIMEOUT, &go).await.unwrap_err();
    assert_eq!(
        [clone, address].map(|error| error.to_string()),
        ["the operation was cancelled"; 2]
    );
}
