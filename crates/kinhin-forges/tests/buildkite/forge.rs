//! The agents, and the jobs of the fleet.

use std::time::Duration;

use kinhin_domain::{Forge as _, ForgeRunner, JobCorrelation, JobOutcome, JobResult, Timestamp};

use kinhin_forges::buildkite::BuildkiteSettings;

use crate::support::Route;
use crate::{Connected, TOKEN, settings};

const AGENTS: &str = "GET /v2/organizations/acme/agents?per_page=100";
const BUILDS: &str =
    "GET /v2/organizations/acme/builds?state%5B%5D=scheduled&state%5B%5D=running&state%5B%5D=failing&per_page=100";
const BUILD: &str = "GET /v2/organizations/acme/pipelines/ios%20app/builds/12";

fn time(text: &str) -> Option<Timestamp> {
    Timestamp::parse_iso8601(text)
}

// BuildkiteForgeTests.testRunnersAndJobsMapToTheUnifiedShape, the agents
#[tokio::test]
async fn an_agent_is_a_runner_while_it_is_connected() {
    let table: &[Route] = &[
        (
            AGENTS,
            200,
            r#"[{"id":"a-1","name":"kinhin-1","connection_state":"connected","job":{"id":"j-2"},
                 "meta_data":["queue=kinhin"]},
                {"id":"a-2","name":"kinhin-2","connection_state":"stopping","job":null}]"#,
        ),
        ("PUT /v2/organizations/acme/agents/a-1/stop", 204, ""),
        (
            "PUT /v2/organizations/acme/agents/a-2/stop",
            400,
            r#"{"message":"not connected"}"#,
        ),
        ("PUT /v2/organizations/acme/agents/a-3/stop", 403, "no"),
    ];
    let connected = Connected::new(&["queue=kinhin"], table).await;
    let forge = &connected.forge;
    let expected = [
        ForgeRunner::online("a-1", "kinhin-1", true),
        ForgeRunner {
            online: false,
            ..ForgeRunner::online("a-2", "kinhin-2", false)
        },
    ];
    assert_eq!(forge.runners().await.unwrap(), expected);
    connected.rig.clock.advance(Duration::from_millis(2_999));
    forge.runners().await.unwrap();
    assert_eq!(connected.requests().await, [AGENTS]);
    // Whoever is about to stop an idle one has to know better.
    assert_eq!(forge.fresh_runners().await.unwrap(), expected);
    assert_eq!(connected.requests().await, [AGENTS; 2]);

    // BuildkiteForgeTests.testDeletingARunnerStopsTheAgent, BuildkiteClientTests.testStoppingADisconnectedAgentSucceeds
    forge.delete_runner("a-1").await.unwrap();
    let received = connected.server.received_requests().await.unwrap();
    assert_eq!(received.last().unwrap().body, br#"{"force":true}"#);
    forge.runners().await.unwrap();
    assert_eq!(connected.requests().await.last().unwrap(), AGENTS);
    forge.delete_runner("a-2").await.unwrap();
    let expected = "info buildkite: agent a-2 is not connected; nothing to stop";
    assert_eq!(connected.rig.log(), [expected]);
    let refused = forge.delete_runner("a-3").await.unwrap_err();
    assert!(refused.to_string().contains("Buildkite forbidden (403)"), "{refused}");
    let asked = connected.requests().await.len();
    let odd = forge.delete_runner("../a-1").await.unwrap_err();
    assert!(
        odd.to_string().contains("the agent id is not a plain identifier"),
        "{odd}"
    );
    assert_eq!(connected.requests().await.len(), asked);
}

const JOBS: &[Route] = &[(
    BUILDS,
    200,
    r#"[{"number":12,"state":"running","pipeline":{"slug":"ios app","name":"iOS"},"jobs":[
          {"id":"j-1","type":"script","name":"Test","state":"scheduled","cluster_id":"c-1",
           "agent_query_rules":["queue=kinhin","os=macos","kinhin-runtime=docker"],
           "created_at":"2026-01-02T03:00:00.000Z","runnable_at":"2026-01-02T03:01:00.000Z"},
          {"id":"j-2","type":"script","name":null,"state":"running","agent_query_rules":["queue=kin*"],
           "agent":{"name":"kinhin-1"},"created_at":"2026-01-02T03:00:00.000Z",
           "started_at":"2026-01-02T03:02:00.000Z"},
          {"id":"j-3","type":"script","name":"Linux","state":"scheduled","agent_query_rules":["queue=linux"]},
          {"id":"j-4","type":"script","name":"Elsewhere","state":"scheduled","cluster_id":"c-0",
           "agent_query_rules":["queue=kinhin"]},
          {"id":"j-5","type":"script","name":"No queue","state":"scheduled","agent_query_rules":null},
          {"id":"j-6","type":"script","name":"Given","state":"assigned","agent_query_rules":["queue=kinhin"]},
          {"id":"j-7","type":"script","name":"Taken","state":"reserved","agent_query_rules":["queue=kinhin"]},
          {"id":"w-1","type":"waiter"},
          {"id":"b-1","type":"manual","state":"blocked","agent_query_rules":["queue=kinhin"]}]}]"#,
)];

// BuildkiteForgeTests.testRunnersAndJobsMapToTheUnifiedShape and testJobsOfAnotherClusterAreNotOurs;
// TelemetryForgeOutcomeTests.testBuildkiteQueuedJobCarriesBuildAndRunnableTime
#[tokio::test]
async fn the_jobs_of_the_fleet_are_those_its_agents_can_take() {
    let connected = Connected::new(&["queue=kinhin", "os=macos"], JOBS).await;
    let queued = connected.forge.queued_jobs().await.unwrap();
    assert_eq!(queued.len(), 1, "{queued:?}");
    assert_eq!(queued[0].name, "Test");
    assert_eq!(queued[0].runner_name, None);
    assert_eq!(queued[0].repository.as_deref(), Some("ios app"));
    let labels = ["queue=kinhin", "os=macos", "kinhin-docker"].map(str::to_owned);
    assert_eq!(queued[0].labels, Some(labels.to_vec()));
    let expected = JobCorrelation {
        run_id: Some("12".to_owned()),
        job_id: Some("j-1".to_owned()),
        workflow: Some("ios app".to_owned()),
        job_name: Some("Test".to_owned()),
        repository: Some("ios app".to_owned()),
        enqueued_at: time("2026-01-02T03:01:00Z"),
        ..JobCorrelation::default()
    };
    assert_eq!(queued[0].correlation, Some(expected));

    let running = connected.forge.running_jobs().await.unwrap();
    assert_eq!(running.len(), 1, "{running:?}");
    assert_eq!(running[0].name, "j-2", "a job without a name has its id");
    assert_eq!(running[0].runner_name.as_deref(), Some("kinhin-1"));
    let correlation = running[0].correlation.as_ref().unwrap();
    assert_eq!(correlation.enqueued_at, time("2026-01-02T03:00:00Z"));
    assert_eq!(correlation.started_at, time("2026-01-02T03:02:00Z"));
    // testPipelineDetailSharesTheBuildListWithTheJobReads
    connected
        .forge
        .pipeline_detail("kinhin-1", None)
        .await
        .unwrap()
        .unwrap();
    assert_eq!(connected.requests().await, [BUILDS]);
    connected.rig.clock.advance(Duration::from_secs(3));
    connected.forge.queued_jobs().await.unwrap();
    assert_eq!(connected.requests().await, [BUILDS; 2]);
}

// BuildkiteForgeTests.testJobWithoutAQueueTargetsTheDefaultQueue, with that of the cluster
#[tokio::test]
async fn a_job_without_a_queue_is_for_the_default_one() {
    for labels in [&["queue=mac"][..], &["os=macos"]] {
        let connected = Connected::new(labels, JOBS).await;
        let queued = connected.forge.queued_jobs().await.unwrap();
        let names: Vec<_> = queued.iter().map(|job| job.name.as_str()).collect();
        assert_eq!(names, ["No queue"], "{labels:?}");
    }
}

#[tokio::test]
async fn what_cannot_be_read_is_an_error() {
    let connected = Connected::new(&["queue=kinhin"], &[]).await;
    let forge = &connected.forge;
    let errors = [
        forge.runners().await.err(),
        forge.queued_jobs().await.err(),
        forge.running_jobs().await.err(),
        forge.pipeline_detail("kinhin-1", None).await.err(),
    ];
    for error in errors {
        let text = error.unwrap().to_string();
        assert!(text.contains("Buildkite returned 404"), "{text}");
        assert!(!text.contains(TOKEN));
    }
}

// TelemetryForgeOutcomeTests, Buildkite
#[tokio::test]
async fn a_finished_job_has_an_outcome() {
    let table: &[Route] = &[(
        BUILD,
        200,
        r#"{"number":12,"pipeline":{"slug":"ios app"},"jobs":[
             {"id":"j-1","type":"script","state":"failed","exit_status":1,"started_at":"2026-01-02T03:02:00.000Z",
              "finished_at":"2026-01-02T03:04:00.000Z"},
             {"id":"j-2","type":"script","state":"running"}]}"#,
    )];
    let connected = Connected::new(&["queue=kinhin"], table).await;
    let correlation = |job: &str, build: &str, pipeline: &str| JobCorrelation {
        job_id: Some(job.to_owned()),
        run_id: Some(build.to_owned()),
        repository: Some(pipeline.to_owned()),
        ..JobCorrelation::default()
    };
    let failed = JobOutcome {
        result: Some(JobResult::Failure),
        started_at: time("2026-01-02T03:02:00Z"),
        completed_at: time("2026-01-02T03:04:00Z"),
        ..JobOutcome::default()
    };
    for (job, expected) in [
        (correlation("j-1", "12", "ios app"), Some(failed)),
        (correlation("j-2", "12", "ios app"), Some(JobOutcome::default())),
        (correlation("j-9", "12", "ios app"), None),
        (correlation("j-1", "x", "ios app"), None),
        (JobCorrelation::default(), None),
    ] {
        assert_eq!(connected.forge.job_outcome(&job).await.unwrap(), expected, "{job:?}");
    }
    assert_eq!(connected.requests().await, [BUILD; 3]);
    for unknown in [correlation("j-1", "13", "ios app"), correlation("j-1", "12", "..")] {
        assert!(connected.forge.job_outcome(&unknown).await.is_err());
    }
}

// BuildkiteForge+Acquisition.swift: a size is for the agent of its own instance to satisfy.
#[tokio::test]
async fn a_job_that_asks_for_a_size_is_ours_while_sizes_are_served() {
    const SIZED: &[Route] = &[(
        BUILDS,
        200,
        r#"[{"number":12,"state":"running","pipeline":{"slug":"app"},"jobs":[
          {"id":"j-1","type":"script","name":"Big","state":"scheduled",
           "agent_query_rules":["queue=kinhin","kinhin-cpu=8","kinhin-memory=16gb"]}]}]"#,
    )];
    for serves_sizes in [true, false] {
        let settings = BuildkiteSettings {
            serves_sizes,
            ..settings(&["queue=kinhin"])
        };
        let connected = Connected::with(settings, SIZED).await;
        assert_eq!(
            connected.forge.queued_jobs().await.unwrap().len(),
            usize::from(serves_sizes)
        );
    }
}
