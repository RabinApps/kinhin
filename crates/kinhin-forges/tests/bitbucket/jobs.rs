//! The steps that wait or run.

use std::time::Duration;

use kinhin_domain::{Forge as _, ForgeJob};

use crate::support::owned;
use crate::{ACTIVE, Connected, FILE, NONE, ONE_RUNNER, PIPELINES, PIPELINES_FILE, RUNNERS, STEPS};

const LINT_WAITS: &str = r#"{"values":[{"uuid":"{s1}","name":"Lint","state":{"name":"PENDING"}}]}"#;

fn names(jobs: &[ForgeJob]) -> Vec<&str> {
    jobs.iter().map(|job| &*job.name).collect()
}

// BitbucketForgeTests.testOnlySelfHostedWaitingStepsCountAsDemand, testAStepsLabelsAreReadBackIntoThePools,
// BitbucketClientTests.testDemandReadsStepsOfActivePipelines
#[tokio::test]
async fn steps_for_a_runner_of_the_users_are_demand() {
    let connected = Connected::new(
        "acme/api",
        &[
            (PIPELINES, 200, ACTIVE),
            (
                STEPS,
                200,
                r#"{"values":[{"uuid":"{s1}","name":"Lint","state":{"name":"PENDING"}},
                    {"uuid":"{s2}","name":"Unit tests","state":{"name":"PENDING","stage":{"name":"PENDING"}}},
                    {"uuid":"{s3}","name":"Cloud tests","state":{"name":"PENDING"}},
                    {"uuid":"{s4}","state":{"name":"PENDING"},"runs_on":["self.hosted","kinhin.docker"]},
                    {"uuid":"{s5}","name":"Windows","state":{"name":"PENDING"},"runs_on":["self.hosted","windows"]},
                    {"uuid":"{s6}","name":"Deploy","state":{"name":"PENDING"},"runs_on":[]}]}"#,
            ),
            (FILE, 200, PIPELINES_FILE),
        ],
    )
    .await;
    let queued = connected.forge.queued_jobs().await.unwrap();
    assert_eq!(names(&queued), ["Lint", "Unit tests", "{s4}", "Deploy"]);
    assert_eq!(queued[0].repository.as_deref(), Some("acme/api"));
    assert_eq!(queued[0].correlation.as_ref().unwrap().job_id.as_deref(), Some("{s1}"));
    assert_eq!(queued[0].labels, Some(owned(&["self.hosted", "macos"])));
    assert_eq!(queued[2].labels, Some(owned(&["self.hosted", "kinhin-docker"])));
    assert!(connected.forge.running_jobs().await.unwrap().is_empty());
    assert_eq!(
        connected.requests().await,
        [
            format!("{PIPELINES}?sort=-created_on&pagelen=100"),
            format!("{STEPS}?pagelen=100"),
            FILE.to_owned()
        ]
    );
    let relabeled = connected.forge.relabeled(&[], &owned(&["Self-Hosted"])).unwrap();
    let queued = relabeled.queued_jobs().await.unwrap();
    assert_eq!(queued[2].labels, Some(owned(&["Self-Hosted", "kinhin.docker"])));
    assert_eq!(connected.requests().await.len(), 3, "the copy has the same memory");
}

// BitbucketForgeTests.testStepsBehindARunningStepOrPausedAreNotYetDemand
#[tokio::test]
async fn a_step_that_needs_no_runner_yet_is_no_demand() {
    let connected = Connected::new(
        "acme/api",
        &[
            (PIPELINES, 200, ACTIVE),
            (
                STEPS,
                200,
                r#"{"values":[
                    {"uuid":"{s0}","name":"Deploy","state":{"name":"PENDING","stage":{"name":"PAUSED"}}},
                    {"uuid":"{s1}","name":"Lint","state":{"name":"IN_PROGRESS"}},
                    {"uuid":"{s2}","name":"Unit tests","state":{"name":"PENDING"}}]}"#,
            ),
            (FILE, 200, PIPELINES_FILE),
        ],
    )
    .await;
    assert!(connected.forge.queued_jobs().await.unwrap().is_empty());
    assert_eq!(names(&connected.forge.running_jobs().await.unwrap()), ["Lint"]);
}

// BitbucketForgeTests.testPipelineWithoutAPipelinesFileIsNotDemand and testUnreadablePipelinesFileFailsOpen
#[tokio::test]
async fn a_step_counts_when_nobody_knows_its_labels() {
    let connected = Connected::new("acme/api", &[(PIPELINES, 200, ACTIVE), (STEPS, 200, LINT_WAITS)]).await;
    assert!(
        connected.forge.queued_jobs().await.unwrap().is_empty(),
        "there is no file"
    );
    for (status, body, problem) in [
        (400, "odd", "Bitbucket HTTP 400: odd"),
        (200, "secret: [unclosed", "it is no valid YAML"),
    ] {
        let connected = Connected::new("acme/api", &[(PIPELINES, 200, ACTIVE), (STEPS, 200, LINT_WAITS)]).await;
        connected.answer(FILE, status, body);
        let queued = connected.forge.queued_jobs().await.unwrap();
        assert_eq!(queued[0].labels, Some(owned(&["self.hosted"])));
        assert_eq!(
            connected.rig.log(),
            [format!(
                "warn bitbucket: could not read bitbucket-pipelines.yml of acme/api@abc123: {problem}"
            )]
        );
    }
    connected.answer(
        PIPELINES,
        200,
        r#"{"values":[{"uuid":"{p1}","state":{"name":"PENDING"},
        "target":{"commit":{"hash":".."}}}]}"#,
    );
    connected.rig.clock.advance(Duration::from_secs(15));
    assert_eq!(
        connected.forge.queued_jobs().await.unwrap().len(),
        1,
        "that is no commit"
    );
    // A pipeline without a commit has no file.
    connected.answer(
        PIPELINES,
        200,
        r#"{"values":[{"uuid":"{p1}","state":{"name":"PENDING"}}]}"#,
    );
    connected.rig.clock.advance(Duration::from_secs(15));
    assert_eq!(connected.forge.queued_jobs().await.unwrap().len(), 1);
}

// BitbucketForgeTests.testRepositoryListAndStepsAreCachedBetweenPolls and
// BitbucketClientTests.testActiveRepositoriesDecodeTheRealRepositoryPayload
#[tokio::test]
async fn one_read_answers_every_question_for_a_minute() {
    const LIST: &str = "GET /2.0/workspaces/acme/pipelines-config/runners";
    let connected = Connected::new(
        "acme",
        &[
            (
                "GET /2.0/repositories/acme",
                200,
                r#"{"pagelen":100,"size":1,"page":1,"values":[{"type":"repository","full_name":"acme/api",
                    "uuid":"{2c3a}","updated_on":"2026-02-14T18:42:09.987654+00:00"}]}"#,
            ),
            (LIST, 200, ONE_RUNNER),
            (PIPELINES, 200, ACTIVE),
            (STEPS, 200, LINT_WAITS),
            (FILE, 200, PIPELINES_FILE),
        ],
    )
    .await;
    let forge = &connected.forge;
    for _ in 0..2 {
        assert_eq!(forge.queued_jobs().await.unwrap().len(), 1);
        assert!(forge.running_jobs().await.unwrap().is_empty());
        assert_eq!(forge.runners().await.unwrap().len(), 1);
    }
    assert_eq!(
        connected.requests().await,
        [
            "GET /2.0/repositories/acme?sort=-updated_on&pagelen=100".to_owned(),
            format!("{PIPELINES}?sort=-created_on&pagelen=100"),
            format!("{STEPS}?pagelen=100"),
            FILE.to_owned(),
            format!("{LIST}?pagelen=100"),
        ]
    );
    connected.rig.clock.advance(Duration::from_secs(59));
    forge.queued_jobs().await.unwrap();
    assert_eq!(connected.requests().await.len(), 5);
    connected.rig.clock.advance(Duration::from_secs(1));
    forge.queued_jobs().await.unwrap();
    assert_eq!(
        connected.requests().await.len(),
        8,
        "the file at a commit never changes"
    );
}

#[tokio::test]
async fn a_poll_that_fails_is_an_error() {
    let connected = Connected::new("acme/api", &[(RUNNERS, 200, NONE), (PIPELINES, 200, ACTIVE)]).await;
    connected.forge.queued_jobs().await.unwrap_err();
    connected.answer(PIPELINES, 400, "odd");
    connected.forge.running_jobs().await.unwrap_err();
    connected.forge.pipeline_detail("kinhin-1", None).await.unwrap_err();
    connected.answer(
        PIPELINES,
        200,
        r#"{"values":[{"uuid":"..","state":{"name":"PENDING"}}]}"#,
    );
    let error = connected.forge.running_jobs().await.unwrap_err().to_string();
    assert!(error.contains("not usable in an address"), "{error}");
    let whole = Connected::new("acme", &[]).await;
    whole.forge.queued_jobs().await.unwrap_err();
}
