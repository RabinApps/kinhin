//! A `strict` runner's credential: a job that is reserved through the Stacks API, and a token for it alone.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_domain::{Forge as _, JobAcquisition};
use kinhin_forges::Error;
use kinhin_forges::buildkite::BuildkiteForge;
use serde_json::{Value, json};
use wiremock::matchers::path_regex;
use wiremock::{Mock, MockServer, Request, ResponseTemplate};

use crate::support::{Rig, line, owned, server};
use crate::{ACCOUNT, Connected, route, settings};

const STACK: &str = "/v3/stacks/kinhin-ci-mac-1-kinhin";

fn id(number: u32) -> String {
    format!("0190a000-0000-7000-8000-{number:012}")
}

struct Waiting {
    id: String,
    priority: Option<i64>,
    rules: Vec<String>,
}

impl Waiting {
    fn new(number: u32, priority: Option<i64>, rules: &[&str]) -> Self {
        Self {
            id: id(number),
            priority,
            rules: owned(rules),
        }
    }
}

/// What Buildkite knows.
#[derive(Default)]
struct Stacks {
    waiting: Vec<Waiting>,
    reserved: Vec<String>,
    /// Jobs that somebody else gets first.
    taken: Vec<String>,
    /// Jobs that no token is given for.
    unissued: Vec<String>,
    states: BTreeMap<String, String>,
    is_paused: bool,
    /// The one request that fails, by the end of its path, and how.
    failure: Option<(&'static str, u16)>,
}

impl Stacks {
    fn answer(&mut self, request: &Request) -> Result<Value, u16> {
        let path = request.url.path();
        if let Some((end, status)) = self.failure
            && path.ends_with(end)
        {
            return Err(status);
        }
        let body: Value = serde_json::from_slice(&request.body).unwrap_or_default();
        let asked = body["job_uuids"].as_array().into_iter().flatten();
        let asked: Vec<String> = asked.map(|id| id.as_str().unwrap().to_owned()).collect();
        let (_, last) = path.rsplit_once('/').unwrap();
        Ok(match last {
            "register" => json!({"key": body["key"]}),
            "scheduled-jobs" => {
                let free = self.waiting.iter().filter(|job| !self.reserved.contains(&job.id));
                let jobs: Vec<_> = free
                    .map(|job| json!({"id": job.id, "priority": job.priority, "agent_query_rules": job.rules}))
                    .collect();
                json!({"jobs": jobs, "cluster_queue": {"id": "q-1", "dispatch_paused": self.is_paused},
                    "page_info": {"has_next_page": false, "end_cursor": null}})
            }
            "batch-reserve" => {
                let is_free = |id: &String| !self.reserved.contains(id) && !self.taken.contains(id);
                let (free, taken): (Vec<_>, Vec<_>) = asked.into_iter().partition(is_free);
                self.reserved.extend(free.clone());
                json!({"reserved": free, "not_reserved": taken})
            }
            "job-acquisition-tokens" => {
                let issued = asked.iter().filter(|id| !self.unissued.contains(id));
                let tokens: Vec<_> = issued
                    .map(|id| json!({"job_uuid": id, "job_acquisition_token": format!("bkjat_{id}")}))
                    .collect();
                json!({"job_acquisition_tokens": tokens})
            }
            "get-states" => json!({"states": self.states}),
            // The builds of the REST API.
            _ => {
                let jobs = self.waiting.iter().map(|job| {
                    let is_reserved = self.reserved.contains(&job.id);
                    json!({"id": job.id, "type": "script", "name": "Test", "cluster_id": "c-1",
                        "state": if is_reserved { "reserved" } else { "scheduled" }, "agent_query_rules": job.rules})
                });
                json!([{"pipeline": {"slug": "app"}, "number": 1, "jobs": jobs.collect::<Vec<_>>()}])
            }
        })
    }
}

/// A forge for the queue `kinhin`, and what Buildkite knows.
async fn connected(waiting: Vec<Waiting>) -> (Connected, Arc<Mutex<Stacks>>) {
    let connected = Connected::new(&["queue=kinhin"], &[]).await;
    let stacks = Stacks {
        waiting,
        ..Stacks::default()
    };
    let stacks = Arc::new(Mutex::new(stacks));
    let shared = Arc::clone(&stacks);
    Mock::given(path_regex("^/v3/|/builds$"))
        .respond_with(move |request: &Request| match shared.lock().unwrap().answer(request) {
            Ok(body) => ResponseTemplate::new(200).set_body_json(body),
            Err(status) => ResponseTemplate::new(status).set_body_string("no"),
        })
        .with_priority(1)
        .mount(&connected.server)
        .await;
    (connected, stacks)
}

fn change(stacks: &Mutex<Stacks>, change: impl FnOnce(&mut Stacks)) {
    change(&mut stacks.lock().unwrap());
}

async fn acquire(forge: &BuildkiteForge, runner: &str) -> Option<String> {
    let acquisition = forge.job_acquisition().unwrap().acquire_job(runner, None).await;
    acquisition.unwrap().map(|acquisition| acquisition.job_id)
}

async fn refusal(forge: &BuildkiteForge, runner: &str) -> String {
    let acquisition = forge.job_acquisition().unwrap().acquire_job(runner, None).await;
    acquisition.unwrap_err().to_string()
}

const RULES: &[&str] = &["queue=kinhin"];

// BuildkiteAcquisitionTests.testARunnerGetsAReservedJobAndItsTokenWithTheClusterTokenStayingHere
#[tokio::test]
async fn a_runner_gets_a_job_and_a_token_for_it() {
    let (connected, _) = connected(vec![Waiting::new(1, None, RULES)]).await;
    let acquisition = connected
        .forge
        .job_acquisition()
        .unwrap()
        .acquire_job("kinhin-1", None)
        .await;
    let JobAcquisition { job_id, token } = acquisition.unwrap().unwrap();
    assert_eq!(job_id, id(1));
    assert_eq!(*token.expose(), format!("bkjat_{}", id(1)));
    let received = connected.server.received_requests().await.unwrap();
    let asked: Vec<_> = received[connected.while_connecting..]
        .iter()
        .map(|request| (line(request), String::from_utf8(request.body.clone()).unwrap()))
        .collect();
    let id = id(1);
    assert_eq!(
        asked,
        [
            (
                "POST /v3/stacks/register".to_owned(),
                r#"{"key":"kinhin-ci-mac-1-kinhin","metadata":{},"queue_key":"kinhin","type":"custom"}"#.to_owned()
            ),
            (
                format!("GET {STACK}/scheduled-jobs?queue_key=kinhin&limit=100"),
                String::new()
            ),
            (
                format!("PUT {STACK}/scheduled-jobs/batch-reserve"),
                format!(r#"{{"job_uuids":["{id}"],"reservation_expiry_seconds":300}}"#)
            ),
            (
                format!("POST {STACK}/job-acquisition-tokens"),
                format!(r#"{{"job_uuids":["{id}"],"token_lifetime_seconds":300}}"#)
            ),
        ]
    );
    for request in &received[connected.while_connecting..] {
        assert_eq!(request.headers["authorization"], "Token bkct_0123456789abcdef");
    }
    connected.rig.services.log.info("test", token.expose());
    assert!(!connected.rig.log().concat().contains("bkjat_0190a000"));
}

// BuildkiteAcquisitionTests.testAReservedJobsIdentityIsReadWhileItIsStillListed
#[tokio::test]
async fn a_job_that_is_held_can_be_looked_up() {
    let (connected, stacks) = connected(vec![Waiting::new(1, None, RULES)]).await;
    let acquisition = connected.forge.job_acquisition().unwrap();
    let found = acquisition.job_correlation(&id(1)).await.unwrap().unwrap();
    assert_eq!(found.job_id, Some(id(1)));
    assert_eq!(found.run_id.as_deref(), Some("1"));
    assert_eq!(found.repository.as_deref(), Some("app"));
    change(&stacks, |stacks| {
        stacks.waiting.push(Waiting::new(2, None, &["os=linux"]));
    });
    let newer = acquisition.job_correlation(&id(2)).await.unwrap();
    assert!(newer.is_some(), "the builds are read again for a job that is new");
    assert_eq!(acquisition.job_correlation(&id(9)).await.unwrap(), None);
    for status in [400, 200] {
        connected.rig.clock.advance(Duration::from_secs(3));
        // At 200 the first look is remembered, and only the second one fails.
        if status == 200 {
            change(&stacks, |stacks| stacks.failure = None);
            connected.forge.queued_jobs().await.unwrap();
        }
        change(&stacks, |stacks| stacks.failure = Some(("/builds", 400)));
        acquisition.job_correlation(&id(9)).await.unwrap_err();
    }
}

// BuildkiteAcquisitionTests.testTwoRunnersNeverShareAJobAndTheThirdFindsNone
#[tokio::test]
async fn no_two_runners_get_the_same_job() {
    let waiting = vec![Waiting::new(1, None, RULES), Waiting::new(2, Some(5), RULES)];
    let (connected, _) = connected(waiting).await;
    let forge = &connected.forge;
    let (first, second) = tokio::join!(acquire(forge, "kinhin-1"), acquire(forge, "kinhin-2"));
    let mut taken = [first.unwrap(), second.unwrap()];
    taken.sort();
    assert_eq!(taken, [id(1), id(2)]);
    assert_eq!(acquire(forge, "kinhin-3").await, None);
}

/// Buildkite still lists a job that it has just reserved.
#[tokio::test]
async fn a_job_that_is_held_here_is_not_asked_for_again() {
    let (connected, stacks) = connected(vec![Waiting::new(1, None, RULES)]).await;
    assert_eq!(acquire(&connected.forge, "kinhin-1").await, Some(id(1)));
    change(&stacks, |stacks| stacks.reserved.clear());
    connected.rig.clock.advance(Duration::from_secs(299));
    assert_eq!(acquire(&connected.forge, "kinhin-2").await, None);
    connected.rig.clock.advance(Duration::from_secs(1));
    assert_eq!(
        acquire(&connected.forge, "kinhin-3").await,
        Some(id(1)),
        "it was never taken"
    );
}

// BuildkiteAcquisitionTests.testOnlyJobsTheRunnersTagsSatisfyAreReserved
#[tokio::test]
async fn a_runner_gets_only_what_it_can_run() {
    let mut odd = Waiting::new(3, None, RULES);
    odd.id = "1; rm -rf /".to_owned();
    let waiting = vec![
        Waiting::new(1, None, &["queue=kinhin", "os=linux"]),
        Waiting::new(2, None, &["queue=kinhin", "arch=x64"]),
        odd,
    ];
    let (connected, _) = connected(waiting).await;
    assert_eq!(acquire(&connected.forge, "kinhin-1").await, None);
    let acquisition = connected.forge.job_acquisition().unwrap();
    let labels = owned(&["kinhin-docker", "arch=x64"]);
    let found = acquisition.acquire_job("kinhin-2", Some(&labels)).await.unwrap();
    assert_eq!(found.unwrap().job_id, id(2));
}

#[tokio::test]
async fn an_instance_that_was_made_for_a_size_takes_only_a_job_that_asks_for_it() {
    let (connected, _) = connected(vec![
        Waiting::new(1, None, RULES),
        Waiting::new(2, None, &["queue=kinhin", "kinhin-cpu=8"]),
    ])
    .await;
    let acquisition = connected.forge.job_acquisition().unwrap();
    for (labels, expected) in [(&["kinhin-cpu-8"][..], 2), (&["kinhin-docker"], 1)] {
        let found = acquisition.acquire_job("kinhin-1", Some(&owned(labels))).await.unwrap();
        assert_eq!(found.unwrap().job_id, id(expected), "{labels:?}");
    }
}

// BuildkiteAcquisitionTests.testAJobThatCannotBeReservedOrGetsNoTokenIsPassedOver
#[tokio::test]
async fn a_job_that_somebody_else_gets_is_passed_over() {
    let waiting = vec![
        Waiting::new(4, None, RULES),
        Waiting::new(1, Some(2), RULES),
        Waiting::new(2, Some(1), RULES),
        Waiting::new(3, Some(0), RULES),
    ];
    let (connected, stacks) = connected(waiting).await;
    change(&stacks, |stacks| {
        stacks.taken = vec![id(1)];
        stacks.unissued = vec![id(2)];
    });
    assert_eq!(
        acquire(&connected.forge, "kinhin-1").await,
        Some(id(4)),
        "the first of the least urgent"
    );
    change(&stacks, |stacks| stacks.taken.clear());
    assert_eq!(
        acquire(&connected.forge, "kinhin-2").await,
        Some(id(1)),
        "it is not held here"
    );
}

// BuildkiteAcquisitionTests.testAPausedQueueGivesNoJob
#[tokio::test]
async fn a_queue_that_is_paused_gives_no_job() {
    let (connected, stacks) = connected(vec![Waiting::new(1, None, RULES)]).await;
    change(&stacks, |stacks| stacks.is_paused = true);
    assert_eq!(acquire(&connected.forge, "kinhin-1").await, None);
    assert_eq!(connected.requests().await.len(), 2);
}

// BuildkiteAcquisitionTests.testAReservedJobStaysDemandOnlyForTheForgeThatHoldsIt
#[tokio::test]
async fn a_job_that_is_held_waits_only_for_who_holds_it() {
    let (connected, stacks) = connected(vec![Waiting::new(1, None, RULES)]).await;
    assert_eq!(acquire(&connected.forge, "kinhin-1").await, Some(id(1)));
    let queued = connected.forge.queued_jobs().await.unwrap();
    assert_eq!(queued[0].correlation.as_ref().unwrap().job_id, Some(id(1)));
    change(&stacks, |stacks| {
        stacks.waiting.push(Waiting::new(2, None, RULES));
        stacks.reserved.push(id(2));
    });
    connected.rig.clock.advance(Duration::from_secs(3));
    assert_eq!(connected.forge.queued_jobs().await.unwrap().len(), 1);
    connected.rig.clock.advance(Duration::from_secs(297));
    assert!(connected.forge.queued_jobs().await.unwrap().is_empty());
}

// BuildkiteAcquisitionTests.testARunnerIsReportedFinishedOnceItsJobEnded
#[tokio::test]
async fn a_runner_has_finished_when_its_job_is_over() {
    let waiting = vec![Waiting::new(1, None, RULES), Waiting::new(2, None, RULES)];
    let (connected, stacks) = connected(waiting).await;
    let forge = &connected.forge;
    let names = owned(&["kinhin-1", "kinhin-2"]);
    assert!(forge.runners_reported_finished(&names).await.is_empty());
    assert!(connected.requests().await.is_empty(), "no runner has a job");
    acquire(forge, "kinhin-1").await.unwrap();
    acquire(forge, "kinhin-2").await.unwrap();
    let before = connected.requests().await.len();
    let state = |state: &str| {
        let states = [(id(1), state.to_owned()), (id(2), "running".to_owned())];
        change(&stacks, |stacks| stacks.states = states.into());
    };
    state("running");
    assert!(forge.runners_reported_finished(&names).await.is_empty());
    state("finished");
    assert!(
        forge.runners_reported_finished(&names).await.is_empty(),
        "the answer is still good"
    );
    connected.rig.clock.advance(Duration::from_secs(3));
    let finished = forge.runners_reported_finished(&names).await;
    assert_eq!(finished.into_iter().collect::<Vec<_>>(), ["kinhin-1"]);
    connected.rig.clock.advance(Duration::from_secs(3));
    assert_eq!(forge.runners_reported_finished(&names[..1]).await.len(), 1);
    let asked = connected.requests().await.split_off(before);
    assert_eq!(
        asked,
        [
            format!("POST {STACK}/jobs/get-states"),
            format!("POST {STACK}/jobs/get-states")
        ]
    );

    change(&stacks, |stacks| stacks.failure = Some(("/get-states", 400)));
    assert_eq!(forge.runners_reported_finished(&names).await.len(), 1);
    assert_eq!(
        connected.rig.log(),
        ["warn buildkite: reading job states failed: Buildkite HTTP 400: no"]
    );
}

#[tokio::test]
async fn a_request_that_fails_holds_nothing() {
    let (connected, stacks) = connected(vec![Waiting::new(1, None, RULES)]).await;
    let forge = &connected.forge;
    for end in [
        "/register",
        "/scheduled-jobs",
        "/batch-reserve",
        "/job-acquisition-tokens",
    ] {
        change(&stacks, |stacks| stacks.failure = Some((end, 400)));
        assert_eq!(refusal(forge, "kinhin-1").await, "Buildkite HTTP 400: no");
        change(&stacks, |stacks| stacks.reserved.clear());
    }
    change(&stacks, |stacks| stacks.failure = None);
    assert_eq!(acquire(forge, "kinhin-1").await, Some(id(1)));
}

#[tokio::test]
async fn a_stack_that_buildkite_has_forgotten_is_made_again() {
    let (connected, stacks) = connected(vec![Waiting::new(1, None, RULES)]).await;
    let forge = &connected.forge;
    change(&stacks, |stacks| stacks.failure = Some(("/scheduled-jobs", 404)));
    let error = refusal(forge, "kinhin-1").await;
    assert!(error.contains("404 for the stack kinhin-ci-mac-1-kinhin"), "{error}");
    change(&stacks, |stacks| stacks.failure = None);
    acquire(forge, "kinhin-1").await.unwrap();
    let asked = connected.requests().await;
    let registered = asked.iter().filter(|request| request.ends_with("/register")).count();
    assert_eq!(registered, 2);
}

#[tokio::test]
async fn at_most_ten_pages_of_jobs_are_read() {
    let connected = Connected::new(&["queue=kinhin"], &[]).await;
    let server: &MockServer = &connected.server;
    Mock::given(path_regex("^/v3/"))
        .respond_with(|request: &Request| {
            let page = request.url.query_pairs().find(|(name, _)| name == "after");
            let page: u32 = page.map_or(0, |(_, page)| page.strip_prefix("a b").unwrap().parse().unwrap());
            let next = format!("a b{}", page + 1);
            ResponseTemplate::new(200).set_body_json(json!({
                "jobs": [], "page_info": {"has_next_page": true, "end_cursor": next}
            }))
        })
        .with_priority(1)
        .mount(server)
        .await;
    assert_eq!(acquire(&connected.forge, "kinhin-1").await, None);
    let asked = connected.requests().await;
    assert_eq!(asked.len(), 11);
    assert_eq!(
        asked[10],
        format!("GET {STACK}/scheduled-jobs?queue_key=kinhin&limit=100&after=a%20b9")
    );
    // The least that a page can say, and less.
    let bare = Connected::new(&["queue=kinhin"], &[]).await;
    Mock::given(path_regex("^/v3/"))
        .respond_with(ResponseTemplate::new(200).set_body_string(r#"{"jobs":[]}"#))
        .with_priority(1)
        .mount(&bare.server)
        .await;
    assert_eq!(acquire(&bare.forge, "kinhin-1").await, None);
    bare.server.reset().await;
    Mock::given(path_regex("^/v3/"))
        .respond_with(ResponseTemplate::new(200).set_body_string("{}"))
        .mount(&bare.server)
        .await;
    assert!(refusal(&bare.forge, "kinhin-1").await.contains("scheduled jobs"));
}

#[tokio::test]
async fn an_agent_token_that_cannot_be_sent_is_refused() {
    let server = server(|request| {
        if request.starts_with("POST") {
            return (201, r#"{"id":"t","token":"a\nb"}"#.to_owned());
        }
        route(ACCOUNT, request)
    })
    .await;
    let client = Rig::new().client("acme/Mac Fleet", &server.uri());
    let error = BuildkiteForge::connect(client, settings(&["queue=kinhin"]))
        .await
        .err()
        .unwrap();
    assert!(matches!(error, Error::Unauthorized { .. }));
}
