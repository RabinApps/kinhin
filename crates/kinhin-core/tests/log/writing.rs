//! The queue, the writer and what happens when one of its outputs fails.

use std::io::{self, ErrorKind, Write};
use std::path::Path;
use std::sync::Arc;
use std::sync::mpsc::{Receiver, Sender, channel};
use std::thread;

use kinhin_core::log::{Format, Log, LogOptions, LogWriter, RotatingLogFile};
use kinhin_core::os::SystemOs;
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::tempdir;

use super::{Screen, log_with, options, read};

const START: &str = "2026-12-24 12:30:45";

/// The messages of a file or a screen, one for each line.
fn messages(text: &str) -> Vec<&str> {
    text.lines()
        .map(|line| line.strip_prefix(START).unwrap_or(line).trim_start())
        .collect()
}

fn quiet() -> LogOptions {
    LogOptions {
        echo: false,
        ..options()
    }
}

/// A log that writes to `kinhin.log` in `directory`.
fn log_in(
    directory: &Path,
    os: &Arc<FaultyOs>,
    options: LogOptions,
    stderr: impl Write + Send + 'static,
) -> (Log, LogWriter) {
    let (log, mut writer) = log_with(options, &[], stderr);
    writer.log_to_directory(os.clone(), directory);
    (log, writer)
}

// MARK: both outputs

#[test]
fn a_line_goes_to_the_file_and_to_standard_error() {
    let root = tempdir().unwrap();
    let logs = root.path().join("Kinhin/logs");
    let screen = Screen::default();
    let (log, writer) = log_in(&logs, &Arc::default(), options(), screen.clone());
    log.info("engine", "started");
    log.close();
    writer.run();
    assert_eq!(
        read(&logs.join("kinhin.log")),
        format!("{START} [info] [engine] started\n")
    );
    assert_eq!(screen.text(), read(&logs.join("kinhin.log")));
}

/// `Log.logOnly` in Swift, for a process whose standard error is a file that nothing rotates.
#[test]
fn a_log_can_go_to_one_file_alone() {
    let root = tempdir().unwrap();
    let path = root.path().join("helper.log");
    let screen = Screen::default();
    let (log, mut writer) = log_with(quiet(), &[], screen.clone());
    writer.log_to(RotatingLogFile::open(Arc::new(SystemOs), path.clone(), 100, 1).unwrap());
    log.info("outside-runner", "started");
    log.close();
    writer.run();
    assert_eq!(messages(&read(&path)), ["[info] [outside-runner] started"]);
    assert_eq!(screen.text(), "");
}

// MARK: the queue

/// A standard error that takes a line only when the test lets it.
struct Gate {
    entered: Sender<()>,
    open: Receiver<()>,
}

impl Write for Gate {
    fn write(&mut self, data: &[u8]) -> io::Result<usize> {
        self.entered.send(()).unwrap();
        // Closed for good means open.
        let _ = self.open.recv();
        Ok(data.len())
    }

    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

/// Logging returns although the writer is stuck, and what did not fit in the queue is counted where it is missing.
#[test]
fn a_stuck_output_never_blocks_logging_and_lost_lines_are_reported() {
    let root = tempdir().unwrap();
    let (entered, has_entered) = channel();
    let (opener, open) = channel();
    let options = LogOptions { queued: 2, ..options() };
    let (log, writer) = log_in(root.path(), &Arc::default(), options, Gate { entered, open });

    let writing = thread::spawn(move || writer.run());
    log.info("t", "1");
    has_entered.recv().unwrap();
    for number in 2..=6 {
        log.info("t", &number.to_string());
    }
    assert_eq!(log.lost_lines(), 3);
    assert_eq!(log.recent(10).len(), 6, "every line is still in memory");

    // 1, 2 and 3, and then the report.
    for _ in 0..3 {
        opener.send(()).unwrap();
        has_entered.recv().unwrap();
    }
    log.info("t", "7");
    drop(opener);
    log.close();
    writing.join().unwrap();

    assert_eq!(
        messages(&read(&root.path().join("kinhin.log"))),
        [
            "[info] [t] 1",
            "[info] [t] 2",
            "[info] [t] 3",
            "[warn] [log] lines missing here: 3. They came faster than they could be written.",
            "[info] [t] 7",
        ]
    );
}

#[test]
fn a_report_of_lost_lines_follows_the_format_of_the_log() {
    let screen = Screen::default();
    let options = LogOptions {
        queued: 0,
        format: Format::Json,
        ..options()
    };
    let (log, writer) = log_with(options, &[], screen.clone());
    log.info("t", "the only one that fits");
    log.info("t", "lost");
    log.close();
    writer.run();
    let text = screen.text();
    let last = text.lines().last().unwrap();
    assert!(
        last.starts_with(r#"{"component":"log","level":"warn","message":"lines missing here: 1."#),
        "{text}"
    );
}

#[test]
fn closing_writes_every_accepted_line_in_order() {
    let root = tempdir().unwrap();
    let options = LogOptions { queued: 800, ..quiet() };
    let (log, writer) = log_in(root.path(), &Arc::default(), options, io::sink());
    let writing = thread::spawn(move || writer.run());
    thread::scope(|scope| {
        for worker in 0..8 {
            let log = log.clone();
            scope.spawn(move || {
                for line in 0..100 {
                    log.info("t", &format!("{worker}/{line}"));
                }
            });
        }
    });
    log.close();
    writing.join().unwrap();

    let entries = log.recent(usize::MAX);
    let numbers: Vec<u64> = entries.iter().map(|entry| entry.seq).collect();
    assert_eq!(numbers, (1..=800).collect::<Vec<_>>());
    let remembered: Vec<String> = entries
        .iter()
        .map(|entry| format!("[info] [t] {}", entry.message))
        .collect();
    assert_eq!(messages(&read(&root.path().join("kinhin.log"))), remembered);
    assert_eq!(log.lost_lines(), 0);
}

#[test]
fn a_line_after_the_end_is_remembered_and_counted() {
    let screen = Screen::default();
    let (log, writer) = log_with(options(), &[], screen.clone());
    log.close();
    log.close();
    writer.run();
    log.info("t", "late");
    assert_eq!(log.lost_lines(), 1);
    assert_eq!(log.recent(1)[0].message, "late");
    assert_eq!(screen.text(), "");
}

#[test]
fn a_log_without_its_writer_counts_every_line() {
    let (log, writer) = log_with(options(), &[], io::sink());
    drop(writer);
    log.info("t", "a");
    assert_eq!(log.lost_lines(), 1);
}

#[test]
fn the_writer_ends_with_the_last_handle() {
    let screen = Screen::default();
    let (log, writer) = log_with(options(), &[], screen.clone());
    let clone = log.clone();
    log.info("t", "a");
    drop(log);
    clone.info("t", "b");
    drop(clone);
    writer.run();
    assert_eq!(messages(&screen.text()), ["[info] [t] a", "[info] [t] b"]);
}

// MARK: outputs that fail

#[test]
fn a_failing_file_is_reported_once_and_used_again_when_it_can_be() {
    let root = tempdir().unwrap();
    let os = Arc::new(FaultyOs::new());
    let screen = Screen::default();
    let (log, writer) = log_in(root.path(), &os, quiet(), screen.clone());
    os.fail(Call::Write, 1, ErrorKind::StorageFull);
    os.fail(Call::Write, 2, ErrorKind::StorageFull);
    for message in ["lost", "lost too", "kept"] {
        log.info("t", message);
    }
    log.close();
    writer.run();

    let reason = io::Error::from(ErrorKind::StorageFull);
    assert_eq!(
        screen.text(),
        format!("kinhin: log file write failed: {reason}; continuing without file logging\n")
    );
    assert_eq!(messages(&read(&root.path().join("kinhin.log"))), ["[info] [t] kept"]);
}

#[test]
fn a_log_file_that_cannot_be_opened_is_reported_and_logging_goes_on() {
    let root = tempdir().unwrap();
    let logs = root.path().join("logs");
    let os = Arc::new(FaultyOs::new());
    os.fail(Call::CreateDir, 1, ErrorKind::PermissionDenied);
    let screen = Screen::default();
    let (log, writer) = log_in(&logs, &os, options(), screen.clone());
    log.info("t", "a");
    log.close();
    writer.run();

    let place = logs.display();
    let reason = io::Error::from(ErrorKind::PermissionDenied);
    assert_eq!(
        screen.text(),
        format!(
            "kinhin: could not open log file in {place}: {reason}; continuing without file logging\n\
             {START} [info] [t] a\n"
        )
    );
}

/// A standard error whose reader is gone.
struct Broken;

impl Write for Broken {
    fn write(&mut self, _data: &[u8]) -> io::Result<usize> {
        Err(ErrorKind::BrokenPipe.into())
    }

    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

#[test]
fn a_failing_standard_error_is_reported_once_in_the_file() {
    let root = tempdir().unwrap();
    let (log, writer) = log_in(root.path(), &Arc::default(), options(), Broken);
    log.info("t", "a");
    log.info("t", "b");
    log.close();
    writer.run();

    let reason = io::Error::from(ErrorKind::BrokenPipe);
    assert_eq!(
        messages(&read(&root.path().join("kinhin.log"))),
        [
            &format!("[warn] [log] could not write to standard error: {reason}"),
            "[info] [t] a",
            "[info] [t] b",
        ]
    );
}
