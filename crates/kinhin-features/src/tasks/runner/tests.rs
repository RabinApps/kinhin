use std::fs;
use std::io;

use kinhin_config::TaskSecret;
use kinhin_testkit::os::Call;

use super::*;
use crate::tasks::RunTrigger;
use crate::tasks::samples::{Bench, Script, lines, task};

const BY_HAND: PendingRun = PendingRun {
    trigger: RunTrigger::Manual,
    scheduled_for: None,
};

fn prints(texts: &[&str]) -> Script {
    Script {
        prints: texts.iter().map(ToString::to_string).collect(),
        ..Script::default()
    }
}

fn exits(code: i32) -> Script {
    Script {
        code,
        ..Script::default()
    }
}

fn holds() -> Script {
    Script {
        holds: true,
        ..Script::default()
    }
}

fn refuses(error: StartError) -> Script {
    Script {
        refusal: Some(error),
        ..Script::default()
    }
}

/// The task `t`, which gets these secrets, by name, item and whether it is a variable.
fn with_secrets(secrets: &[(&str, &str, bool)]) -> Task {
    let secret = |(name, item, in_environment): &(&str, &str, bool)| {
        let secret = TaskSecret {
            keychain: (*item).to_owned(),
            in_environment: *in_environment,
        };
        ((*name).to_owned(), secret)
    };
    Task {
        secrets: secrets.iter().map(secret).collect(),
        ..task("t")
    }
}

fn retries(retries: i64) -> Task {
    Task { retries, ..task("t") }
}

fn ignore(_: RunEvent<'_>) {}

async fn run(bench: &Bench, task: &Task) -> RunRecord {
    run_until(bench, task, &CancellationToken::new()).await
}

async fn run_until(bench: &Bench, task: &Task, cancel: &CancellationToken) -> RunRecord {
    bench.runner.run(task, BY_HAND, cancel, &mut ignore).await
}

fn why(record: &RunRecord) -> String {
    record.reason.as_ref().map(RunReason::describe).unwrap_or_default()
}

fn log_of(bench: &Bench, record: &RunRecord) -> String {
    bench.runner.store.read_log(&record.id).unwrap()
}

#[tokio::test(start_paused = true)]
async fn a_run_leaves_a_record_and_a_log() {
    let bench = Bench::new([prints(&["hello\n", "world\n"])]);
    let cancel = CancellationToken::new();
    let mut seen = Vec::new();
    let mut on_event = |event: RunEvent<'_>| match event {
        RunEvent::Started(record) => seen.push(format!("started, {:?}", record.status)),
        RunEvent::Text(text) => seen.push(text.to_owned()),
    };
    let record = bench.runner.run(&task("t"), BY_HAND, &cancel, &mut on_event).await;
    assert_eq!(seen, ["started, Running", "hello\n", "world\n"]);
    assert_eq!(
        (record.status, record.exit_code, record.attempts),
        (RunStatus::Succeeded, Some(0), 1)
    );
    assert_eq!((record.id.len(), record.reason.is_none()), (8, true));
    assert_eq!(log_of(&bench, &record), "hello\nworld\n");
    let stored = bench.runner.store.run("t", None).unwrap();
    assert_eq!((stored.id, stored.status), (record.id, record.status));
    assert!(stored.ended_at.unwrap().timestamp() > stored.started_at.timestamp());
    assert_eq!(*bench.executor.destroyed.lock().unwrap(), 1);
    assert_eq!(fs::read_dir(bench.root().join("running")).unwrap().count(), 0);
}

/// Swift counts a run that waits for a slot like one that works, and shows an empty log while its container is built.
#[tokio::test(start_paused = true)]
async fn a_run_that_waits_for_its_place_says_so() {
    let full = || Note::Waits("the host is full of a-long-secret".to_owned());
    let tells = vec![
        full(),
        full(),
        Note::Goes,
        Note::Says("Building for a-long-secret".to_owned()),
        full(),
    ];
    let last = Note::Says("Built for a-long-secret".to_owned());
    for refusal in [None, Some(StartError::NotPossible("no".to_owned()))] {
        let is_refused = refusal.is_some();
        let script = Script {
            tells: tells.clone(),
            tells_last: Some(last.clone()),
            refusal,
            ..prints(&["hello\n"])
        };
        let bench = Bench::new([script]);
        bench.runner.redactor.register_secret("a-long-secret");
        let store = bench.runner.store.clone();
        let (asked, never, mut texts) = (task("t"), CancellationToken::new(), Vec::new());
        let mut on_event = |event: RunEvent<'_>| {
            if let RunEvent::Text(text) = event {
                texts.push(text.to_owned());
            }
        };
        let running = bench.runner.run(&asked, BY_HAND, &never, &mut on_event);
        let mut seen = Vec::new();
        let watching = async {
            for _ in 0..5 {
                sleep(Duration::from_millis(500)).await;
                let run = store.run("t", None).unwrap();
                seen.push((run.waiting_for, store.read_log(&run.id).unwrap_or_default()));
                sleep(Duration::from_millis(500)).await;
            }
        };
        let (record, ()) = tokio::join!(running, watching);
        let waits = || Some("the host is full of [REDACTED]".to_owned());
        let line = "Building for [REDACTED]\n".to_owned();
        assert_eq!(
            seen,
            [
                (waits(), String::new()),
                (waits(), String::new()),
                (None, String::new()),
                (None, line.clone()),
                (waits(), line.clone())
            ]
        );
        assert_eq!(
            (record.status == RunStatus::Failed, record.waiting_for.as_ref()),
            (is_refused, None)
        );
        assert_eq!(store.run("t", None).unwrap().waiting_for, None);
        let built = "Built for [REDACTED]\n";
        let hello = if is_refused { "" } else { "hello\n" };
        assert_eq!(texts.concat(), format!("{line}{built}{hello}"));
        assert_eq!(log_of(&bench, &record), format!("{line}{built}{hello}"));
    }
}

#[tokio::test(start_paused = true)]
async fn the_log_of_a_long_run_can_be_read_while_it_goes_on() {
    let script = Script {
        holds: true,
        ..prints(&["one\n", "", "two\n", "three\n", "four\n"])
    };
    let bench = Bench::new([script]);
    let cancel = CancellationToken::new();
    let store = bench.runner.store.clone();
    let mut logs = Vec::new();
    let mut on_event = |event: RunEvent<'_>| {
        if event == RunEvent::Text("four\n") {
            logs.push(store.run("t", None).and_then(|run| store.read_log(&run.id)));
            cancel.cancel();
        }
    };
    let record = bench.runner.run(&task("t"), BY_HAND, &cancel, &mut on_event).await;
    assert_eq!(logs, [Some("one\ntwo\nthree\n".to_owned())]);
    assert_eq!(record.status, RunStatus::Cancelled);
    assert_eq!(log_of(&bench, &record), "one\ntwo\nthree\nfour\n");
}

#[tokio::test(start_paused = true)]
async fn a_run_that_goes_on_says_which_try_it_is() {
    let script = |code: i32| Script {
        code,
        ..prints(&["tries\n"])
    };
    let bench = Bench::new([script(1), script(0)]);
    let (store, mut seen) = (bench.runner.store.clone(), Vec::new());
    let mut on_event = |event: RunEvent<'_>| {
        if event == RunEvent::Text("tries\n") {
            let stored = store.run("t", None).unwrap();
            seen.push((stored.status, stored.attempts));
        }
    };
    let never = CancellationToken::new();
    let record = bench.runner.run(&retries(1), BY_HAND, &never, &mut on_event).await;
    assert_eq!(seen, [(RunStatus::Running, 1), (RunStatus::Running, 2)]);
    assert_eq!((record.status, record.attempts), (RunStatus::Succeeded, 2));
}

#[tokio::test(start_paused = true)]
async fn the_log_shows_what_a_command_printed_before_it_went_quiet() {
    let script = Script {
        holds: true,
        ..prints(&["started\n"])
    };
    let bench = Bench::new([script]);
    let (cancel, store) = (CancellationToken::new(), bench.runner.store.clone());
    let look = async {
        tokio::time::sleep(Duration::from_secs(5)).await;
        let log = store.run("t", None).and_then(|run| store.read_log(&run.id));
        cancel.cancel();
        log
    };
    let quiet = task("t");
    let (record, log) = tokio::join!(run_until(&bench, &quiet, &cancel), look);
    assert_eq!(log, Some("started\n".to_owned()));
    assert_eq!(record.status, RunStatus::Cancelled);
}

#[tokio::test(start_paused = true)]
async fn a_secret_shows_nowhere_however_it_is_printed() {
    let secrets = [
        ("a", Ok("s3cr3t-value-123")),
        ("b", Ok("first-line-of-key\nsecond-line-of-key")),
        ("c", Ok("trailing-secret-9")),
    ];
    let script = prints(&[
        "one s3cr3t-va",
        "lue-123 done\ntwo first-line-of-key\n",
        "second-line-",
        "of-key\nonly second-line-of-key\nthree trailing-",
        "secret-9",
    ]);
    let bench = Bench::with_secrets([script], &secrets);
    let task = with_secrets(&[("A", "a", false), ("B", "b", true), ("C", "c", false)]);
    let cancel = CancellationToken::new();
    let mut shown = String::new();
    let mut on_event = |event: RunEvent<'_>| {
        if let RunEvent::Text(text) = event {
            shown.push_str(text);
        }
    };
    let record = bench.runner.run(&task, BY_HAND, &cancel, &mut on_event).await;
    let expected = "one [REDACTED] done\ntwo [REDACTED]\nonly [REDACTED]\nthree [REDACTED]";
    assert_eq!((shown.as_str(), log_of(&bench, &record).as_str()), (expected, expected));
    let attempts = bench.executor.attempts.lock().unwrap();
    let attempt = attempts.first().unwrap();
    let environment: Vec<_> = attempt.environment.keys().map(String::as_str).collect();
    let files: Vec<_> = attempt.secrets.keys().map(String::as_str).collect();
    assert_eq!((environment, files), (vec!["B"], vec!["A", "B", "C"]));
}

#[tokio::test(start_paused = true)]
async fn a_task_gets_its_variables() {
    let bench = Bench::with_secrets([], &[("key", Ok("value-123456"))]);
    let mut task = with_secrets(&[("KEY", "key", true)]);
    task.env.insert("A".to_owned(), "1".to_owned());
    run(&bench, &task).await;
    let attempts = bench.executor.attempts.lock().unwrap();
    let values = &attempts.first().unwrap().environment;
    let values: Vec<_> = values
        .iter()
        .map(|(name, value)| (name.as_str(), value.expose().as_str()))
        .collect();
    assert_eq!(values, [("A", "1"), ("KEY", "value-123456")]);
}

#[tokio::test(start_paused = true)]
async fn every_missing_secret_is_named_and_nothing_starts() {
    let bench = Bench::with_secrets(
        [],
        &[("there", Ok("value-123456")), ("locked", Err("the store is locked"))],
    );
    let task = Task {
        retries: 3,
        ..with_secrets(&[
            ("ONE", "absent", false),
            ("TWO", "there", false),
            ("THREE", "locked", false),
        ])
    };
    let record = run(&bench, &task).await;
    let why = why(&record);
    assert_eq!((record.status, record.attempts), (RunStatus::Failed, 1));
    assert!(why.contains("absent") && why.contains("the store is locked"), "{why}");
    assert!(!why.contains("there"), "{why}");
    assert!(bench.executor.attempts.lock().unwrap().is_empty());
}

#[tokio::test(start_paused = true)]
async fn a_secret_with_a_nul_byte_can_only_be_a_file() {
    let bench = Bench::with_secrets([], &[("key", Ok("bad\0value"))]);
    let record = run(&bench, &with_secrets(&[("KEY", "key", true)])).await;
    assert!(why(&record).contains("NUL"));
    let record = run(&bench, &with_secrets(&[("KEY", "key", false)])).await;
    assert_eq!(record.status, RunStatus::Succeeded);
}

#[tokio::test(start_paused = true)]
async fn a_short_secret_is_not_masked_and_the_log_says_so() {
    let bench = Bench::with_secrets([], &[("pin", Ok("1234"))]);
    run(&bench, &with_secrets(&[("PIN", "pin", false)])).await;
    let logged = lines(&bench.runner.log).concat();
    assert!(
        logged.starts_with("the secret PIN is shorter than 8 characters"),
        "{logged}"
    );
}

#[tokio::test(start_paused = true)]
async fn a_failed_command_is_tried_again_after_a_while() {
    let bench = Bench::new([exits(1), exits(1), prints(&["ok\n"])]);
    let record = run(&bench, &retries(3)).await;
    assert_eq!((record.status, record.attempts), (RunStatus::Succeeded, 3));
    assert!(bench.clock.elapsed() >= Duration::from_secs(30 + 60));
    let numbers: Vec<_> = bench
        .executor
        .attempts
        .lock()
        .unwrap()
        .iter()
        .map(|try_| try_.number)
        .collect();
    assert_eq!(numbers, [1, 2, 3]);
    let log = "\n--- attempt 2 of 4 ---\n\n--- attempt 3 of 4 ---\nok\n";
    assert_eq!(log_of(&bench, &record), log);
}

#[tokio::test(start_paused = true)]
async fn a_task_that_fails_every_time_has_failed() {
    let bench = Bench::new([exits(2)]);
    let record = run(&bench, &retries(2)).await;
    assert_eq!(
        (record.status, record.attempts, record.exit_code),
        (RunStatus::Failed, 3, Some(2))
    );
    assert_eq!(why(&record), "exited with code 2");
}

#[test]
fn the_wait_before_another_try_doubles_up_to_ten_minutes() {
    let seconds = [1, 2, 3, 5, 6, 1_000, i64::MAX].map(|tries| retry_delay(tries).as_secs());
    assert_eq!(seconds, [30, 60, 120, 480, 600, 600, 30]);
}

#[tokio::test(start_paused = true)]
async fn a_run_that_takes_too_long_is_stopped() {
    let bench = Bench::new([holds()]);
    let record = run(
        &bench,
        &Task {
            timeout: 40,
            ..task("t")
        },
    )
    .await;
    assert_eq!(record.status, RunStatus::TimedOut);
    assert!(bench.clock.elapsed() >= Duration::from_secs(40));
    assert!(why(&record).contains("40s"));
    assert_eq!(*bench.executor.destroyed.lock().unwrap(), 1);
    let record = run(&Bench::new([holds(), exits(0)]), &retries(1)).await;
    assert_eq!((record.status, record.attempts), (RunStatus::Succeeded, 2));
}

#[tokio::test(start_paused = true)]
async fn a_run_is_cancelled_before_it_starts_and_between_two_tries() {
    let bench = Bench::new([refuses(StartError::Cancelled)]);
    let record = run(&bench, &retries(5)).await;
    assert_eq!((record.status, record.attempts), (RunStatus::Cancelled, 1));

    let bench = Bench::new([exits(1)]);
    let cancel = CancellationToken::new();
    let stopping = async {
        tokio::time::sleep(Duration::from_secs(10)).await;
        cancel.cancel();
    };
    let task = retries(5);
    let (record, ()) = tokio::join!(run_until(&bench, &task, &cancel), stopping);
    assert_eq!((record.status, record.attempts), (RunStatus::Cancelled, 1));
}

#[tokio::test(start_paused = true)]
async fn only_what_can_work_later_is_tried_again() {
    let refusal = TaskProblem::IsolationUnavailable {
        isolation: "strict".to_owned(),
        is_mac_os_host: true,
    };
    for (error, attempts, reason) in [
        (StartError::Refused(refusal), 1, "isolation 'strict'"),
        (
            StartError::NotPossible("not on Windows".to_owned()),
            1,
            "not on Windows",
        ),
        (StartError::Failed("no VM".to_owned()), 3, "no VM"),
    ] {
        let bench = Bench::new([refuses(error)]);
        let record = run(&bench, &retries(2)).await;
        assert_eq!((record.status, record.attempts), (RunStatus::Failed, attempts));
        assert!(why(&record).contains(reason));
    }
    let lost = Script {
        lost: Some("the connection broke".to_owned()),
        ..Script::default()
    };
    let record = run(&Bench::new([lost, exits(0)]), &retries(2)).await;
    assert_eq!((record.status, record.attempts), (RunStatus::Succeeded, 2));
}

#[tokio::test(start_paused = true)]
async fn what_a_run_leaves_behind_makes_it_fail() {
    let script = Script {
        leftover: Some("the folder is in use".to_owned()),
        ..Script::default()
    };
    let record = run(&Bench::new([script]), &retries(2)).await;
    assert_eq!((record.status, record.attempts), (RunStatus::Failed, 1));
    let why = why(&record);
    assert!(why.contains("teardown failed: the folder is in use"), "{why}");
}

#[tokio::test(start_paused = true)]
async fn the_files_of_the_last_try_are_kept() {
    let leaves = |code, files: &[&str]| Script {
        code,
        files: Some(Ok(files.iter().map(ToString::to_string).collect())),
        ..Script::default()
    };
    let bench = Bench::new([leaves(1, &["first.txt", "report.txt"]), leaves(1, &["report.txt"])]);
    let task = Task {
        artifacts: vec!["*.txt".to_owned()],
        ..retries(1)
    };
    let record = run(&bench, &task).await;
    assert_eq!(
        (record.status, record.artifacts),
        (RunStatus::Failed, vec!["report.txt".to_owned()])
    );
    let folder = fs::read_dir(bench.runner.store.artifacts("t", &record.id)).unwrap();
    let names: Vec<_> = folder.map(|entry| entry.unwrap().file_name()).collect();
    assert_eq!(names, ["report.txt"]);
}

#[tokio::test(start_paused = true)]
async fn files_that_cannot_be_read_do_not_fail_a_run() {
    let script = Script {
        files: Some(Err("no such folder".to_owned())),
        ..Script::default()
    };
    let bench = Bench::new([script]);
    let task = Task {
        artifacts: vec!["*".to_owned()],
        ..task("t")
    };
    assert_eq!(run(&bench, &task).await.status, RunStatus::Succeeded);
    assert_eq!(
        lines(&bench.runner.log),
        ["collecting the artifacts of t failed: no such folder"]
    );
}

#[tokio::test(start_paused = true)]
async fn a_task_that_another_process_runs_is_left_out_or_waits() {
    let bench = Bench::new([]);
    let held = bench.runner.store.lock_task("t").unwrap();
    let skipped = run(&bench, &task("t")).await;
    assert_eq!((skipped.status, skipped.attempts), (RunStatus::Skipped, 0));
    assert_eq!(bench.runner.store.run("t", None).unwrap().status, RunStatus::Skipped);

    let overlapping = Task {
        concurrency: TaskConcurrency::Allow,
        ..task("t")
    };
    assert_eq!(run(&bench, &overlapping).await.status, RunStatus::Succeeded);

    let queue = Task {
        concurrency: TaskConcurrency::Queue,
        ..task("t")
    };
    let cancel = CancellationToken::new();
    let later = async {
        tokio::time::sleep(Duration::from_secs(10)).await;
        cancel.cancel();
    };
    let (record, ()) = tokio::join!(run_until(&bench, &queue, &cancel), later);
    assert_eq!(record.status, RunStatus::Cancelled);

    let release = async {
        tokio::time::sleep(Duration::from_secs(10)).await;
        drop(held);
    };
    let (record, ()) = tokio::join!(run(&bench, &queue), release);
    assert_eq!(record.status, RunStatus::Succeeded);
}

#[tokio::test(start_paused = true)]
async fn a_lock_that_cannot_be_used_fails_the_run() {
    let bench = Bench::new([]);
    bench.os.fail(Call::CreateDir, 1, io::ErrorKind::PermissionDenied);
    let record = run(&bench, &task("t")).await;
    assert_eq!(record.status, RunStatus::Failed);
    assert!(bench.executor.attempts.lock().unwrap().is_empty());
}

#[tokio::test(start_paused = true)]
async fn a_disk_that_takes_nothing_does_not_stop_a_run() {
    let bench = Bench::new([]);
    let overlapping = Task {
        concurrency: TaskConcurrency::Allow,
        ..task("t")
    };
    // Its marker, and the first record.
    bench.os.fail(Call::CreateDir, 1, io::ErrorKind::PermissionDenied);
    bench.os.fail(Call::CreateDir, 2, io::ErrorKind::PermissionDenied);
    bench.os.fail(Call::Random, 1, io::ErrorKind::Other);
    let record = run(&bench, &overlapping).await;
    assert_eq!((record.status, record.id.len()), (RunStatus::Succeeded, 8));
    let logged = lines(&bench.runner.log);
    let marking = format!("marking run {} as running failed: ", record.id);
    assert!(logged.concat().starts_with(&marking), "{logged:?}");
    assert_eq!(logged.len(), 2);
}

#[tokio::test(start_paused = true)]
async fn a_run_that_does_not_take_place_is_written_down() {
    let bench = Bench::new([]);
    let why = SkipReason::QueueFull;
    bench
        .runner
        .note("t", BY_HAND, RunStatus::Skipped, RunReason::Skipped { why })
        .await;
    let record = bench.runner.store.run("t", None).unwrap();
    assert_eq!(
        (record.status, record.ended_at),
        (RunStatus::Skipped, Some(record.started_at))
    );
}
