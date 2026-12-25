//! The log of a process. Ported from `Log.swift`.
//!
//! A [`Log`] is a value that is passed on; there is no global one. Logging a line cleans and masks it, keeps it in memory
//! for the RPC and queues it. It never waits for the disk or for standard error and needs no async runtime. One
//! [`LogWriter`] takes the lines from the queue and writes them out. Whoever creates the log owns the writer:
//!
//! ```
//! use std::{io, sync::Arc, thread};
//!
//! use kinhin_core::clock::SystemClock;
//! use kinhin_core::log::{Log, LogOptions};
//! use kinhin_core::redact::LogRedactor;
//!
//! let redactor = Arc::new(LogRedactor::new()?);
//! let clock = Arc::new(SystemClock::new());
//! let (log, writer) = Log::new(LogOptions::default(), redactor, clock, Box::new(io::stderr()));
//! let writing = thread::spawn(|| writer.run());
//! log.info("engine", "started");
//! log.close();
//! assert!(writing.join().is_ok());
//! # Ok::<(), regex::Error>(())
//! ```
//!
//! **When the queue is full** because the disk or the terminal cannot keep up, a new line is not written. It is still in
//! memory, [`Log::lost_lines`] counts it, and the writer notes in the log how many lines are missing once it has caught
//! up. Waiting instead would let a slow disk stop the fleet.

mod context;
mod entry;
mod rotating_file;
mod writer;
mod zone;

pub use context::{Context, TraceContext};
pub use entry::{Entry, Format, Level};
pub use rotating_file::RotatingLogFile;
pub use writer::LogWriter;
pub use zone::Zone;

use std::collections::VecDeque;
use std::io::Write;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc::{SyncSender, sync_channel};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

use kinhin_domain::{InstanceNaming, Redactor};

use crate::clock::Clock;
use crate::redact::LogRedactor;
use crate::telemetry::{LogRecord, Telemetry};
use crate::terminal::sanitize;
use entry::{Details, Line};
use writer::Sinks;

/// How a log behaves.
#[derive(Clone, Debug)]
pub struct LogOptions {
    /// The least that is logged. Anything below it is dropped at once.
    pub minimum: Level,
    /// What a line looks like, until [`Log::set_format`] changes it.
    pub format: Format,
    /// Whether lines also go to standard error. A failure of the log file goes there in any case.
    pub echo: bool,
    /// The time zone of plain text lines.
    pub zone: Zone,
    /// Tells which components are instances.
    pub naming: InstanceNaming,
    /// How many of the newest entries stay in memory, at least one.
    pub remembered: usize,
    /// How many lines may wait to be written, at least one.
    pub queued: usize,
}

impl Default for LogOptions {
    fn default() -> Self {
        Self {
            minimum: Level::Info,
            format: Format::Text,
            echo: true,
            zone: Zone::system(),
            naming: InstanceNaming::default(),
            remembered: 5_000,
            queued: 4_096,
        }
    }
}

/// The log of a process. A clone is another handle to the same log.
#[derive(Clone)]
pub struct Log {
    shared: Arc<Shared>,
    context: Option<Arc<Context>>,
    listener: Option<Arc<Listener>>,
}

/// Is told the message of each line that is kept, cleaned and masked. It must not log itself, nor wait.
pub type Listener = dyn Fn(&str) + Send + Sync;

struct Shared {
    minimum: Level,
    naming: InstanceNaming,
    redactor: Arc<LogRedactor>,
    clock: Arc<dyn Clock>,
    remembered: usize,
    telemetry: Telemetry,
    /// How many lines the writer did not get.
    lost: Arc<AtomicU64>,
    /// A leaf lock, held only to number an entry, keep it and queue it. So entries have the same order in memory, in the
    /// file and by number.
    state: Mutex<State>,
}

struct State {
    last_seq: u64,
    entries: VecDeque<Arc<Entry>>,
    format: Format,
    /// `None` once the log is closed.
    queue: Option<SyncSender<Line>>,
}

impl Log {
    /// A log that masks with `redactor`, and the writer to run for it. `stderr` is standard error.
    pub fn new(
        options: LogOptions,
        redactor: Arc<LogRedactor>,
        clock: Arc<dyn Clock>,
        stderr: Box<dyn Write + Send>,
    ) -> (Self, LogWriter) {
        let queued = options.queued.max(1);
        let (sender, receiver) = sync_channel(queued);
        let lost = Arc::new(AtomicU64::new(0));
        let writer = LogWriter {
            queue: receiver,
            batch: queued,
            lost: Arc::clone(&lost),
            reported_lost: 0,
            sinks: Sinks {
                stderr,
                echo: options.echo,
                stderr_failed: false,
                file: None,
                file_failed: false,
                zone: options.zone,
                clock: Arc::clone(&clock),
                format: options.format,
            },
        };
        let shared = Shared {
            minimum: options.minimum,
            naming: options.naming,
            redactor,
            clock,
            remembered: options.remembered.max(1),
            telemetry: Telemetry::default(),
            lost,
            state: Mutex::new(State {
                last_seq: 0,
                entries: VecDeque::new(),
                format: options.format,
                queue: Some(sender),
            }),
        };
        let log = Self {
            shared: Arc::new(shared),
            context: None,
            listener: None,
        };
        (log, writer)
    }

    /// The same log for work on one instance: its JSON lines name what `context` holds when they are logged.
    #[must_use]
    pub fn in_context(&self, context: Arc<Context>) -> Self {
        Self {
            context: Some(context),
            ..self.clone()
        }
    }

    /// The same log for work that somebody watches: `listener` is told what is logged by way of this handle.
    #[must_use]
    pub fn with_listener(&self, listener: Arc<Listener>) -> Self {
        Self {
            listener: Some(listener),
            ..self.clone()
        }
    }

    /// Logs a detail for finding a bug.
    pub fn debug(&self, component: &str, message: &str) {
        self.log(Level::Debug, component, message);
    }

    /// Logs what kinhin does.
    pub fn info(&self, component: &str, message: &str) {
        self.log(Level::Info, component, message);
    }

    /// Logs something that may need a look.
    pub fn warn(&self, component: &str, message: &str) {
        self.log(Level::Warn, component, message);
    }

    /// Logs something that failed.
    pub fn error(&self, component: &str, message: &str) {
        self.log(Level::Error, component, message);
    }

    /// Logs `message` about `component`, a part of kinhin or an instance.
    pub fn log(&self, level: Level, component: &str, message: &str) {
        let shared = &self.shared;
        let is_kept = level >= shared.minimum;
        // It has a level of its own.
        let collector = shared.telemetry.for_log(level, component);
        if !is_kept && collector.is_none() {
            return;
        }
        // A job or a forge can put escape sequences in a message. They go before the redactor runs, so a token that one of
        // them split is whole again when it is matched.
        let message = shared.redactor.redact(&sanitize(message));
        let details = Details::new(component, self.context.as_deref(), &shared.naming, &shared.redactor);
        let timestamp = shared.clock.wall();
        if let Some(collector) = collector {
            collector.log(LogRecord {
                timestamp,
                level,
                message: message.clone(),
                attributes: details.attributes(component),
                trace: details.trace.clone(),
            });
        }
        if !is_kept {
            return;
        }
        if let Some(listener) = &self.listener {
            listener(&message);
        }

        let mut state = shared.state();
        state.last_seq += 1;
        let entry = Arc::new(Entry {
            seq: state.last_seq,
            timestamp,
            level,
            component: component.to_owned(),
            message,
        });
        if state.entries.len() >= shared.remembered {
            state.entries.pop_front();
        }
        state.entries.push_back(Arc::clone(&entry));
        let line = Line {
            entry,
            details,
            format: state.format,
        };
        let queued = state.queue.as_ref().is_some_and(|queue| queue.try_send(line).is_ok());
        if !queued {
            shared.lost.fetch_add(1, Ordering::Relaxed);
        }
    }

    /// The newest entries, at most `limit`, oldest first.
    #[must_use]
    pub fn recent(&self, limit: usize) -> Vec<Arc<Entry>> {
        let state = self.shared.state();
        let older = state.entries.len().saturating_sub(limit);
        state.entries.iter().skip(older).cloned().collect()
    }

    /// Records what kinhin measures about itself. It is off until someone turns it on. Lines go there too, if asked for.
    #[must_use]
    pub fn telemetry(&self) -> &Telemetry {
        &self.shared.telemetry
    }

    /// Writes the lines from now on as `format`.
    pub fn set_format(&self, format: Format) {
        self.shared.state().format = format;
    }

    /// How many lines were not written because the queue was full or the writer was gone.
    #[must_use]
    pub fn lost_lines(&self) -> u64 {
        self.shared.lost.load(Ordering::Relaxed)
    }

    /// Ends the writing, for every handle to this log: [`LogWriter::run`] writes what was accepted and returns. This does
    /// not wait for it. A line logged later is only kept in memory and counts as lost.
    pub fn close(&self) {
        self.shared.state().queue = None;
    }
}

impl Shared {
    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }
}
