//! Runners: making, listing and deleting them.

use std::time::Duration;

use kinhin_domain::{Forge as _, ForgeRunner};

use crate::support::owned;
use crate::{ACTIVE, Connected, FILE, NONE, ONE_RUNNER, PIPELINES, PIPELINES_FILE, RUNNERS, SHARED_RUNNERS, STEPS};

const LIST: &str = "GET /2.0/workspaces/acme/pipelines-config/runners";
const CREATE: &str = "POST /2.0/workspaces/acme/pipelines-config/runners";
const CREATED: &str = r#"{"uuid":"{r-1}","name":"n","state":{"status":"UNREGISTERED"},"oauth_client":{"id":"cli-1",
    "secret":"sec-9876543210","token_endpoint":"https://auth.atlassian.com/oauth/token"}}"#;
const LINT_RUNS: &str = r#"{"values":[{"uuid":"{s1}","name":"Lint","state":{"name":"IN_PROGRESS"}}]}"#;

// BitbucketForgeTests.testRegistrationCreatesOneRunnerPerNameWithTheFleetLabels,
// testPoolLabelsDecideThePlatformAndReachTheRunner, testCredentialBundleCarriesEverythingTheStartCommandNeeds and
// BitbucketClientTests.testCreateRunnerCapturesTheSingleShowingOAuthSecret
#[tokio::test]
async fn each_runner_gets_credentials_of_its_own() {
    let connected = Connected::new("acme", &[(LIST, 200, NONE), (CREATE, 200, CREATED)]).await;
    let names = owned(&["kinhin-1-r1", "kinhin-1-r2"]);
    let pool = owned(&["self-hosted", "x64", "kinhin-docker"]);
    let tokens = connected.forge.registration_tokens(&names, &pool).await.unwrap();
    assert_eq!(tokens.keys().collect::<Vec<_>>(), names.iter().collect::<Vec<_>>());
    assert_eq!(tokens["kinhin-1-r1"].expose(), "{ws}||{r-1}|cli-1|sec-9876543210");
    assert_eq!(connected.changes().await.len(), 2);
    assert_eq!(
        connected.body(0).await,
        r#"{"labels":["self.hosted","linux.shell","kinhin","x64","kinhin.docker"],"name":"kinhin-1-r1"}"#
    );
    connected.rig.services.log.info("test", "sec-9876543210");
    assert!(!connected.rig.log().join("\n").contains("sec-9876543210"));

    let one = Connected::new(
        "acme/api",
        &[
            (RUNNERS, 200, NONE),
            ("POST /2.0/repositories/acme/api/pipelines-config/runners", 200, CREATED),
        ],
    )
    .await;
    let tokens = one.forge.registration_tokens(&owned(&["a"]), &[]).await.unwrap();
    assert_eq!(tokens["a"].expose(), "{ws}|{repo}|{r-1}|cli-1|sec-9876543210");
}

// BitbucketForgeTests.testRegistrationClearsStaleRecordsAndCleansUpAfterAFailure and
// BitbucketClientTests.testCreateRunnerWithoutASecretIsNamedAndDeleted
#[tokio::test]
async fn a_failed_registration_leaves_nothing_behind() {
    const NO_SECRET: &str = r#"{"uuid":"{new}","name":"n","state":{"status":"UNREGISTERED"},
        "oauth_client":{"id":"c","secret":""}}"#;
    let connected = Connected::new(
        "acme",
        &[
            (
                LIST,
                200,
                r#"{"values":[{"uuid":"{old}","name":"a","state":{"status":"OFFLINE"}},
                    {"uuid":"{other}","name":"z","state":{"status":"ONLINE"}}]}"#,
            ),
            (CREATE, 200, NO_SECRET),
            (
                "DELETE /2.0/workspaces/acme/pipelines-config/runners/%7Bold%7D",
                204,
                "",
            ),
        ],
    )
    .await;
    let error = connected
        .forge
        .registration_tokens(&owned(&["a"]), &[])
        .await
        .unwrap_err();
    assert!(
        error
            .to_string()
            .starts_with("Bitbucket created runner 'a' but did not return"),
        "{error}"
    );
    let delete = |id: &str| format!("DELETE {SHARED_RUNNERS}/%7B{id}%7D");
    assert_eq!(
        connected.changes().await,
        [delete("old"), CREATE.to_owned(), delete("new")]
    );
    assert_eq!(connected.rig.log(), ["info bitbucket: runner {new} is already gone"]);
}

#[tokio::test]
async fn a_runner_that_cannot_be_used_is_an_error() {
    let connected = Connected::new("acme", &[(LIST, 200, NONE)]).await;
    for (body, deleted) in [("{}", 0), (r#"{"uuid":"{new}","name":"a"}"#, 1)] {
        let before = connected.changes().await.len();
        connected.answer(CREATE, 200, body);
        connected
            .forge
            .registration_tokens(&owned(&["a"]), &[])
            .await
            .unwrap_err();
        assert_eq!(connected.changes().await.len(), before + 1 + deleted);
    }
}

#[tokio::test]
async fn runners_made_before_a_failure_are_deleted() {
    let connected = Connected::new("acme", &[(LIST, 500, "down"), (CREATE, 200, CREATED)]).await;
    // The name is what makes the second one fail: Bitbucket refuses it.
    let server = &connected.server;
    wiremock::Mock::given(wiremock::matchers::body_partial_json(serde_json::json!({"name": "b"})))
        .respond_with(wiremock::ResponseTemplate::new(400).set_body_string("bad name"))
        .with_priority(1)
        .mount(server)
        .await;
    connected.answer(
        "DELETE /2.0/workspaces/acme/pipelines-config/runners/%7Br-1%7D",
        403,
        "no",
    );
    let error = connected
        .forge
        .registration_tokens(&owned(&["a", "b"]), &[])
        .await
        .unwrap_err();
    assert_eq!(error.to_string(), "Bitbucket HTTP 400: bad name");
    assert_eq!(
        connected.changes().await,
        [
            CREATE.to_owned(),
            CREATE.to_owned(),
            format!("DELETE {SHARED_RUNNERS}/%7Br-1%7D")
        ]
    );
    assert!(
        !connected.rig.pauses().is_empty(),
        "a server that is down is asked again"
    );
    let log = connected.rig.log().join("\n");
    assert!(
        log.contains("removing stale runner records failed: Bitbucket HTTP 500: down"),
        "{log}"
    );
    assert!(
        log.contains("deleting runner {r-1} of a failed registration failed: Bitbucket forbidden"),
        "{log}"
    );
}

// BitbucketForgeTests.testRunnersMapToTheUnifiedShape and BitbucketClientTests.testListsRunnersWithTheirState
#[tokio::test]
async fn a_runner_is_online_when_bitbucket_says_so() {
    let connected = Connected::new(
        "acme",
        &[
            (
                LIST,
                200,
                r#"{"values":[{"uuid":"{r-1}","name":"kinhin-1","state":{"status":"ONLINE"}},
                    {"uuid":"{r-2}","name":"kinhin-2","state":{"status":"OFFLINE"}},
                    {"uuid":"{r-3}","name":"kinhin-3","state":{}}]}"#,
            ),
            ("GET /2.0/repositories/acme", 200, NONE),
        ],
    )
    .await;
    let runner = |id: &str, name: &str, online| ForgeRunner {
        online,
        ..ForgeRunner::online(id, name, false)
    };
    assert_eq!(
        connected.forge.runners().await.unwrap(),
        [
            runner("{r-1}", "kinhin-1", true),
            runner("{r-2}", "kinhin-2", false),
            runner("{r-3}", "kinhin-3", false),
        ]
    );
}

// BitbucketForgeTests.testRunnersAreBusyWhileASelfHostedStepRuns and testRunnersAreNotBusyForACloudStep
#[tokio::test]
async fn all_runners_are_busy_while_a_step_of_their_own_runs() {
    let connected = Connected::new(
        "acme/api",
        &[
            (RUNNERS, 200, ONE_RUNNER),
            (PIPELINES, 200, ACTIVE),
            (STEPS, 200, LINT_RUNS),
            (FILE, 200, PIPELINES_FILE),
        ],
    )
    .await;
    assert!(connected.forge.runners().await.unwrap()[0].busy);
    connected.answer(
        STEPS,
        200,
        r#"{"values":[{"uuid":"{s1}","name":"Cloud tests","state":{"name":"IN_PROGRESS"}}]}"#,
    );
    assert!(
        connected.forge.runners().await.unwrap()[0].busy,
        "the steps are remembered for a while"
    );
    assert!(!connected.forge.fresh_runners().await.unwrap()[0].busy);
    connected.answer(PIPELINES, 502, "down");
    connected.rig.clock.advance(Duration::from_secs(15));
    assert!(connected.forge.runners().await.unwrap()[0].busy, "nobody knows");
    let log = connected.rig.log().join("\n");
    assert!(
        log.contains("could not read running steps; treating runners as busy: Bitbucket HTTP 502: down"),
        "{log}"
    );
}

#[tokio::test]
async fn no_steps_are_read_for_no_runners() {
    let connected = Connected::new("acme/api", &[(RUNNERS, 200, NONE)]).await;
    assert!(connected.forge.runners().await.unwrap().is_empty());
    assert_eq!(connected.requests().await, [format!("{RUNNERS}?pagelen=100")]);
}

// BitbucketForgeTests.testForbiddenRunnerListFallsBackToRunningStepActivity and testAListedScopeHasNoUnlistedActivity
#[tokio::test]
async fn without_a_list_the_running_steps_are_counted() {
    let connected = Connected::new(
        "acme/api",
        &[
            (RUNNERS, 403, "no"),
            (PIPELINES, 200, ACTIVE),
            (STEPS, 200, LINT_RUNS),
            (FILE, 200, PIPELINES_FILE),
        ],
    )
    .await;
    let forge = &connected.forge;
    assert_eq!(
        forge.unlisted_runner_activity(false).await.unwrap(),
        None,
        "nobody asked for the list"
    );
    for _ in 0..2 {
        assert!(forge.runners().await.unwrap().is_empty());
    }
    assert_eq!(forge.unlisted_runner_activity(false).await.unwrap(), Some(1));
    connected.answer(STEPS, 200, NONE);
    assert_eq!(forge.unlisted_runner_activity(false).await.unwrap(), Some(1));
    assert_eq!(forge.unlisted_runner_activity(true).await.unwrap(), Some(0));
    let asked = connected.requests().await;
    assert_eq!(asked.iter().filter(|request| request.starts_with(RUNNERS)).count(), 1);
    assert_eq!(
        connected.rig.log(),
        ["info bitbucket: this token cannot list runners; watching running steps instead"]
    );
    connected.answer(PIPELINES, 400, "odd");
    forge.unlisted_runner_activity(true).await.unwrap_err();
}

// BitbucketForgeTests.testDeletingARunnerGoesToTheForge and BitbucketClientTests.testDeletingAGoneRunnerSucceeds
#[tokio::test]
async fn a_runner_that_is_gone_is_deleted() {
    let connected = Connected::new("acme", &[]).await;
    connected.forge.delete_runner("{r1}").await.unwrap();
    assert_eq!(
        connected.requests().await,
        [format!("DELETE {SHARED_RUNNERS}/%7Br1%7D")]
    );
    connected.answer(
        "DELETE /2.0/workspaces/acme/pipelines-config/runners/%7Br1%7D",
        403,
        "no",
    );
    connected.forge.delete_runner("{r1}").await.unwrap_err();
    connected.forge.delete_runner("..").await.unwrap_err();
    assert_eq!(connected.requests().await.len(), 2, "that is no id");
}
