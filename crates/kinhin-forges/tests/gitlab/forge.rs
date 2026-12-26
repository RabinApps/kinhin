//! The runners: made, listed and deleted.

use kinhin_domain::{Forge as _, Redactor as _};
use kinhin_forges::gitlab::GitLabForge;

use crate::support::{Rig, owned, requests, route, server};
use crate::{Connected, PROJECT, Route, settings};

const RUNNERS: &str = "GET /api/v4/projects/7/runners?type=project_type&per_page=100&page=1";
const RUNNING: &str = "GET /api/v4/projects/7/jobs?scope%5B%5D=running&per_page=100&page=1";

// GitLabForgeTests.testRegistrationCreatesOneRunnerPerNameWithPoolTags, testPoolLabelsReplaceAccountLabelsOnTheRunner,
// testRegistrationFallsBackToAccountLabelsWithoutAPool and GitLabClientTests.testCreateRunnerPostsTypeScopeAndTags
#[tokio::test]
async fn every_runner_is_made_with_a_token_of_its_own() {
    for (scope, labels, body) in [
        (
            "acme/api",
            owned(&["x64", "kinhin-docker"]),
            r#"{"description":"kinhin-1-r1","tag_list":["x64","kinhin-docker"],"run_untagged":false,"runner_type":"project_type","project_id":7}"#,
        ),
        (
            "acme",
            Vec::new(),
            r#"{"description":"kinhin-1-r1","tag_list":["self-hosted","macos"],"run_untagged":false,"runner_type":"group_type","group_id":3}"#,
        ),
    ] {
        let connected = Connected::new(scope, &[], |request| match request {
            "POST /api/v4/user/runners" => (
                201,
                r#"{"id":1,"token":"glrt-kinhin-1-r1-0123456789","token_expires_at":null}"#.to_owned(),
            ),
            _ => (404, String::new()),
        })
        .await;
        let names = owned(&["kinhin-1-r1", "kinhin-1-r2"]);
        let tokens = connected.forge.registration_tokens(&names, &labels).await.unwrap();
        assert_eq!(tokens.keys().collect::<Vec<_>>(), ["kinhin-1-r1", "kinhin-1-r2"]);
        assert_eq!(tokens["kinhin-1-r1"].expose(), "glrt-kinhin-1-r1-0123456789");
        let log = connected
            .rig
            .services
            .redactor
            .redact("got glrt-kinhin-1-r1-0123456789");
        assert!(!log.contains("glrt-kinhin"), "{log}");

        assert_eq!(connected.requests().await, vec!["POST /api/v4/user/runners"; 2]);
        let received = connected.server.received_requests().await.unwrap();
        let first = &received[received.len() - 2];
        assert_eq!(String::from_utf8_lossy(&first.body), body);
        assert_eq!(first.headers["content-type"], "application/json");
    }
}

#[tokio::test]
async fn a_runner_that_could_not_be_made_is_an_error() {
    const REFUSED: &[Route] = &[("POST /api/v4/user/runners", 403, "{}")];
    const WITHOUT_TOKEN: &[Route] = &[("POST /api/v4/user/runners", 201, r#"{"id":1}"#)];
    for table in [REFUSED, WITHOUT_TOKEN] {
        let connected = Connected::project(table).await;
        let made = connected.forge.registration_tokens(&owned(&["kinhin-1"]), &[]).await;
        assert!(made.is_err());
    }
}

const LISTED: &[Route] = &[
    (
        RUNNERS,
        200,
        r#"[{"id":1,"description":"kinhin-1","status":"online"},
            {"id":2,"description":"kinhin-2","status":"never_contacted"},
            {"id":3,"description":"kinhin-3"},
            {"id":4,"description":null,"status":"online"}]"#,
    ),
    (
        RUNNING,
        200,
        r#"[{"id":9,"name":"test","tag_list":["macos"],"runner":{"id":1,"description":"kinhin-1"}},
            {"id":10,"name":"gpu","tag_list":["gpu"],"runner":{"id":3,"description":"kinhin-3"}}]"#,
    ),
    ("DELETE /api/v4/runners/1", 204, ""),
];

// GitLabForgeTests.testRunningJobsMarkTheirRunnersBusy
#[tokio::test]
async fn the_running_jobs_say_which_runners_are_busy() {
    let connected = Connected::project(LISTED).await;
    let forge = &connected.forge;
    let state = |runners: Vec<kinhin_domain::ForgeRunner>| -> Vec<_> {
        let runners = runners.into_iter();
        runners.map(|it| (it.id, it.name, it.online, it.busy)).collect()
    };
    let row = |id: &str, online, busy| (id.to_owned(), format!("kinhin-{id}"), online, busy);
    let idle = [row("1", true, false), row("2", false, false), row("3", true, false)];
    assert_eq!(state(forge.runners().await.unwrap()), idle);

    let running = forge.running_jobs().await.unwrap();
    let names: Vec<_> = running.iter().map(|job| job.runner_name.as_deref()).collect();
    // The other job is not the fleet's by its tags, but its runner is busy all the same.
    assert_eq!(names, [Some("kinhin-1")]);
    let busy = [row("1", true, true), row("2", false, false), row("3", true, true)];
    assert_eq!(state(forge.runners().await.unwrap()), busy);
    // The list was good all along.
    assert_eq!(connected.requests().await, [RUNNERS, RUNNING]);
}

/// Seen on GitLab 19.7: without them the runner of a cancelled job looked idle, and its container was deleted while the
/// `after_script` ran. The job then stayed `canceling`. Swift does not ask for them.
#[tokio::test]
async fn a_job_that_is_being_cancelled_keeps_its_runner_busy() {
    const BOTH: &str = "GET /api/v4/projects/7/jobs?scope%5B%5D=running&scope%5B%5D=canceling&per_page=100&page=1";
    for (version, asked) in [
        ("16.11.10", RUNNING),
        ("17.0.0-ee", BOTH),
        ("19.7.0", BOTH),
        ("main", RUNNING),
    ] {
        let server = server(move |request| match request {
            "GET /api/v4/version" => (200, format!(r#"{{"version":"{version}"}}"#)),
            "GET /api/v4/projects/acme%2Fapi" => (200, PROJECT.to_owned()),
            RUNNERS => (200, r#"[{"id":1,"description":"kinhin-1"}]"#.to_owned()),
            _ if request == asked => (
                200,
                r#"[{"id":9,"name":"test","status":"canceling","runner":{"id":1,"description":"kinhin-1"}}]"#
                    .to_owned(),
            ),
            _ => (400, r#"{"error":"scope does not have a valid value"}"#.to_owned()),
        })
        .await;
        let client = Rig::new().client("acme/api", &server.uri());
        let forge = GitLabForge::connect(client, settings(&[])).await.unwrap();
        let runners = forge.fresh_runners().await.unwrap();
        assert!(runners[0].busy, "{version}");
        assert!(
            requests(&server).await.iter().any(|request| request == asked),
            "{version}"
        );
    }
}

/// Swift only reads the runners again, so one that has just taken a job looks idle and can be deleted under it.
#[tokio::test]
async fn a_fresh_list_knows_a_job_that_has_just_begun() {
    let connected = Connected::project(LISTED).await;
    connected.forge.runners().await.unwrap();
    let runners = connected.forge.fresh_runners().await.unwrap();
    assert!(runners[0].busy);
    assert_eq!(connected.requests().await, [RUNNERS, RUNNING, RUNNERS]);

    let unreadable = Connected::project(&[(RUNNERS, 200, "[]"), (RUNNING, 403, "")]).await;
    assert!(unreadable.forge.fresh_runners().await.is_err());
    assert!(unreadable.forge.running_jobs().await.is_err());
}

#[tokio::test]
async fn a_runner_is_deleted_by_its_number() {
    let connected = Connected::project(LISTED).await;
    let forge = &connected.forge;
    forge.runners().await.unwrap();
    forge.delete_runner("1").await.unwrap();
    // The list is read again after that.
    forge.runners().await.unwrap();
    assert_eq!(
        connected.requests().await,
        [RUNNERS, "DELETE /api/v4/runners/1", RUNNERS]
    );
    assert!(forge.delete_runner("5").await.is_err());
    assert!(forge.delete_runner("1/../2").await.is_err());
    assert_eq!(connected.requests().await.len(), 4);
}

#[tokio::test]
async fn a_group_has_runners_of_its_own() {
    const GROUP: &str = "GET /api/v4/groups/3/runners?type=group_type&per_page=100&page=1";
    let connected = Connected::new("acme", &[], |request| route(&[(GROUP, 200, "[]")], request)).await;
    assert_eq!(connected.forge.runners().await.unwrap(), []);
    assert_eq!(connected.requests().await, [GROUP]);
    let broken = Connected::project(&[(RUNNERS, 200, "{}")]).await;
    assert!(broken.forge.runners().await.is_err());
}
