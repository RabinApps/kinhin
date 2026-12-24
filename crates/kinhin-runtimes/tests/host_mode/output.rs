//! The logs of the jobs.

use std::fs::{self, OpenOptions};
use std::io::Write;
use std::sync::Mutex;
use std::time::Duration;

use kinhin_domain::{Runtime, RuntimeError, Secret};
use kinhin_runtimes::{HOST_GUEST_JOBS, HOST_OUTPUT, HOST_OUTPUT_AGAIN};
use tokio_util::sync::CancellationToken;

use crate::bench::{Bench, PATIENCE, id};

/// The output of three looks. `on_text` runs with each piece.
async fn follow(bench: &Bench, script: &str, on_text: impl Fn(&str) + Send + Sync) -> Vec<String> {
    let chunks = Mutex::new(Vec::new());
    let sink = |chunk: &str| {
        on_text(chunk);
        chunks.lock().unwrap().push(chunk.to_owned());
    };
    let limit = Duration::from_millis(2_500);
    let runtime = bench.runtime();
    let never = CancellationToken::new();
    runtime
        .stream_exec(&id(), None, script, limit, &never, &sink)
        .await
        .unwrap();
    chunks.into_inner().unwrap()
}

pub async fn it_follows_the_logs_of_every_runner() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    let logs = |number| bench.folder().join(format!("gitea-{number}/joblogs"));
    for number in 1..=2 {
        fs::create_dir_all(logs(number)).unwrap();
    }
    let (one, two) = (logs(1).join("4-1.b_a b.log"), logs(2).join("_\u{e9}.log"));
    // No job can forge the line that names a log, and a character that is only half there waits.
    fs::write(
        &one,
        "\u{1e}KINHIN-STEP 9\nhi \u{20ac}"[..]
            .as_bytes()
            .split_last()
            .unwrap()
            .1,
    )
    .unwrap();
    fs::write(&two, "two\n").unwrap();
    let add = |text: &[u8]| {
        OpenOptions::new()
            .append(true)
            .open(&two)
            .unwrap()
            .write_all(text)
            .unwrap();
    };
    let chunks = follow(&bench, HOST_OUTPUT, |chunk| {
        if chunk.contains("hi") {
            add(b"more \xff\n");
        }
    });
    assert_eq!(
        chunks.await,
        [
            "\u{1e}KINHIN-STEP 1 1 4-1.b\nKINHIN-STEP 9\nhi \u{1e}KINHIN-STEP 2 2 x\ntwo\n",
            "more \u{fffd}\n"
        ]
    );
    // What is there already was shown before. GitHub's runner writes elsewhere.
    let pages = bench.folder().join("github-1").join("_diag").join("pages");
    fs::create_dir_all(&pages).unwrap();
    let later = pages.join("42_step_1.log");
    let writer = tokio::spawn(async move {
        tokio::time::sleep(Duration::from_millis(500)).await;
        fs::write(later, "later\n").unwrap();
    });
    let chunks = follow(&bench, HOST_OUTPUT_AGAIN, |_| {}).await;
    writer.await.unwrap();
    assert_eq!(chunks, ["\u{1e}KINHIN-STEP 3 1 42\nlater\n"]);
}

pub async fn only_logs_are_read() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    let logs = bench.folder().join("odd/joblogs");
    fs::create_dir_all(logs.join("folder.log")).unwrap();
    fs::write(logs.join("notes.txt"), "no").unwrap();
    #[cfg(unix)]
    std::os::unix::fs::symlink(logs.join("notes.txt"), logs.join("link.log")).unwrap();
    fs::write(logs.join("1.log"), "yes\n").unwrap();
    let chunks = follow(&bench, HOST_OUTPUT, |_| {}).await;
    assert_eq!(chunks.concat().lines().last(), Some("yes"));
    assert_eq!(chunks.concat().lines().count(), 2);
}

pub async fn it_ends_in_time_and_when_cancelled() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    assert_eq!(follow(&bench, HOST_OUTPUT, |_| {}).await, Vec::<String>::new());
    let (runtime, cancel) = (bench.runtime(), CancellationToken::new());
    cancel.cancel();
    let sink = |_: &str| {};
    let cancelled = runtime
        .stream_exec(&id(), None, HOST_OUTPUT, PATIENCE, &cancel, &sink)
        .await;
    assert!(matches!(cancelled, Err(RuntimeError::Cancelled)));
    let script = runtime
        .stream_exec(&id(), None, "echo hello", PATIENCE, &cancel, &sink)
        .await;
    assert!(matches!(script, Err(RuntimeError::StreamUnsupported)));
}

/// What the script of `BitbucketForge.guestJobsScript` prints in a container.
pub async fn the_logs_of_the_runners_say_whether_they_had_a_job() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    let read = || async {
        let (runtime, never) = (bench.runtime(), CancellationToken::new());
        let script = Secret::new(HOST_GUEST_JOBS.to_owned());
        runtime.exec_registration(&id(), None, script, PATIENCE, &never).await
    };
    assert!(read().await.is_err(), "there is no such instance");
    let log = |number, text: &str| {
        let folder = bench.folder().join(format!("bitbucket-{number}"));
        fs::create_dir_all(&folder).unwrap();
        fs::write(folder.join("daemon.log"), text).unwrap();
    };
    fs::create_dir_all(bench.folder().join("bitbucket-0")).unwrap();
    assert_eq!(read().await.unwrap().stdout, "+0000\n");
    let step = "[2026-12-19 21:27:31,271] Executing step. StepId{a}\n";
    log(1, &format!("Executing step.\n[x] Runner starting.\n[x\n{step}"));
    assert_eq!(
        read().await.unwrap().stdout,
        format!("+0000\nKINHIN-RUNNER-LOG\n{step}")
    );
    // The last lines, and the start of each.
    let endless = format!("[t] Finished executing step.{}", "y".repeat(300));
    log(1, &format!("{step}{}", format!("{endless}\n").repeat(60)));
    let expected = format!("{}\n", endless.split_at(200).0).repeat(60);
    let result = read().await.unwrap();
    assert!(result.succeeded());
    assert_eq!(result.stdout, format!("+0000\nKINHIN-RUNNER-LOG\n{expected}"));
}
