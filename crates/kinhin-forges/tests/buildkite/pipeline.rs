//! The live view of a job and its log.

use kinhin_domain::{Forge as _, ForgeId, PipelineGranularity, PipelineJob, PipelineLogScope, PipelineStepState};

use crate::Connected;
use crate::support::Route;

const LOG: &str = "GET /v2/organizations/acme/pipelines/ios/builds/88/jobs/j2/log";

const TABLE: &[Route] = &[
    (
        "GET /v2/organizations/acme/builds",
        200,
        r#"[{"pipeline":{"slug":"web"},"jobs":[
              {"id":"j9","type":"script","state":"running","agent":{"name":"kinhin-9"}},
              {"id":"j8","type":"script","state":"passed","agent":{"name":"kinhin-1"}}]},
            {"pipeline":{"slug":"ios","name":"iOS"},"number":88,"state":"running","branch":"main","commit":"abc123",
             "web_url":"https://buildkite.com/acme/ios/builds/88","started_at":"2026-10-02T10:00:00Z",
             "jobs":[
               {"id":"j1","type":"script","name":"Build","state":"passed","agent":{"name":"kinhin-0"},
                "started_at":"2026-10-02T10:00:00Z","finished_at":"2026-10-02T10:01:00Z"},
               {"id":"j2","type":"script","name":"Test","state":"running","agent":{"name":"kinhin-1"},
                "web_url":"https://buildkite.com/acme/ios/builds/88#j2"},
               {"id":"w","type":"waiter","state":"waiting"}]}]"#,
    ),
    (LOG, 200, r#"{"content":"\u001b[32mok\u001b[0m\nold\rnew\n","size":12}"#),
    (
        "GET /v2/organizations/acme/pipelines/ios/builds/88/jobs/j1/log",
        200,
        r#"{"content":null}"#,
    ),
];

// BuildkitePipelineDetailTests.testDetailListsTheBuildsScriptJobs
#[tokio::test]
async fn a_build_lists_the_jobs_that_run_on_agents() {
    let connected = Connected::new(&["queue=kinhin"], TABLE).await;
    let detail = async |name| connected.forge.pipeline_detail(name, None).await.unwrap();
    let found = detail("kinhin-1").await.unwrap();
    assert_eq!((found.forge, found.title.as_str()), (ForgeId::Buildkite, "iOS #88"));
    assert_eq!(found.granularity, PipelineGranularity::Job);
    assert_eq!(found.state, PipelineStepState::Running);
    assert_eq!(found.repository.as_deref(), Some("ios"));
    assert_eq!(
        (found.git_ref.as_deref(), found.sha.as_deref(), found.url.as_deref()),
        (
            Some("main"),
            Some("abc123"),
            Some("https://buildkite.com/acme/ios/builds/88")
        )
    );
    assert!(found.started_at.is_some());
    let jobs: Vec<_> = found
        .jobs
        .iter()
        .map(|job| (job.name.as_str(), job.state, job.is_current, job.log_ref.as_deref()))
        .collect();
    let expected = [
        ("Build", PipelineStepState::Succeeded, false, Some("ios|88|j1")),
        ("Test", PipelineStepState::Running, true, Some("ios|88|j2")),
    ];
    assert_eq!(jobs, expected);
    assert!(found.jobs[0].started_at.is_some() && found.jobs[0].finished_at.is_some());
    assert!(found.jobs[1].url.as_deref().unwrap().ends_with("#j2"));

    // Without a number there is no address for a log, and without a name the slug stands for it.
    let bare = detail("kinhin-9").await.unwrap();
    assert_eq!((bare.title.as_str(), bare.jobs[0].log_ref.as_deref()), ("web", None));
    assert_eq!(bare.state, PipelineStepState::Pending);
    assert_eq!(detail("kinhin-0").await, None, "its job is over");
}

// PipelineLogFetchTests, Buildkite
#[tokio::test]
async fn a_log_is_that_of_the_whole_job() {
    let connected = Connected::new(&["queue=kinhin"], TABLE).await;
    let job = |log_ref: Option<&str>| PipelineJob {
        log_ref: log_ref.map(str::to_owned),
        ..PipelineJob::new("j2", "Test", PipelineStepState::Running)
    };
    let log = async |place| connected.forge.pipeline_log(&job(place), None).await;
    let found = log(Some("ios|88|j2")).await.unwrap().unwrap();
    assert_eq!(found.text, "ok\nnew\n");
    assert_eq!((found.scope, found.truncated), (PipelineLogScope::Job, false));
    assert_eq!(connected.requests().await, [LOG]);
    for unusable in [None, Some("ios"), Some("ios|88"), Some("ios|x|j2")] {
        assert_eq!(log(unusable).await.unwrap(), None);
    }
    assert_eq!(connected.requests().await.len(), 1);
    assert_eq!(log(Some("ios|88|j1")).await.unwrap().unwrap().text, "");
    for refused in ["ios|88|j3", "ios|88|..", "..|88|j2"] {
        assert!(log(Some(refused)).await.is_err(), "{refused}");
    }
}
