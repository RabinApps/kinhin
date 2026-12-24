//! The estimates over the RPC. `EtaCommandTests` and `EtaRebuildCommandTests`, as far as the daemon answers them.

use kinhin_domain::{FinishedJob, JobCorrelation, JobOutcome, JobResult, Timestamp};
use kinhin_schema::rpc::{EtaConfidence, EtaRebuildReply};

use crate::world::{CONFIG, World};

/// A job that ended a minute ago and took `seconds`.
fn listed(id: &str, seconds: f64) -> FinishedJob {
    let now = std::time::UNIX_EPOCH.elapsed().unwrap().as_secs_f64() - 60.0;
    FinishedJob {
        correlation: JobCorrelation {
            job_id: Some(id.to_owned()),
            ..JobCorrelation::default()
        },
        outcome: JobOutcome {
            result: Some(JobResult::Success),
            started_at: Timestamp::from_unix_seconds(now - seconds).ok(),
            completed_at: Timestamp::from_unix_seconds(now).ok(),
            steps: Vec::new(),
        },
    }
}

#[tokio::test]
async fn the_history_is_rebuilt_shown_and_cleared() {
    let world = World::empty();
    world.configure(&format!(
        "{CONFIG}max_runners: 1\neta: {{enabled: true, min_samples: 2}}\n"
    ));
    world.wait_for_jobs(3);
    let daemon = world.start().await;
    daemon.until_status("a queue", |status| status.queue_depth == 3).await;
    let client = &daemon.client;
    let status = client.eta_status().await.unwrap();
    assert!(status.enabled && !status.store_built);
    assert_eq!(
        (status.samples, status.min_samples, status.lookback_days),
        (Some(0), Some(2), Some(30))
    );
    assert_eq!((status.queue_clear, status.running_job_estimates), (None, None));
    let reply = |rebuilt| EtaRebuildReply { enabled: true, rebuilt };
    assert_eq!(client.eta_rebuild().await.unwrap(), reply(false));

    let history = vec![listed("1", 100.0), listed("2", 100.0), listed("3", 100.0)];
    world.outside.forge.set_history(Some(history));
    assert_eq!(client.eta_rebuild().await.unwrap(), reply(true));
    let status = client.eta_status().await.unwrap();
    assert!(status.store_built);
    let estimate = status.queue_clear.unwrap();
    assert_eq!(
        (estimate.samples, estimate.queue_depth, estimate.effective_job_capacity),
        (3, 3, 1)
    );
    let near = |found: Option<f64>, expected: f64| assert!((found.unwrap() - expected).abs() < 0.01, "{found:?}");
    near(estimate.typical_duration_seconds, 100.0);
    near(estimate.median_duration_seconds, 100.0);
    near(estimate.estimated_clear_seconds, 300.0);
    // The forges do not say where the jobs ran.
    assert_eq!(estimate.confidence, Some(EtaConfidence::Low));
    let jobs = estimate.job_estimates.unwrap();
    assert_eq!(jobs.len(), 3);
    assert!(jobs[0].id.is_some());
    near(jobs[1].estimated_finish_seconds, 200.0);
    assert!(status.running_job_estimates.is_some());
    assert!(world.file("eta.sqlite").exists());

    client.eta_clear().await.unwrap();
    assert!(!client.eta_status().await.unwrap().store_built);
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn the_estimates_are_off_unless_the_config_says_otherwise() {
    let world = World::new();
    let daemon = world.start().await;
    let client = &daemon.client;
    let status = client.eta_status().await.unwrap();
    assert_eq!(
        (status.enabled, status.store_built, status.samples),
        (false, false, Some(0))
    );
    let nothing = EtaRebuildReply {
        enabled: false,
        rebuilt: false,
    };
    assert_eq!(client.eta_rebuild().await.unwrap(), nothing);
    client.eta_clear().await.unwrap();
    assert!(!world.file("eta.sqlite").exists());
    daemon.end().await.unwrap();
}

/// Swift answers `ok` and does nothing.
#[tokio::test]
async fn a_history_that_cannot_be_used_is_an_error() {
    let world = World::empty();
    let daemon = world.start().await;
    let error = daemon.client.eta_rebuild().await.unwrap_err();
    assert!(error.to_string().contains("the daemon has no fleet yet"), "{error}");
    daemon.end().await.unwrap();

    let world = World::empty();
    world.configure(&format!("{CONFIG}eta: {{enabled: true}}\n"));
    std::fs::write(world.file("eta.sqlite"), [b'x'; 1_024]).unwrap();
    let daemon = world.start().await;
    for error in [
        daemon.client.eta_rebuild().await.unwrap_err(),
        daemon.client.eta_clear().await.unwrap_err(),
    ] {
        assert!(error.to_string().contains("file is not a database"), "{error}");
    }
    assert!(!daemon.client.eta_status().await.unwrap().store_built);
    daemon.end().await.unwrap();
}
