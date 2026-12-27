//! Opening, losing and closing a session.

use std::fs;
use std::path::Path;
use std::time::Duration;

use kinhin_domain::ListenerForge as _;
use serde_json::{Value, json};

use super::{Fake, HELD, LIMITED, SETS, event, session, target};

fn sessions() -> String {
    format!("POST {SETS}/5/sessions")
}

// ScaleSetSessionRecoveryTests
#[tokio::test]
async fn a_session_is_recorded_while_it_is_open() {
    let fake = Fake::new().await;
    fake.forge.start_listeners().await;
    // A second start does nothing.
    fake.forge.start_listeners().await;
    let record: Value = serde_json::from_slice(&fs::read(fake.session_file()).unwrap()).unwrap();
    let expected = json!({ "scaleSetId": 5, "sessionId": "s1", "ownerName": "acme",
        "createdAt": "2026-12-24T12:30:45Z" });
    assert_eq!(record, expected);
    assert!(fake.seen("/sessions?")[0].ends_with(r#"[Bearer admin1] {"ownerName":"acme"}"#));

    fake.forge.stop_listeners().await;
    assert_eq!(fake.seen("DELETE").len(), 1);
    assert!(!fake.session_file().exists());
    fake.forge.stop_listeners().await;
    assert_eq!(fake.seen("DELETE").len(), 1, "it is closed");
}

#[tokio::test]
async fn a_session_that_cannot_be_deleted_is_used_by_the_next_run() {
    let fake = Fake::new().await;
    fake.forge.start_listeners().await;
    fake.once("DELETE", 400, "no");
    fake.forge.stop_listeners().await;
    assert!(fake.session_file().exists());
    assert!(fake.logged("could not delete the session: GitHub HTTP 400: no"));

    let next = fake.again();
    next.start_listeners().await;
    assert_eq!(fake.seen("PATCH").len(), 1);
    assert_eq!(
        fake.seen("POST")
            .iter()
            .filter(|line| line.contains("/sessions?"))
            .count(),
        1
    );
    next.stop_listeners().await;
}

// ScaleSetSessionRecoveryTests, a recorded session that GitHub has dropped
#[tokio::test]
async fn a_session_that_github_dropped_is_replaced() {
    for (status, body) in [(400, "The session identifier is not valid"), (404, ""), (409, "")] {
        let fake = Fake::new().await;
        fs::create_dir(fake.folder.path().join("state")).unwrap();
        let record = r#"{"scaleSetId":5,"sessionId":"old","ownerName":"acme","createdAt":"2026-12-24T12:00:00Z"}"#;
        fs::write(fake.session_file(), record).unwrap();
        fake.once("PATCH", status, body);
        fake.forge.start_listeners().await;
        assert!(
            fs::read_to_string(fake.session_file()).unwrap().contains("s1"),
            "{status}"
        );
        fake.forge.stop_listeners().await;
    }
}

/// `Tests/Fixtures/state` has the file as Swift writes it.
#[tokio::test]
async fn the_next_run_goes_on_with_a_session_of_swift() {
    let sample = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/Fixtures/state/scaleset-session.json");
    let fake = Fake::new().await;
    fs::create_dir(fake.folder.path().join("state")).unwrap();
    fs::copy(sample, fake.session_file()).unwrap();
    fake.forge.start_listeners().await;
    let renewed = fake.seen("PATCH");
    assert_eq!(renewed.len(), 1);
    assert!(
        renewed[0].contains("/5/sessions/0f8fad5b-d9cb-469f-a165-70867728950e"),
        "{}",
        renewed[0]
    );
    fake.forge.stop_listeners().await;
    assert!(!fake.session_file().exists());
}

#[tokio::test]
async fn a_record_that_is_no_help_is_left() {
    let other = r#"{"scaleSetId":6,"sessionId":"old","ownerName":"acme","createdAt":""}"#;
    let hostile = r#"{"scaleSetId":5,"sessionId":"../../x","ownerName":"acme","createdAt":""}"#;
    for text in ["{", other, hostile] {
        let fake = Fake::new().await;
        fs::create_dir(fake.folder.path().join("state")).unwrap();
        fs::write(fake.session_file(), text).unwrap();
        fake.forge.start_listeners().await;
        assert_eq!(
            (fake.seen("PATCH").len(), fake.seen("/sessions?").len()),
            (0, 1),
            "{text}"
        );
        fake.forge.stop_listeners().await;
    }
}

#[tokio::test]
async fn a_record_that_cannot_be_written_stops_nothing() {
    let fake = Fake::new().await;
    fs::write(fake.folder.path().join("state"), "a file").unwrap();
    fake.forge.start_listeners().await;
    assert_eq!(fake.jobs().await, []);
    assert!(fake.logged("could not record the session for crash recovery"));
    fake.forge.stop_listeners().await;

    let fake = Fake::new().await;
    fake.forge.start_listeners().await;
    fs::remove_file(fake.session_file()).unwrap();
    fs::create_dir(fake.session_file()).unwrap();
    fake.forge.stop_listeners().await;
    assert!(fake.logged("clearing the recorded session"));
}

// ScaleSetSessionRecoveryTests, the hint after three conflicts
#[tokio::test]
async fn a_session_on_another_machine_is_waited_for() {
    let fake = Fake::new().await;
    for _ in 0..4 {
        fake.once(
            &sessions(),
            409,
            r#"{"message":"the scale set already has an active session"}"#,
        );
    }
    fake.forge.start_listeners().await;
    fake.until_seen("GET /queue").await;
    let pauses: Vec<_> = fake.rig.pauses().iter().map(Duration::as_secs).collect();
    assert_eq!(pauses, [2, 4, 8, 16]);
    let log = fake.rig.log();
    let failed: Vec<_> = log.iter().filter(|line| line.contains("listening failed")).collect();
    assert_eq!(failed.len(), 4);
    assert!(failed[1].contains("scale-set session conflict") && failed[2].contains("another kinhin instance (or"));
    assert_eq!(fake.jobs().await, []);
    fake.forge.stop_listeners().await;
}

#[tokio::test]
async fn a_refused_token_is_reported_and_tried_again() {
    let fake = Fake::new().await;
    fake.once(
        "POST /api/v3/repos/acme/web/actions/runners/registration-token",
        401,
        "",
    );
    fake.forge.start_listeners().await;
    fake.until_seen("GET /queue").await;
    let text = "scale-set id unavailable: scale-set admin token unavailable: GitHub rejected the token (401)";
    assert!(fake.logged(text), "{:?}", fake.rig.log());
    fake.forge.stop_listeners().await;
}

// GitHubScaleSetForgeTests, a rate limit
#[tokio::test]
async fn a_rate_limit_is_waited_out() {
    let fake = Fake::new().await;
    fake.once("POST /api/v3/actions/runner-registration", LIMITED, "");
    fake.once(&sessions(), LIMITED, "");
    fake.once(&sessions(), 400, "no");
    fake.forge.start_listeners().await;
    fake.until_seen("GET /queue").await;
    assert_eq!(fake.rig.pauses(), [600, 600, 8].map(Duration::from_secs));
    assert_eq!(fake.seen("/sessions?").len(), 3);
    fake.forge.stop_listeners().await;
}

// GitHubScaleSetListenerTests, the expired queue token
#[tokio::test]
async fn an_expired_queue_token_is_replaced_wherever_it_is_used() {
    let fake = Fake::new().await;
    fake.message(0, 0, &[event("JobAvailable", 11, &json!({}))]);
    fake.once("GET /queue", 401, "");
    fake.once(&format!("POST {SETS}/5/acquirejobs"), 401, "");
    fake.once("DELETE /queue/0", 401, "");
    fake.offer(1);
    fake.forge.start_listeners().await;
    fake.until_seen("lastMessageId=0").await;
    assert_eq!(fake.seen("PATCH").len(), 3);
    assert!(fake.seen("DELETE /queue/0")[1].contains("[Bearer queue2]"));
    assert_eq!(fake.names().await, ["job-11"]);
    fake.forge.stop_listeners().await;
}

#[tokio::test]
async fn a_failed_poll_goes_on_with_the_same_session() {
    let fake = Fake::new().await;
    fake.once("GET /queue", 400, "bad");
    fake.once("GET /queue", 404, "");
    fake.forge.start_listeners().await;
    fake.until(|fake| fake.seen("GET /queue").len() == 3).await;
    assert_eq!(fake.seen("PATCH").len(), 2);
    // Not found may mean that the scale set is gone, so it is looked up again.
    assert_eq!(fake.seen("runnerscalesets?runnerGroupId").len(), 2);
    assert_eq!(fake.jobs().await, []);
    fake.forge.stop_listeners().await;
}

#[tokio::test]
async fn an_acquired_job_that_failed_is_offered_again() {
    let fake = Fake::new().await;
    fake.message(0, 0, &[event("JobAvailable", 11, &json!({}))]);
    fake.once(&format!("POST {SETS}/5/acquirejobs"), 400, "no");
    fake.offer(1);
    fake.forge.start_listeners().await;
    fake.until_seen("DELETE /queue/0").await;
    assert_eq!(fake.seen("acquirejobs").len(), 2);
    fake.forge.stop_listeners().await;
}

#[tokio::test]
async fn a_server_that_does_not_answer_does_not_hold_up_the_end() {
    let targets = [target("kinhin", kinhin_domain::RuntimeId::Docker, &["linux"])];
    let fake = Fake::with(&targets, Duration::ZERO).await;
    fake.forge.start_listeners().await;
    fake.once("DELETE", HELD, "");
    fake.forge.stop_listeners().await;
    assert!(fake.session_file().exists(), "the next start goes on with it");
    assert!(fake.logged("GitHub did not answer in time"));

    // What is under way gets the same time.
    let fake = Fake::with(&targets, Duration::ZERO).await;
    fake.message(0, 0, &[event("JobAvailable", 11, &json!({}))]);
    fake.once(&format!("POST {SETS}/5/acquirejobs"), HELD, "");
    fake.offer(1);
    fake.forge.start_listeners().await;
    fake.until_seen("acquirejobs").await;
    fake.forge.stop_listeners().await;
    assert_eq!(fake.seen("DELETE /queue"), [""; 0], "the message comes again");

    // Not even the first session is there.
    let fake = Fake::with(&targets, Duration::ZERO).await;
    fake.once(&sessions(), HELD, "");
    tokio::join!(fake.forge.start_listeners(), async {
        fake.until_seen("/sessions?").await;
        fake.forge.stop_listeners().await;
    });
    assert_eq!(fake.seen("DELETE"), [""; 0]);

    for held in [format!("GET {SETS}/5?"), "PATCH".to_owned()] {
        let fake = Fake::with(&targets, Duration::ZERO).await;
        fake.once("GET /queue", if held == "PATCH" { 401 } else { 202 }, "");
        fake.once(&held, HELD, "");
        fake.forge.start_listeners().await;
        fake.until_seen(&held).await;
        fake.forge.stop_listeners().await;
        assert_eq!(fake.seen("GET /queue").len(), 1);
    }
}

/// Makes the body of an answer for one fake.
type Body<'a> = &'a dyn Fn(&Fake) -> String;

/// Whatever fails, and wherever, the job is acquired and its message is taken out in the end.
#[tokio::test]
async fn a_listener_goes_on_after_every_failure() {
    let acquire = format!("POST {SETS}/5/acquirejobs");
    let open = sessions();
    let count = format!("GET {SETS}/5?");
    let list = format!("GET {SETS}?");
    let without_count = |fake: &Fake| session(&fake.uri, "s1", "queue1", None).to_string();
    let bad_token = |fake: &Fake| session(&fake.uri, "s1", "line\nbreak", None).to_string();
    let no = |_: &Fake| "no".to_owned();
    let failures: [&[(&str, u16, Body<'_>)]; 11] = [
        &[(&list, 400, &no)],
        &[(&open, 200, &no)],
        &[(&open, 200, &bad_token)],
        &[(&open, 200, &without_count), (&count, 400, &no)],
        &[("GET /queue", 200, &no)],
        &[("GET /queue", 401, &no), ("PATCH", 400, &no)],
        &[(&acquire, 401, &no), ("PATCH", 400, &no)],
        &[(&acquire, 401, &no), (&acquire, 400, &no)],
        &[("DELETE /queue/0", 401, &no), ("PATCH", 400, &no)],
        &[("DELETE /queue/0", 400, &no), ("PATCH", 403, &no)],
        &[("DELETE /queue/0", 404, &no)],
    ];
    for (index, answers) in failures.into_iter().enumerate() {
        let fake = Fake::new().await;
        fake.message(0, 0, &[event("JobAvailable", 11, &json!({}))]);
        for (start, status, body) in answers {
            fake.once(start, *status, &body(&fake));
        }
        fake.offer(1);
        fake.forge.start_listeners().await;
        fake.until_seen("lastMessageId=0").await;
        assert!(!fake.seen("acquirejobs").is_empty(), "{index}");
        assert_eq!(fake.script().once.len(), 0, "{index}");
        fake.forge.stop_listeners().await;
        Fake::assert_no_token_in(&fake.rig.log());
    }
}

/// The room for a job can come long after its message, when the admin token has ended.
#[tokio::test]
async fn a_job_can_be_acquired_late() {
    let fake = Fake::new().await;
    fake.message(0, 0, &[event("JobAvailable", 11, &json!({}))]);
    fake.forge.start_listeners().await;
    fake.until_seen("lastMessageId=0").await;
    fake.rig.clock.advance(Duration::from_hours(2));
    fake.once(
        "POST /api/v3/repos/acme/web/actions/runners/registration-token",
        401,
        "",
    );
    fake.offer(1);
    fake.until_seen("acquirejobs").await;
    assert!(fake.logged("listening failed: scale-set admin token unavailable"));
    fake.forge.stop_listeners().await;
}

#[tokio::test]
async fn a_wait_that_takes_too_long_is_begun_again() {
    let fake = Fake::new().await;
    fake.forge.start_listeners().await;
    fake.until_seen("GET /queue").await;
    tokio::time::pause();
    tokio::time::advance(Duration::from_secs(121)).await;
    tokio::time::resume();
    fake.until(|fake| fake.seen("GET /queue").len() == 2).await;
    assert_eq!(fake.seen("PATCH"), [""; 0], "that is no failure");
    fake.forge.stop_listeners().await;
}

#[tokio::test]
async fn a_message_with_nothing_but_the_count_is_taken_in() {
    let fake = Fake::new().await;
    fake.message(0, 3, &[]);
    fake.forge.start_listeners().await;
    fake.until_seen("lastMessageId=0").await;
    assert_eq!(fake.jobs().await.len(), 3);
    fake.once(
        "GET /queue",
        200,
        r#"{"messageId":1,"messageType":"RunnerScaleSetJobMessages","body":""}"#,
    );
    fake.offer(1);
    fake.until_seen("lastMessageId=1").await;
    assert_eq!(fake.jobs().await.len(), 3);
    fake.forge.stop_listeners().await;
}
