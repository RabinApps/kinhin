//! The jobs that come over a session.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{Forge as _, ForgeRegistration, ListenerForge as _, RuntimeId};
use kinhin_forges::github::ScaleSetTarget;
use serde_json::json;

use super::{Fake, LONG, event, target};
use crate::support::owned;

// GitHubScaleSetListenerTests; ScaleSetAcquireTests
#[tokio::test]
async fn an_offered_job_is_acquired_before_its_message_is_taken_out() {
    let fake = Fake::new().await;
    fake.message(0, 0, &[event("JobAvailable", 11, &json!({}))]);
    fake.offer(2);
    fake.forge.start_listeners().await;
    fake.until_seen("DELETE /queue/0").await;

    let log = fake.script().log.clone();
    let place = |part: &str| log.iter().position(|line| line.contains(part)).unwrap();
    assert!(place("acquirejobs") < place("DELETE /queue/0"));
    assert!(log[place("acquirejobs")].ends_with("acquirejobs?api-version=6.0-preview [Bearer queue1] [11]"));
    assert!(log[place("GET /queue")].ends_with("/queue?api=1 [Bearer queue1] slots=2"));
    fake.until_seen("lastMessageId=0").await;

    let jobs = fake.jobs().await;
    assert_eq!((jobs[0].name.as_str(), jobs[0].is_assigned), ("job-11", false));
    assert_eq!(jobs[0].runtime_hint, Some(RuntimeId::Docker));
    assert_eq!(jobs[0].labels.as_deref(), Some(&owned(&["linux"])[..]));

    // It gets a runner and ends.
    fake.message(1, 1, &[event("JobAssigned", 11, &json!({}))]);
    fake.message(
        2,
        1,
        &[event(
            "JobStarted",
            11,
            &json!({ "runnerName": "kinhin-1", "runnerId": 9 }),
        )],
    );
    fake.offer(3);
    fake.until_seen("DELETE /queue/2").await;
    assert!(fake.jobs().await[0].is_assigned);
    assert!(
        fake.forge
            .runners_reported_finished(&owned(&["kinhin-1"]))
            .await
            .is_empty()
    );
    fake.message(
        3,
        0,
        &[event(
            "JobCompleted",
            11,
            &json!({ "runnerName": "kinhin-1", "result": "succeeded" }),
        )],
    );
    fake.offer(2);
    fake.until_seen("DELETE /queue/3").await;
    assert_eq!(fake.jobs().await, []);
    let finished = fake
        .forge
        .runners_reported_finished(&owned(&["kinhin-1", "kinhin-2"]))
        .await;
    assert_eq!(finished, owned(&["kinhin-1"]).into_iter().collect());
    fake.forge.stop_listeners().await;
    Fake::assert_no_token_in(&fake.rig.log());
}

#[tokio::test]
async fn a_job_without_a_runner_for_it_stays_with_github() {
    let fake = Fake::new().await;
    let offers = [11, 12].map(|request| event("JobAvailable", request, &json!({})));
    fake.message(0, 0, &offers);
    // A fleet that is paused offers nothing.
    fake.forge.start_listeners().await;
    fake.until_seen("DELETE /queue/0").await;
    fake.until_seen("lastMessageId=0").await;
    assert_eq!(fake.seen("acquirejobs"), [""; 0]);
    assert_eq!(fake.names().await, ["job-11", "job-12"]);

    fake.offer(1);
    fake.until_seen("acquirejobs").await;
    assert!(fake.seen("acquirejobs")[0].ends_with("[11]"));
    fake.until_seen("slots=1").await;

    // Somebody else was faster with the second.
    fake.once(
        "POST /_services/x/_apis/runtime/runnerscalesets/5/acquirejobs",
        200,
        r#"{"count":0,"value":[]}"#,
    );
    fake.offer(2);
    fake.until_seen("slots=2").await;
    assert_eq!(fake.names().await, ["job-11"]);
    fake.forge.stop_listeners().await;
}

#[tokio::test]
async fn an_answer_that_cannot_be_read_counts_as_acquired() {
    let fake = Fake::new().await;
    fake.message(0, 0, &[event("JobAvailable", 11, &json!({}))]);
    fake.once(
        "POST /_services/x/_apis/runtime/runnerscalesets/5/acquirejobs",
        200,
        "?",
    );
    fake.offer(1);
    fake.forge.start_listeners().await;
    fake.until_seen("lastMessageId=0").await;
    assert_eq!(fake.names().await, ["job-11"]);
    assert!(fake.logged("acquired 1 job but could not read the reply"));
    fake.forge.stop_listeners().await;
}

// ScaleSetSessionRecoveryTests, for the jobs of a run that crashed
#[tokio::test]
async fn jobs_from_before_a_restart_are_counted() {
    let fake = Fake::new().await;
    fake.script().assigned = 2;
    fake.forge.start_listeners().await;
    let jobs = fake.jobs().await;
    assert_eq!(jobs.len(), 2);
    assert!(
        jobs.iter()
            .all(|job| job.is_assigned && job.repository.as_deref() == Some("acme/web"))
    );
    fake.forge.stop_listeners().await;
    assert_eq!(
        fake.problem().await,
        "scale-set session is not active: the listener is not started"
    );
}

#[tokio::test]
async fn a_message_with_unknown_parts_does_not_come_again() {
    let fake = Fake::new().await;
    fake.message(
        0,
        1,
        &[event("JobPaused", 1, &json!({})), event("JobAssigned", 2, &json!({}))],
    );
    fake.forge.start_listeners().await;
    fake.until_seen("DELETE /queue/0").await;
    assert_eq!(fake.names().await, ["job-2"]);
    let text = "warn scaleset: kinhin: message 0 has 1 part that kinhin does not know; skipped";
    assert!(
        fake.rig.log().iter().any(|line| line.eq_ignore_ascii_case(text)),
        "{:?}",
        fake.rig.log()
    );
    fake.forge.stop_listeners().await;
}

// GitHubScaleSetListenerTests, a poll without a message
#[tokio::test]
async fn after_a_wait_without_a_message_the_count_is_read() {
    let fake = Fake::new().await;
    fake.script().assigned = 1;
    for _ in 0..2 {
        fake.once("GET /queue", 202, "");
    }
    fake.once("GET /_services/x/_apis/runtime/runnerscalesets/5?", 400, "no");
    fake.forge.start_listeners().await;
    fake.until(|fake| fake.seen("GET /queue").len() == 3).await;
    assert_eq!(fake.seen("runnerscalesets/5?").len(), 2);
    assert_eq!(fake.names().await.len(), 1);
    let text = "statistics refresh failed; serving the last known ones: GitHub HTTP 400: no";
    assert!(fake.logged(text));
    fake.forge.stop_listeners().await;
}

// ScaleSetTargetsTests
#[tokio::test]
async fn each_scale_set_has_its_runtime() {
    let targets = [
        target("kinhin", RuntimeId::Docker, &["linux"]),
        target("kinhin-host", RuntimeId::Host, &["linux", "kinhin-host"]),
    ];
    let fake = Fake::with(&targets, LONG).await;
    assert_eq!(fake.forge.registration(), ForgeRegistration::JitConfig);
    let sets = "GET /_services/x/_apis/runtime/runnerscalesets?runnerGroupId=1&name=kinhin-host";
    fake.once(sets, 500, "down");
    for _ in 0..3 {
        fake.once(sets, 500, "down");
    }
    fake.script().assigned = 1;
    fake.forge.start_listeners().await;
    // Only the second one failed, which is no reason to believe that nothing waits.
    fake.until(|fake| fake.seen("/sessions?").len() == 2).await;
    fake.until_seen("GET /queue").await;
    assert!(fake.logged("listening failed: scale-set id unavailable: GitHub HTTP 500"));

    fake.until(|fake| fake.seen("GET /queue").len() == 2).await;
    let runtimes: Vec<_> = fake.jobs().await.iter().map(|job| job.runtime_hint).collect();
    assert_eq!(runtimes, [Some(RuntimeId::Docker), Some(RuntimeId::Host)]);
    fake.forge.stop_listeners().await;
    assert!(
        fake.problem()
            .await
            .starts_with("kinhin: scale-set session is not active")
    );
}

#[tokio::test]
async fn a_scale_set_without_its_image_is_offered_nothing() {
    let of_image = ScaleSetTarget {
        image: Some("ci-a".to_owned()),
        ..target("kinhin", RuntimeId::Docker, &["linux"])
    };
    let fake = Fake::with(&[of_image], LONG).await;
    let offers = [event("JobAvailable", 11, &json!({}))];
    fake.message(0, 0, &offers);
    let slots = BTreeMap::from([(RuntimeId::Docker, 1)]);
    fake.forge.offer(&slots, &BTreeSet::from(["ci-a".to_owned()]));
    fake.forge.start_listeners().await;
    fake.until_seen("lastMessageId=0").await;
    assert_eq!(fake.seen("acquirejobs"), [""; 0]);

    // Another image that is missing is no reason to wait.
    fake.forge.offer(&slots, &BTreeSet::from(["ci-b".to_owned()]));
    fake.until_seen("acquirejobs").await;
    fake.forge.stop_listeners().await;
}
