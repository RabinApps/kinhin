//! The one place that writes lines out.

use std::io::Write;
use std::path::Path;
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc::Receiver;

use super::entry::{Details, Entry, Format, Level, Line};
use super::rotating_file::RotatingLogFile;
use super::zone::Zone;
use crate::clock::Clock;
use crate::os::Os;
use crate::private_file::create_private_directory;

/// The component of the lines the log writes about itself.
const OWN_COMPONENT: &str = "log";
/// The name of the log in its directory.
const FILE_NAME: &str = "kinhin.log";

/// Writes the lines of a [`Log`](super::Log) to its file and to standard error. It owns both, so nothing else ever waits
/// for them.
///
/// Whoever creates the log runs the writer on a thread of its own, and waits for that thread after
/// [`Log::close`](super::Log::close).
#[must_use = "without its writer a log is only kept in memory"]
pub struct LogWriter {
    pub(super) queue: Receiver<Line>,
    pub(super) batch: usize,
    pub(super) lost: Arc<AtomicU64>,
    pub(super) reported_lost: u64,
    pub(super) sinks: Sinks,
}

impl LogWriter {
    /// Also logs to `file` from now on, instead of any file it had.
    pub fn log_to(&mut self, file: RotatingLogFile) {
        self.sinks.file = Some(file);
        self.sinks.file_failed = false;
    }

    /// Also logs to `kinhin.log` in `directory`, which is created for its owner only when it is missing. When that fails
    /// it says so on standard error, and logging goes on without a file.
    pub fn log_to_directory(&mut self, os: Arc<dyn Os>, directory: &Path) {
        let opened = create_private_directory(os.as_ref(), directory).and_then(|()| {
            RotatingLogFile::open(
                os,
                directory.join(FILE_NAME),
                RotatingLogFile::DEFAULT_MAX_BYTES,
                RotatingLogFile::DEFAULT_KEEP,
            )
        });
        match opened {
            Ok(file) => self.log_to(file),
            Err(error) => {
                let place = directory.display();
                self.sinks
                    .report_file(&format!("could not open log file in {place}: {error}"));
            }
        }
    }

    /// Writes every line the log accepts, until it is closed or its last handle is dropped, and then what is still queued.
    /// It blocks the thread it runs on, so never call it from async code.
    pub fn run(mut self) {
        while let Ok(line) = self.queue.recv() {
            self.sinks.write(&line);
            // Lines are lost while the queue is full, so what is queued now was logged before them.
            for line in self.queue.try_iter().take(self.batch) {
                self.sinks.write(&line);
            }
            self.report_lost();
        }
        self.report_lost();
    }

    fn report_lost(&mut self) {
        let lost = self.lost.load(Ordering::Relaxed);
        let new = lost - self.reported_lost;
        if new > 0 {
            self.reported_lost = lost;
            let line = self.sinks.own_line(format!(
                "lines missing here: {new}. They came faster than they could be written."
            ));
            self.sinks.write(&line);
        }
    }
}

/// Where lines go. One that fails is reported once on the other, and is still tried for every line, so it carries on when
/// it can.
pub(super) struct Sinks {
    pub(super) stderr: Box<dyn Write + Send>,
    pub(super) echo: bool,
    pub(super) stderr_failed: bool,
    pub(super) file: Option<RotatingLogFile>,
    pub(super) file_failed: bool,
    pub(super) zone: Zone,
    pub(super) clock: Arc<dyn Clock>,
    /// The format of the last line, which the log's own lines follow.
    pub(super) format: Format,
}

impl Sinks {
    fn write(&mut self, line: &Line) {
        self.format = line.format;
        let text = line.text(&self.zone);
        if self.echo
            && let Err(error) = self.stderr.write_all(text.as_bytes())
            && !self.stderr_failed
        {
            self.stderr_failed = true;
            let report = self.own_line(format!("could not write to standard error: {error}"));
            self.append(&report.text(&self.zone));
        }
        self.append(&text);
    }

    fn append(&mut self, text: &str) {
        if let Some(file) = &mut self.file
            && let Err(error) = file.append(text.as_bytes())
        {
            self.report_file(&format!("log file write failed: {error}"));
        }
    }

    fn report_file(&mut self, problem: &str) {
        if self.file_failed {
            return;
        }
        self.file_failed = true;
        let report = format!("kinhin: {problem}; continuing without file logging\n");
        // Both sinks have failed when this does, so nothing is left to report it on.
        let _ = self.stderr.write_all(report.as_bytes());
    }

    /// A line of the log about itself. It is not an entry of the log, which has every line, so it has no number.
    fn own_line(&self, message: String) -> Line {
        Line {
            entry: Arc::new(Entry {
                seq: 0,
                timestamp: self.clock.wall(),
                level: Level::Warn,
                component: OWN_COMPONENT.to_owned(),
                message,
            }),
            details: Details::default(),
            format: self.format,
        }
    }
}
