//! A Kinhin Relay account as the fleet sees it, over a real connection. `RelayForge.swift`.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_domain::{
    AccountName, ErrorCategory, Forge, ForgeExitSemantics, ForgeId, ForgeRegistration, JobCorrelation, JobResult,
    ResourceUsage, RunnerProcess, RuntimeId, Secret,
};
use kinhin_forges::ForgeHttp;
use kinhin_forges::relay::{RelayCredentials, RelayError, RelayForge, RelayForgeSettings, RelayServer};
use serde_json::{Value, json};
use tokio::time::timeout;

use crate::relay::{Relay, mac};
use crate::support::{Rig, server};

struct Fixture {
    relay: Relay,
    forge: RelayForge,
    saved: Arc<Mutex<Vec<String>>>,
    rig: Rig,
}

async fn connect(rig: &Rig, address: &str, saved: &Arc<Mutex<Vec<String>>>) -> Result<RelayForge, RelayError> {
    let http = ForgeHttp::new(rig.services.clone()).unwrap();
    let relay = RelayServer::new(Some(address), false, &*rig.services.redactor).unwrap();
    let saved = Arc::clone(saved);
    let settings = RelayForgeSettings {
        account: AccountName::new("relay").unwrap(),
        version: "0.2.0".to_owned(),
        facts: Arc::new(|| mac(&[(RuntimeId::Docker, 2), (RuntimeId::Tart, 1)])),
        save_token: Arc::new(move |token| {
            saved.lock().unwrap().push(token.expose().clone());
            Ok(())
        }),
    };
    let token = Secret::new("tok-1".to_owned());
    RelayForge::connect(http, RelayCredentials::new(relay, "m-1", token).unwrap(), settings).await
}

impl Fixture {
    async fn new() -> Self {
        let (relay, saved) = (Relay::start().await, Arc::default());
        let rig = Rig::new();
        let forge = connect(&rig, &relay.address, &saved).await.unwrap();
        Self {
            relay,
            forge,
            saved,
            rig,
        }
    }

    async fn listening() -> Self {
        let mut fixture = Self::new().await;
        for listener in fixture.forge.listener().unwrap().listeners() {
            listener.start().await;
        }
        fixture.relay.hear_next("Connect").await;
        fixture.until(|_| fixture.relay.tokens().len() == 1).await;
        fixture
    }

    /// Waits until the jobs that are there are as `is_so` says.
    async fn until(&self, is_so: impl Fn(&[Option<String>]) -> bool) {
        let wait = async {
            loop {
                let jobs = self.forge.queued_jobs().await.unwrap_or_default();
                let runners: Vec<_> = jobs.into_iter().map(|job| job.runner_name).collect();
                if is_so(&runners) {
                    return;
                }
                tokio::time::sleep(Duration::from_millis(2)).await;
            }
        };
        timeout(Duration::from_secs(10), wait)
            .await
            .expect("the jobs do not change");
    }

    async fn stop(&self) {
        for listener in self.forge.listener().unwrap().listeners() {
            listener.stop().await;
        }
    }
}

fn run(route: &str, pool: &str) -> Value {
    json!({"type": "run", "routeId": route, "poolId": pool, "jitConfig": format!("jit-{route}-0123456789abcdef"),
        "job": {"name": "build", "workflow": "CI", "repo": "acme/web", "url": "https://github.com/acme/web",
        "runAttempt": 1, "typicalMs": null}})
}

#[tokio::test]
async fn an_account_has_what_its_server_sends_and_nothing_else() {
    let fixture = Fixture::new().await;
    let forge = &fixture.forge;
    assert_eq!(fixture.relay.asked(), ["GET /api/machines/me"]);
    assert_eq!(
        (forge.id(), forge.name().as_str()),
        (ForgeId::KinhinRelay, "Kinhin Relay")
    );
    assert_eq!((forge.account().as_str(), forge.scope()), ("relay", "m-1"));
    assert_eq!(forge.credentials().instance.as_deref(), Some(&*fixture.relay.address));
    assert_eq!(forge.labels(), [""; 0]);
    assert_eq!(forge.registration(), ForgeRegistration::JitConfig);
    assert_eq!(forge.exit_semantics(), ForgeExitSemantics::Deregisters);
    assert!(forge.covers_many_repositories() && forge.attributes_by_repo());
    assert_eq!(forge.registration_url(), "https://github.com");
    assert!(forge.jit().is_none(), "the config comes with the job");
    let error = forge.mint_registration_token().await.unwrap_err();
    assert_eq!(error.to_string(), "Kinhin Relay has no registration tokens");
    forge.delete_runner("vm-1").await.unwrap();
}

#[tokio::test]
async fn a_machine_that_the_server_does_not_know_is_not_connected() {
    let server = server(|_| (401, "{}".to_owned())).await;
    let refused = connect(&Rig::new(), &server.uri(), &Arc::default()).await;
    assert_eq!(refused.err(), Some(RelayError::Revoked));
}

#[tokio::test]
async fn a_job_goes_from_the_server_to_an_instance_and_back() {
    let mut fixture = Fixture::listening().await;
    let wakes = Arc::new(Mutex::new(0));
    let woken = Arc::clone(&wakes);
    let listener = fixture.forge.listener().unwrap();
    listener.notify(Arc::new(move || *woken.lock().unwrap() += 1));
    listener.offer(&BTreeMap::from([(RuntimeId::Docker, 1)]), &BTreeSet::new());

    fixture.relay.stream(&json!([run("r1", "docker"), run("r2", "tart")]));
    // The fleet has no room for it, though its pool is there.
    let declined = fixture.relay.hear_next("JobUpdate").await;
    assert_eq!(declined["payload"]["routeId"], "r2");
    assert_eq!(declined["payload"]["message"], "This Mac takes no jobs right now.");
    fixture.until(|runners| runners == [None]).await;
    assert!(*wakes.lock().unwrap() > 0);
    let job = fixture.forge.queued_jobs().await.unwrap().remove(0);
    assert_eq!(
        (job.name.as_str(), job.repository.as_deref()),
        ("build", Some("acme/web"))
    );
    assert_eq!((job.runtime_hint, job.is_assigned), (Some(RuntimeId::Docker), false));
    let correlation = job.correlation.unwrap();
    assert_eq!(correlation.job_id.as_deref(), Some("r1"));
    assert_eq!(correlation.workflow.as_deref(), Some("CI"));

    let runs = fixture.forge.pushed_runs().unwrap();
    assert!(runs.claim_run("vm-1", RuntimeId::Tart).is_none());
    let config = runs.claim_run("vm-1", RuntimeId::Docker).unwrap();
    assert_eq!(config.expose(), "jit-r1-0123456789abcdef");
    assert!(fixture.forge.runners().await.unwrap().is_empty());
    assert!(fixture.forge.running_jobs().await.unwrap().is_empty());
    runs.run_started("vm-1", 4, 8192);
    runs.run_uses(
        "vm-1",
        &ResourceUsage {
            cpu_percent: Some(50.0),
            memory_used_mb: Some(100),
            ..ResourceUsage::default()
        },
    );
    assert_eq!(fixture.forge.runners().await.unwrap()[0].name, "vm-1");
    let running = fixture.forge.running_jobs().await.unwrap();
    assert_eq!(
        (running[0].runner_name.as_deref(), running[0].is_assigned),
        (Some("vm-1"), true)
    );
    // The job stays in the list while it runs.
    assert_eq!(fixture.forge.queued_jobs().await.unwrap().len(), 1);
    runs.run_ended("vm-1", true, None);
    fixture.until(<[_]>::is_empty).await;
    let states = [
        fixture.relay.hear_next("JobUpdate").await,
        fixture.relay.hear_next("JobUpdate").await,
    ];
    assert_eq!(states[0]["payload"]["state"], "started");
    assert_eq!(states[1]["payload"]["state"], "finished");
    assert_eq!(states[1]["payload"]["usage"]["samples"], 1);

    fixture
        .relay
        .stream(&json!([{"type": "job_finished", "routeId": "r1", "jobId": 7, "conclusion": "failure"}]));
    fixture.relay.hear_next("Ack").await;
    let outcome = |id: &str| JobCorrelation {
        job_id: Some(id.to_owned()),
        ..JobCorrelation::default()
    };
    let known = fixture.forge.job_outcome(&outcome("r1")).await.unwrap().unwrap();
    assert_eq!(known.result, Some(JobResult::Failure));
    assert_eq!(fixture.forge.job_outcome(&outcome("r9")).await.unwrap(), None);
    assert_eq!(
        fixture.forge.job_outcome(&JobCorrelation::default()).await.unwrap(),
        None
    );
    fixture.stop().await;
}

#[tokio::test]
async fn a_job_without_a_description_has_the_name_of_its_run() {
    let mut fixture = Fixture::listening().await;
    let bare = json!({"type": "run", "routeId": "r1", "poolId": "tart", "jitConfig": "jit-0123456789abcdef"});
    fixture.relay.stream(&json!([bare]));
    fixture.relay.hear_next("Ack").await;
    let job = fixture.forge.queued_jobs().await.unwrap().remove(0);
    assert_eq!((job.name.as_str(), job.repository), ("r1", None));
    fixture.stop().await;
}

#[tokio::test]
async fn a_queue_that_cannot_be_known_is_not_empty() {
    let fixture = Fixture::listening().await;
    fixture.relay.close(4002, "").await;
    let wait = async {
        loop {
            if let Err(error) = fixture.forge.queued_jobs().await {
                return error;
            }
            tokio::time::sleep(Duration::from_millis(2)).await;
        }
    };
    let error = timeout(Duration::from_secs(10), wait).await.unwrap();
    assert_eq!(error.category(), ErrorCategory::Auth);
    assert!(error.to_string().starts_with("Another program connected"), "{error}");
}

#[tokio::test]
async fn a_pause_is_told_with_the_newest_token() {
    let mut fixture = Fixture::listening().await;
    let token = "new-0123456789abcdef";
    fixture.relay.stream(&json!([{"type": "token", "token": token}]));
    fixture.relay.hear_next("Ack").await;
    assert_eq!(*fixture.saved.lock().unwrap(), [token]);
    let runs = fixture.forge.pushed_runs().unwrap();
    runs.set_paused(true).await.unwrap();
    runs.set_paused(false).await.unwrap();
    let asked = fixture.relay.asked();
    let told: Vec<_> = asked.iter().filter(|request| request.starts_with("POST")).collect();
    assert_eq!(told, ["POST /api/machines/me/pause", "POST /api/machines/me/resume"]);
    fixture.stop().await;
    let gone = Fixture::new().await;
    gone.relay.hang();
    let paused = gone.forge.pushed_runs().unwrap();
    // Nobody waits for a server that does not answer.
    timeout(Duration::from_millis(50), paused.set_paused(true))
        .await
        .unwrap_err();
}

#[tokio::test]
async fn the_runner_is_asked_how_it_is() {
    let fixture = Fixture::new().await;
    let runs = fixture.forge.pushed_runs().unwrap();
    assert!(runs.runner_process_script().contains("kinhin-relay"));
    assert_eq!(
        runs.runner_process_from_output("exited 0\n"),
        Some(RunnerProcess::Exited(Some(0)))
    );
    assert_eq!(runs.runner_process_from_output("what?"), None);
}

/// A job of a Gitea or GitLab server, with the runner that Relay registered there.
fn run_forge(route: &str, forge: &str, label: &str) -> Value {
    run_forge_at("https://git.example.com", route, forge, label)
}

fn run_forge_at(server: &str, route: &str, forge: &str, label: &str) -> Value {
    json!({"type": "run_forge", "routeId": route, "poolId": "docker", "runner": {"forge": forge,
        "server": server, "id": "7", "uuid": "u-1", "token": "forge-token-0123456789",
        "name": format!("relay-{route}"), "label": label}, "job": {"name": "test", "workflow": "ci.yml", "repo": "acme/web"}})
}

#[tokio::test]
async fn a_job_of_another_server_comes_with_its_runner() {
    let mut fixture = Fixture::listening().await;
    let listener = fixture.forge.listener().unwrap();
    listener.offer(&BTreeMap::from([(RuntimeId::Docker, 2)]), &BTreeSet::new());
    fixture.relay.stream(&json!([
        run_forge("r1", "forgejo", "rr-r1"),
        run_forge("r2", "gitea", "rr-other"),
        run_forge_at("http://git.example.com", "r3", "gitlab", "rr-r3"),
        run_forge("r4", "gitlab", "rr-r4"),
    ]));
    for (route, why) in [
        ("r1", "kinhin does not know its kind of runner"),
        ("r2", "its label is not for this job"),
        ("r3", "its server is not at an https address"),
    ] {
        let declined = fixture.relay.hear_next("JobUpdate").await;
        assert_eq!(declined["payload"]["routeId"], route);
        assert_eq!(declined["payload"]["state"], "declined");
        let expected = format!("This job's runner cannot start here: {why}.");
        assert_eq!(declined["payload"]["message"], expected);
    }
    fixture.until(|runners| runners == [None]).await;
    let runs = fixture.forge.pushed_runs().unwrap();
    let config = runs.claim_run("vm-1", RuntimeId::Docker).unwrap();
    let config: Value = serde_json::from_str(config.expose()).unwrap();
    assert_eq!(
        config,
        json!({"forge": "gitlab", "server": "https://git.example.com", "id": "7", "uuid": "u-1",
        "token": "forge-token-0123456789", "name": "relay-r4", "label": "rr-r4"})
    );
    assert!(fixture.rig.services.redactor.finds_known("forge-token-0123456789"));
    fixture.stop().await;
}
