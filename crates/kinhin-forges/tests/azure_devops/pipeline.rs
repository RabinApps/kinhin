//! The live view of a job and its log.

use kinhin_domain::{
    Forge as _, ForgeId, PipelineGranularity, PipelineJob, PipelineLogScope, PipelineStep, PipelineStepState,
};

use crate::support::Route;
use crate::{Connected, REQUESTS};

const LOG: &str = "GET /acme/proj-1/_apis/build/builds/42/logs/9";
const BUILD: &str = "GET /acme/proj-1/_apis/build/builds/42";
const TIMELINE: &str = "GET /acme/proj-1/_apis/build/builds/42/timeline";
const TABLE: &[Route] = &[
    (
        REQUESTS,
        200,
        r#"{"value":[
          {"requestId":1,"jobName":"Compile","assignTime":"2026-10-02T10:00:00Z","reservedAgent":{"name":"kinhin-1"},
           "definition":{"name":"iOS"},"jobId":"j1","scopeId":"proj-1","owner":{"id":42,"name":"20261002.1"}},
          {"requestId":2,"assignTime":"2026-10-02T10:00:00Z","reservedAgent":{"name":"kinhin-2"}},
          {"requestId":3,"assignTime":"2026-10-02T10:00:00Z","reservedAgent":{"name":"kinhin-3"},
           "scopeId":"..","owner":{"id":42}},
          {"requestId":4,"assignTime":"2026-10-02T10:00:00Z","reservedAgent":{"name":"kinhin-4"},
           "scopeId":"proj-1","owner":{"id":43}},
          {"requestId":5,"assignTime":"2026-10-02T10:00:00Z","reservedAgent":{"name":"kinhin-5"},
           "scopeId":"proj-1","owner":{}}]}"#,
    ),
    (
        TIMELINE,
        200,
        r#"{"records":[
          {"id":"S","type":"Stage","name":"Build","state":"inProgress","order":1},
          {"id":"J2","parentId":"S","type":"Job","state":"pending","order":2,"workerName":"other"},
          {"id":"J1","parentId":"S","type":"Job","name":"Compile","state":"inProgress","order":1,
           "startTime":"2026-10-02T10:00:05Z","log":{"id":8}},
          {"id":"T2","parentId":"J1","type":"Task","state":"inProgress","order":2,"log":{}},
          {"id":"T1","parentId":"J1","type":"Task","name":"Checkout","state":"completed","result":"succeeded",
           "order":1,"startTime":"2026-10-02T10:00:05Z","finishTime":"2026-10-02T10:00:07Z","log":{"id":9}}]}"#,
    ),
    (
        BUILD,
        200,
        r#"{"buildNumber":"20261002.1","sourceBranch":"refs/heads/main","sourceVersion":"abc","definition":{"name":"iOS app"},
          "_links":{"web":{"href":"https://dev.azure.com/acme/p/_build/results?buildId=42"}}}"#,
    ),
    (
        "GET /acme/proj-1/_apis/build/builds/43/timeline",
        200,
        r#"{"records":[]}"#,
    ),
    (LOG, 200, "\u{1b}[32mok\u{1b}[0m\n"),
];

// AzureDevOpsPipelineDetailTests.testDetailMapsTimelineJobsAndTasks and testNoDetailWhenTheRequestCarriesNoBuild
#[tokio::test]
async fn a_build_lists_its_jobs_with_their_tasks() {
    let connected = Connected::new(TABLE).await;
    let detail = async |name| connected.forge.pipeline_detail(name, None).await;
    let found = detail("kinhin-1").await.unwrap().unwrap();
    assert_eq!(
        (found.forge, found.title.as_str()),
        (ForgeId::AzureDevOps, "iOS app #20261002.1")
    );
    assert_eq!(found.granularity, PipelineGranularity::Step);
    assert_eq!(found.repository.as_deref(), Some("iOS"));
    assert_eq!(
        (found.git_ref.as_deref(), found.sha.as_deref()),
        (Some("refs/heads/main"), Some("abc"))
    );
    assert_eq!(
        found.url.as_deref(),
        Some("https://dev.azure.com/acme/p/_build/results?buildId=42")
    );
    assert!(found.started_at.is_some());
    let jobs: Vec<_> = found
        .jobs
        .iter()
        .map(|job| (job.name.as_str(), job.state, job.is_current, job.log_ref.as_deref()))
        .collect();
    let expected = [
        ("Compile", PipelineStepState::Running, true, Some("proj-1|42|8")),
        ("job", PipelineStepState::Pending, false, None),
    ];
    assert_eq!(jobs, expected);
    let steps: Vec<_> = found.jobs[0]
        .steps
        .iter()
        .map(|step| (step.name.as_str(), step.state, step.log_ref.as_deref()))
        .collect();
    let expected = [
        ("Checkout", PipelineStepState::Succeeded, Some("proj-1|42|9")),
        ("task", PipelineStepState::Running, None),
    ];
    assert_eq!(steps, expected);

    for silent in ["kinhin-2", "kinhin-5"] {
        assert_eq!(
            detail(silent).await.unwrap(),
            None,
            "it does not say which build it is of"
        );
    }
    assert_eq!(detail("kinhin-9").await.unwrap(), None);
    detail("kinhin-3").await.unwrap_err();
    assert_eq!(detail("kinhin-4").await.unwrap(), None, "the build has no jobs yet");
    connected.answer(TIMELINE, 403, "no");
    detail("kinhin-1").await.unwrap_err();
}

#[tokio::test]
async fn a_build_that_cannot_be_read_leaves_the_jobs() {
    let connected = Connected::new(TABLE).await;
    for (status, body) in [
        (200, r#"{"_links":{}}"#),
        (200, r#"{"_links":{"web":{}}}"#),
        (403, "no"),
    ] {
        connected.answer(BUILD, status, body);
        let found = connected
            .forge
            .pipeline_detail("kinhin-1", None)
            .await
            .unwrap()
            .unwrap();
        assert_eq!((found.title.as_str(), found.url, found.jobs.len()), ("iOS", None, 2));
    }
}

// PipelineLogFetchTests, Azure DevOps
#[tokio::test]
async fn a_log_is_that_of_the_task_or_of_the_job() {
    let connected = Connected::new(TABLE).await;
    let place = |place: Option<&str>| place.map(str::to_owned);
    let job = PipelineJob {
        log_ref: place(Some("proj-1|42|9")),
        ..PipelineJob::new("J1", "Compile", PipelineStepState::Running)
    };
    let whole = connected.forge.pipeline_log(&job, None).await.unwrap().unwrap();
    assert_eq!(
        (whole.text.as_str(), whole.scope, whole.truncated),
        ("ok\n", PipelineLogScope::Job, false)
    );
    let step = |log_ref| PipelineStep {
        log_ref: place(log_ref),
        ..PipelineStep::new("Checkout", PipelineStepState::Running)
    };
    let of = async |log_ref| connected.forge.pipeline_log(&job, Some(&step(log_ref))).await;
    assert_eq!(
        of(Some("proj-1|42|9")).await.unwrap().unwrap().scope,
        PipelineLogScope::Step
    );
    assert_eq!(connected.requests().await, [LOG, LOG]);
    let received = connected.server.received_requests().await.unwrap();
    assert_eq!(received.last().unwrap().headers["accept"], "text/plain");
    for unusable in [
        None,
        Some("proj-1"),
        Some("proj-1|42"),
        Some("proj-1|x|9"),
        Some("proj-1|42|x"),
    ] {
        assert_eq!(of(unusable).await.unwrap(), None);
    }
    assert_eq!(connected.requests().await.len(), 2);
    for refused in ["proj-1|42|7", "..|42|9"] {
        assert!(of(Some(refused)).await.is_err(), "{refused}");
    }
}
