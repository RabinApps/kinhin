//! Reading and changing what a server knows about a machine, against a scripted server. `RelayClient+Machine.swift`.

use kinhin_domain::{CategorizedError as _, ErrorCategory, Secret};
use kinhin_forges::ForgeHttp;
use kinhin_forges::relay::{
    JobsQuery, RelayCredentials, RelayError, RelayMachine, RelayServer, SettingsChange, Sharing,
};
use serde_json::{Value, json};
use wiremock::MockServer;

use crate::contract::Contract;
use crate::support::{Rig, Route, requests, routes};

const WORKSPACES: &str = r#"{"machine":{"id":"m-1","name":"Mini","sharing":"only_me"},
    "workspaces":[{"id":"w-1","name":"Acme","slug":"acme","logo":null,"joined":true}],
    "others":[{"id":"w 2","name":"Beta"}]}"#;
const SETTINGS: &str = r#"{"schema":{},"values":{"sharing":"anyone","workspaces":["w-1"],"cacheGb":5,"cacheTotalGb":50,
    "cacheDays":14,"dockerCacheGb":10,"localNetwork":false}}"#;

fn machine(server: &MockServer) -> RelayMachine {
    let rig = Rig::new();
    let http = ForgeHttp::new(rig.services.clone()).unwrap();
    let relay = RelayServer::new(Some(&server.uri()), false, &*rig.services.redactor).unwrap();
    let token = Secret::new("tok-0123456789abcdef".to_owned());
    RelayMachine::new(http, RelayCredentials::new(relay, "m-1", token).unwrap())
}

async fn scripted(answers: &'static [Route]) -> (MockServer, RelayMachine) {
    let server = routes(answers).await;
    let machine = machine(&server);
    (server, machine)
}

/// The bodies that the server got, but the empty ones.
async fn bodies(server: &MockServer) -> Vec<Value> {
    let received = server.received_requests().await.unwrap();
    let bodies = received.iter().filter(|request| !request.body.is_empty());
    bodies
        .map(|request| serde_json::from_slice(&request.body).unwrap())
        .collect()
}

#[tokio::test]
async fn a_machine_chooses_whose_jobs_it_takes() {
    let (server, machine) = scripted(&[
        ("GET /api/machines/me", 200, "{}"),
        ("GET /api/machines/me/workspaces", 200, WORKSPACES),
        ("PUT /api/machines/me/workspaces/w%202", 200, WORKSPACES),
        ("DELETE /api/machines/me/workspaces/w-1", 200, WORKSPACES),
        (
            "PUT /api/machines/me/sharing",
            200,
            r#"{"machine":{"id":"m-1","sharing":"anyone"}}"#,
        ),
    ])
    .await;
    machine.check().await.unwrap();
    let choice = machine.workspaces().await.unwrap();
    assert_eq!(
        (choice.machine.name.as_str(), choice.machine.sharing.as_str()),
        ("Mini", "only_me")
    );
    assert_eq!(choice.workspaces[0].slug.as_deref(), Some("acme"));
    assert_eq!(choice.others[0].slug, None);
    assert_eq!(machine.set_workspace("w 2", true).await.unwrap(), choice);
    assert_eq!(machine.set_workspace("w-1", false).await.unwrap(), choice);
    assert_eq!(machine.set_sharing(Sharing::Anyone).await.unwrap(), Sharing::Anyone);

    let sent = bodies(&server).await;
    assert_eq!(sent, [json!({"sharing": "anyone"})]);
    assert_eq!(Contract::load().problems(&sent[0], "SharingBody"), [""; 0]);
    let received = server.received_requests().await.unwrap();
    let is_signed = |request: &wiremock::Request| request.headers["authorization"] == "Bearer tok-0123456789abcdef";
    assert!(received.iter().all(is_signed));
}

#[test]
fn sharing_is_written_in_a_few_ways() {
    for (written, expected) in [
        ("only-me", Some(Sharing::OnlyMe)),
        ("only_me", Some(Sharing::OnlyMe)),
        ("Me", Some(Sharing::OnlyMe)),
        ("ANYONE", Some(Sharing::Anyone)),
        ("everyone", None),
    ] {
        assert_eq!(Sharing::from_choice(written), expected, "{written}");
    }
    for sharing in [Sharing::OnlyMe, Sharing::Anyone] {
        assert_eq!(Sharing::from_choice(sharing.choice()), Some(sharing));
    }
}

#[tokio::test]
async fn a_pause_and_feedback_are_told() {
    let (server, machine) = scripted(&[
        ("POST /api/machines/me/pause", 200, "[]"),
        ("POST /api/machines/me/resume", 200, "{}"),
        ("POST /api/machines/me/feedback", 201, r#"{"id":"f","redacted":0}"#),
    ])
    .await;
    machine.set_paused(true).await.unwrap();
    machine.set_paused(false).await.unwrap();
    machine.send_feedback("It works", "other").await.unwrap();
    assert_eq!(
        requests(&server).await,
        [
            "POST /api/machines/me/pause",
            "POST /api/machines/me/resume",
            "POST /api/machines/me/feedback"
        ]
    );
    let feedback = bodies(&server).await.pop().unwrap();
    assert_eq!(
        feedback,
        json!({"message": "It works", "category": "other", "contact": true})
    );
    assert_eq!(Contract::load().problems(&feedback, "FeedbackBody"), [""; 0]);
}

#[tokio::test]
async fn jobs_are_listed_as_asked() {
    let (server, machine) = scripted(&[("GET /api/machines/me/jobs", 200, r#"{"jobs":[],"next":null}"#)]).await;
    let page = machine.jobs(&JobsQuery::default()).await.unwrap();
    assert_eq!(page, json!({"jobs": [], "next": null}));
    let query = JobsQuery {
        limit: Some(5),
        before: Some(9),
        since: Some(1),
        repo: Some("acme/web".to_owned()),
        workflow: Some("CI & more".to_owned()),
        result: Some("failure".to_owned()),
    };
    machine.jobs(&query).await.unwrap();
    assert_eq!(
        requests(&server).await,
        [
            "GET /api/machines/me/jobs",
            "GET /api/machines/me/jobs?limit=5&before=9&since=1&repo=acme%2Fweb&workflow=CI+%26+more&result=failure"
        ]
    );
}

#[tokio::test]
async fn a_failed_job_comes_with_the_reason() {
    let (server, machine) = scripted(&[
        (
            "GET /api/machines/me/jobs/1",
            200,
            r#"{"job":{"id":1,"conclusion":"success"},"steps":[],"failure":null}"#,
        ),
        (
            "GET /api/machines/me/jobs/2",
            200,
            r#"{"job":{"id":2,"conclusion":"failure"}}"#,
        ),
        ("GET /api/machines/me/jobs/2/failure", 200, r#"{"failedStep":"Test"}"#),
        (
            "GET /api/machines/me/jobs/3",
            200,
            r#"{"job":{"id":3,"conclusion":"failure"}}"#,
        ),
        (
            "GET /api/machines/me/jobs/4",
            200,
            r#"{"job":{"id":4,"conclusion":"failure"},"failure":{"failedStep":"Lint"}}"#,
        ),
        ("GET /api/machines/me/jobs/6", 500, "{}"),
        (
            "GET /api/machines/me/jobs/7",
            200,
            r#"{"job":{"id":7,"conclusion":"failure"}}"#,
        ),
        ("GET /api/machines/me/jobs/7/failure", 500, "{}"),
    ])
    .await;
    for (id, failure) in [
        (1, Value::Null),
        (2, json!({"failedStep": "Test"})),
        (3, Value::Null),
        (4, json!({"failedStep": "Lint"})),
    ] {
        let job = machine.job(id).await.unwrap().unwrap();
        assert_eq!((&job["job"]["id"], &job["failure"]), (&json!(id), &failure));
    }
    assert_eq!(machine.job(5).await.unwrap(), None);
    assert!(machine.job(6).await.is_err());
    assert!(machine.job(7).await.is_err());
    // Only one that failed and does not say why is asked about again.
    let asked = requests(&server).await;
    let asked = asked.iter().filter(|request| request.ends_with("/failure"));
    assert_eq!(asked.count(), 3);
}

#[tokio::test]
async fn settings_are_read_and_changed() {
    let (server, machine) = scripted(&[
        ("GET /api/machines/me/settings", 200, SETTINGS),
        ("PUT /api/machines/me/settings", 200, SETTINGS),
    ])
    .await;
    let settings = machine.settings().await.unwrap();
    assert_eq!(
        (settings.sharing, settings.cache_gb, settings.local_network),
        (Sharing::Anyone, 5, false)
    );
    let contract = Contract::load();
    for (key, value, expected) in [
        ("sharing", "only-me", json!({"sharing": "only_me"})),
        ("workspaces", "w-1, w-2,", json!({"workspaces": ["w-1", "w-2"]})),
        ("cache-gb", "0", json!({"cacheGb": 0})),
        ("cache-total-gb", "10000", json!({"cacheTotalGb": 10_000})),
        ("cache-days", "365", json!({"cacheDays": 365})),
        ("docker-cache-gb", "7", json!({"dockerCacheGb": 7})),
        ("local-network", "on", json!({"localNetwork": true})),
        ("local-network", "no", json!({"localNetwork": false})),
    ] {
        assert!(SettingsChange::KEYS.contains(&key));
        let change = SettingsChange::new(key, value).unwrap();
        assert_eq!(machine.change_settings(&change).await.unwrap(), settings);
        let sent = bodies(&server).await.pop().unwrap();
        assert_eq!(sent, expected);
        assert_eq!(contract.problems(&sent, "MachineSettingsUpdate"), [""; 0]);
    }
    for (key, value) in [
        ("sharing", "nobody"),
        ("cache-gb", "-1"),
        ("cache-total-gb", "10001"),
        ("cache-days", "0"),
        ("docker-cache-gb", "many"),
        ("local-network", "maybe"),
        ("color", "red"),
    ] {
        assert_eq!(SettingsChange::new(key, value), None, "{key} {value}");
    }
}

#[tokio::test]
async fn a_server_that_does_not_do_it_says_why() {
    let refusal = r#"{"error":{"code":"last_owner","message":"No. tok-0123456789abcdef"}}"#;
    for (status, body, category, expected) in [
        (401, "{}", ErrorCategory::Auth, "no longer accepts this machine's token"),
        (
            404,
            "{}",
            ErrorCategory::Runtime,
            "This Kinhin Relay server doesn't support choosing workspaces yet",
        ),
        (
            405,
            "{}",
            ErrorCategory::Runtime,
            "doesn't support choosing workspaces yet",
        ),
        (
            409,
            refusal,
            ErrorCategory::Runtime,
            "Kinhin Relay refused choosing workspaces: No. [REDACTED] (last_owner)",
        ),
        (
            200,
            "{}",
            ErrorCategory::Runtime,
            "Kinhin Relay sent an unexpected response (workspaces)",
        ),
    ] {
        let server = crate::support::server(move |_| (status, body.to_owned())).await;
        let machine = machine(&server);
        for error in [
            machine.workspaces().await.unwrap_err(),
            machine.set_workspace("w", true).await.unwrap_err(),
        ] {
            assert!(error.to_string().contains(expected), "{error}");
            assert_eq!(error.category(), category);
        }
    }
    // An answer of a server that is too old for these.
    let (_server, machine) = scripted(&[]).await;
    for error in [
        machine.check().await.unwrap_err(),
        machine.set_sharing(Sharing::OnlyMe).await.unwrap_err(),
        machine.set_paused(true).await.unwrap_err(),
        machine.jobs(&JobsQuery::default()).await.unwrap_err(),
        machine.settings().await.unwrap_err(),
        machine.send_feedback("x", "bug").await.unwrap_err(),
    ] {
        assert!(matches!(error, RelayError::NotOnServer(_)), "{error}");
    }
    let address = "http://127.0.0.1:1";
    let rig = Rig::new();
    let http = ForgeHttp::new(rig.services.clone()).unwrap();
    let relay = RelayServer::new(Some(address), false, &*rig.services.redactor).unwrap();
    let credentials = RelayCredentials::new(relay, "m-1", Secret::new("t".to_owned())).unwrap();
    let silent = RelayMachine::new(http, credentials);
    assert!(matches!(silent.check().await, Err(RelayError::Unreachable(_))));
    assert!(matches!(silent.job(1).await, Err(RelayError::Unreachable(_))));
}
