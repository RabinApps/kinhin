//! The pipeline that runs, and the logs of its steps.

use kinhin_domain::{Forge as _, PipelineGranularity, PipelineJob, PipelineLogScope, PipelineStepState};

use crate::{ACTIVE, Connected, NONE, PIPELINES, STEPS};

// BitbucketPipelineDetailTests.testDetailListsThePipelinesSteps
#[tokio::test]
async fn the_steps_of_a_pipeline_are_its_jobs() {
    let connected = Connected::new(
        "acme/api",
        &[
            (PIPELINES, 200, ACTIVE),
            (
                STEPS,
                200,
                r#"{"values":[
                    {"uuid":"{s1}","name":"Build","state":{"name":"COMPLETED","result":{"name":"SUCCESSFUL"}},
                     "started_on":"2026-10-02T09:59:10Z","completed_on":"2026-10-02T10:00:00Z"},
                    {"uuid":"{s2}","name":"Test","state":{"name":"IN_PROGRESS"},"started_on":"2026-10-02T10:00:00Z"},
                    {"uuid":"{s3}","state":{"name":"PENDING"}},
                    {"uuid":"{s4}","name":"d","state":{"name":"COMPLETED","result":{"name":"STOPPED"}}},
                    {"uuid":"{s5}","name":"e","state":{"name":"COMPLETED","result":{"name":"NOT_RUN"}}},
                    {"uuid":"{s6}","name":"f","state":{"name":"COMPLETED","result":{"name":"ERROR"}}},
                    {"uuid":"{s7}","name":"g","state":{}}]}"#,
            ),
        ],
    )
    .await;
    let found = connected
        .forge
        .pipeline_detail("kinhin-1", Some("acme/api"))
        .await
        .unwrap()
        .unwrap();
    assert_eq!(found.title, "Pipeline #9");
    assert_eq!(
        found.url.as_deref(),
        Some("https://bitbucket.org/acme/api/pipelines/results/9")
    );
    assert_eq!(found.granularity, PipelineGranularity::Job);
    assert_eq!(found.repository.as_deref(), Some("acme/api"));
    assert_eq!(found.git_ref.as_deref(), Some("main"));
    assert_eq!(found.sha.as_deref(), Some("abc123"));
    assert!(found.started_at.is_some());
    let states: Vec<_> = found
        .jobs
        .iter()
        .map(|job| (&*job.name, job.state, job.is_current))
        .collect();
    assert_eq!(
        states,
        [
            ("Build", PipelineStepState::Succeeded, false),
            ("Test", PipelineStepState::Running, true),
            ("step", PipelineStepState::Pending, false),
            ("d", PipelineStepState::Cancelled, false),
            ("e", PipelineStepState::Skipped, false),
            ("f", PipelineStepState::Failed, false),
            ("g", PipelineStepState::Pending, false),
        ]
    );
    assert_eq!(found.jobs[0].log_ref.as_deref(), Some("acme/api|{p1}|{s1}"));
    assert!(found.jobs[0].finished_at.is_some() && found.jobs[1].started_at.is_some());
}

#[tokio::test]
async fn the_pipeline_of_the_repository_comes_first() {
    const RUNNING: &str = r#"{"values":[{"uuid":"{s}","state":{"name":"IN_PROGRESS"}}]}"#;
    const PIPELINE: &str = r#"{"values":[{"uuid":"{p}","state":{"name":"IN_PROGRESS"},"target":{}}]}"#;
    let connected = Connected::new(
        "acme",
        &[
            (
                "GET /2.0/repositories/acme",
                200,
                r#"{"values":[{"full_name":"acme/a"},{"full_name":"acme/b"}]}"#,
            ),
            ("GET /2.0/repositories/acme/a/pipelines/", 200, PIPELINE),
            ("GET /2.0/repositories/acme/b/pipelines/", 200, PIPELINE),
            ("GET /2.0/repositories/acme/a/pipelines/%7Bp%7D/steps", 200, RUNNING),
            ("GET /2.0/repositories/acme/b/pipelines/%7Bp%7D/steps", 200, RUNNING),
        ],
    )
    .await;
    for (repository, expected) in [(Some("acme/b"), "acme/b"), (Some("acme/c"), "acme/a"), (None, "acme/a")] {
        let found = connected.forge.pipeline_detail("x", repository).await.unwrap().unwrap();
        assert_eq!(found.repository.as_deref(), Some(expected));
        assert_eq!((&*found.title, found.url), ("Pipeline", None));
    }
    let idle = Connected::new("acme/api", &[(PIPELINES, 200, NONE)]).await;
    assert!(idle.forge.pipeline_detail("x", None).await.unwrap().is_none());
}

#[tokio::test]
async fn the_log_of_a_step_is_text() {
    const LOG: &str = "GET /2.0/repositories/acme/api/pipelines/%7Bp1%7D/steps/%7Bs1%7D/log";
    let connected = Connected::new("acme/api", &[(LOG, 200, "+ make\nok\n")]).await;
    let job = |log_ref: Option<&str>| PipelineJob {
        log_ref: log_ref.map(str::to_owned),
        ..PipelineJob::new("{s1}", "Build", PipelineStepState::Running)
    };
    let log = connected
        .forge
        .pipeline_log(&job(Some("acme/api|{p1}|{s1}")), None)
        .await
        .unwrap()
        .unwrap();
    assert_eq!(log.text.trim_end(), "+ make\nok");
    assert_eq!((log.scope, log.truncated), (PipelineLogScope::Job, false));
    let received = connected.server.received_requests().await.unwrap();
    assert_eq!(received.last().unwrap().headers["accept"], "application/octet-stream");
    for place in [None, Some("acme/api|{p1}"), Some("a|b|c|d")] {
        assert!(connected.forge.pipeline_log(&job(place), None).await.unwrap().is_none());
    }
    for place in [
        "acme|{p1}|{s1}",
        "acme/api|..|{s1}",
        "acme/api|{p1}|..",
        "../api|{p1}|{s1}",
    ] {
        connected.forge.pipeline_log(&job(Some(place)), None).await.unwrap_err();
    }
    assert_eq!(connected.requests().await.len(), 1, "a name that is none leads nowhere");
    connected
        .forge
        .pipeline_log(&job(Some("acme/api|{p1}|{s2}")), None)
        .await
        .unwrap_err();
}
