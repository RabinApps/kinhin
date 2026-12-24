//! What a runner's own log says.

use kinhin_domain::{Forge as _, GuestJobs, JobResult, Timestamp};

use crate::Connected;
use crate::support::owned;

const WAITING: &str = "\
[2026-12-19 21:27:25,959] Runner starting.
[2026-12-19 21:27:27,307] Updating runner state to \"ONLINE\".
";
/// As runner 6.0.8 wrote it.
const WORKED: &str = "\
[2026-12-19 21:27:31,260] Setting runner state to executing step.
[2026-12-19 21:27:31,271] Executing step. StepId{accountUuid={1}, stepUuid={2}}
[2026-12-19 21:27:33,769] Executing build script in native script.
[2026-12-19 21:28:34,663] Completing step with result Result{status=PASSED, error=None}.
[2026-12-19 21:28:34,844] Finished executing step. StepId{accountUuid={1}, stepUuid={2}}
";

fn assert_near(time: Option<Timestamp>, expected: &str) {
    let expected = Timestamp::parse_iso8601(expected).unwrap();
    assert!(time.unwrap().seconds_since(expected).abs() < 0.001);
}

#[tokio::test]
async fn the_script_is_the_one_of_swift() {
    let forge = Connected::new("acme", &[]).await.forge;
    let script = forge
        .guest_jobs()
        .unwrap()
        .guest_jobs_script(&owned(&["kinhin-1-r1", "it's"]));
    assert_eq!(script, include_str!("golden/guest-jobs.sh"));
}

/// Runs the real script in a home that holds `log`, and reads its output back.
#[cfg(unix)]
async fn read(log: Option<&str>) -> Option<GuestJobs> {
    let forge = Connected::new("acme", &[]).await.forge;
    let jobs = forge.guest_jobs().unwrap();
    let home = tempfile::tempdir().unwrap();
    let directory = home.path().join("bitbucket-runners/kinhin-1");
    std::fs::create_dir_all(&directory).unwrap();
    if let Some(log) = log {
        std::fs::write(directory.join("runner.log"), log).unwrap();
    }
    let output = std::process::Command::new("/bin/bash")
        .args(["-c", &jobs.guest_jobs_script(&owned(&["kinhin-1"]))])
        .env_clear()
        .env("HOME", home.path())
        .env("PATH", "/usr/bin:/bin")
        .env("TZ", "UTC")
        .output()
        .unwrap();
    assert!(output.status.success());
    jobs.guest_jobs_from_output(&String::from_utf8(output.stdout).unwrap())
}

// BitbucketGuestJobsTests.testTheRunnersLogSaysWhetherItWorked
#[cfg(unix)]
#[tokio::test]
async fn a_log_in_the_guest_says_whether_the_runner_worked() {
    assert_eq!(read(Some(WAITING)).await, Some(GuestJobs::default()));
    assert_eq!(read(None).await, None, "no log says nothing either way");
    let jobs = read(Some(&format!("{WAITING}{WORKED}"))).await.unwrap();
    assert!(jobs.ran_job);
    let outcome = jobs.last_outcome.unwrap();
    assert_eq!(outcome.result, Some(JobResult::Success));
    assert_near(outcome.started_at, "2026-12-19T21:27:31.271Z");
    assert_near(outcome.completed_at, "2026-12-19T21:28:34.844Z");
}

// BitbucketGuestJobsTests.testResultsAndUnfinishedSteps
#[tokio::test]
async fn a_result_can_be_unknown_and_a_step_unfinished() {
    let forge = Connected::new("acme", &[]).await.forge;
    let jobs = forge.guest_jobs().unwrap();
    let read = |log: &str| {
        let output = format!("+0000\nKINHIN-RUNNER-LOG\n{log}");
        jobs.guest_jobs_from_output(&output).unwrap()
    };
    for (status, result) in [
        ("PASSED", Some(JobResult::Success)),
        ("FAILED", Some(JobResult::Failure)),
        ("ERROR", Some(JobResult::Failure)),
        ("STOPPED", Some(JobResult::Cancellation)),
        ("NEW", None),
    ] {
        let outcome = read(&WORKED.replace("PASSED", status)).last_outcome;
        assert_eq!(outcome.unwrap().result, result, "{status}");
    }
    let started = GuestJobs {
        ran_job: true,
        last_outcome: None,
    };
    let (unfinished, _) = WORKED.split_once("[2026-12-19 21:28:34,663]").unwrap();
    assert_eq!(read(unfinished), started);
    // The last lines of a long step, without its start.
    let (_, rest) = WORKED.split_once("native script.\n").unwrap();
    assert_eq!(read(rest), started);
    // Another runner of the guest.
    assert_eq!(
        read(&format!(
            "{unfinished}KINHIN-RUNNER-LOG\n{rest}\n[odd\n[noon] Executing step.\n"
        )),
        started
    );
    let none = |text: &str| WORKED.replace("Result{status=PASSED, error=None}.", text);
    assert_eq!(read(&none("?")).last_outcome.unwrap().result, None);
    assert_eq!(
        read(&none("status=PASSED")).last_outcome.unwrap().result,
        Some(JobResult::Success)
    );
    assert_eq!(jobs.guest_jobs_from_output(""), None);
}

#[tokio::test]
async fn of_two_runners_the_last_step_counts() {
    let forge = Connected::new("acme", &[]).await.forge;
    let jobs = forge.guest_jobs().unwrap();
    let earlier = WORKED.replace("21:", "20:").replace("PASSED", "FAILED");
    let output = format!("+0100\r\nKINHIN-RUNNER-LOG\n{WORKED}KINHIN-RUNNER-LOG\n{earlier}");
    let outcome = jobs.guest_jobs_from_output(&output).unwrap().last_outcome.unwrap();
    assert_eq!(outcome.result, Some(JobResult::Success));
    assert_near(outcome.completed_at, "2026-12-19T20:28:34.844Z");
}

#[tokio::test]
async fn a_log_on_this_machine_is_in_its_own_time() {
    let forge = Connected::new("acme", &[]).await.forge;
    let jobs = forge.guest_jobs().unwrap();
    let read = |log: &[u8], zone| jobs.guest_jobs_from_log(log, zone).unwrap();
    let mut log = format!("{WAITING}Executing step.\n[] x\n{WORKED}").into_bytes();
    log.extend(b"\xff\xfe\n");
    let outcome = read(&log, "Europe/Berlin").last_outcome.unwrap();
    assert_near(outcome.completed_at, "2026-12-19T20:28:34.844Z");
    let outcome = read(&log, "Nowhere/Else").last_outcome.unwrap();
    assert_eq!((outcome.result, outcome.completed_at), (Some(JobResult::Success), None));
    assert_eq!(read(WAITING.as_bytes(), "UTC"), GuestJobs::default());
    // Only the last lines are read, and only the start of each.
    let many = format!(
        "{WORKED}{}",
        format!("[x] Executing step. {}\n", "y".repeat(300)).repeat(60)
    );
    assert_eq!(read(many.as_bytes(), "UTC").last_outcome, None);
}
