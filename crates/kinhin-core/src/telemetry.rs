//! What kinhin measures about itself: metrics, traces and log lines for other programs. Ported from `Telemetry.swift`.
//!
//! A [`Telemetry`] is how the rest of kinhin records something. It is off until someone puts a [`Sink`] behind it, and
//! then every handle records there. The [`Log`](crate::log::Log) carries it, so whoever can log can record too. What is
//! recorded never waits for anything: sending is the business of the sink.

mod catalog;
mod span;

pub use catalog::{Component, Counter, ErrorType, Gauge, Histogram, Phase, attribute};
pub use span::{OpenSpan, Span, Value};

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::SystemTime;

use crate::log::{Level, TraceContext};
use span::random_id;

/// The component of log lines about telemetry that could not be sent. They stay on this machine: sending them would
/// queue the very thing whose delivery just failed.
pub const EXPORT_COMPONENT: &str = "telemetry-export";

/// What a metric is counted by. The values come from small sets, such as the pool or the result. The id of a job or an
/// instance never does: those belong in traces and log lines.
pub type Attributes = BTreeMap<&'static str, String>;

/// One line of a gauge.
#[derive(Clone, Debug, PartialEq)]
pub struct Series {
    /// What it is about.
    pub attributes: Attributes,
    /// How much there is.
    pub value: f64,
}

/// A log line on its way to a collector.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct LogRecord {
    /// When it was logged.
    pub timestamp: SystemTime,
    /// How much it matters.
    pub level: Level,
    /// The line, with credentials masked.
    pub message: String,
    /// The component, and the instance and job it is about.
    pub attributes: Attributes,
    /// The span it belongs to.
    pub trace: Option<TraceContext>,
}

/// Where telemetry goes. No method may wait, or log.
pub trait Sink: Send + Sync {
    /// One more of `counter`.
    fn count(&self, counter: Counter, attributes: Attributes);

    /// Something took `seconds`.
    fn record(&self, histogram: Histogram, seconds: f64, attributes: Attributes);

    /// What `gauge` shows from now on. A line that is not in `series` is gone.
    fn publish(&self, gauge: Gauge, series: Vec<Series>);

    /// Whether the trace with this id is recorded.
    fn takes_trace(&self, id: [u8; 16]) -> bool;

    /// A span that ended.
    fn span(&self, span: Span);

    /// A log line.
    fn log(&self, record: LogRecord);
}

/// What is recorded besides what always is.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Options {
    /// The least that a log line has to matter; `None` when no log line is taken.
    pub log_level: Option<Level>,
    /// Whether the metrics of a job say which repository it is of.
    pub by_repository: bool,
    /// Whether they say which workflow.
    pub by_workflow: bool,
}

struct Active {
    sink: Arc<dyn Sink>,
    options: Options,
}

/// Records telemetry, or does nothing while it is off. A clone is another handle to the same.
#[derive(Clone, Default)]
pub struct Telemetry {
    /// A leaf lock, held to copy it or put another one there.
    active: Arc<Mutex<Option<Arc<Active>>>>,
}

impl Telemetry {
    /// Records to `sink` from now on. What had been there gets nothing any more.
    pub fn turn_on(&self, sink: Arc<dyn Sink>, options: Options) {
        *self.lock() = Some(Arc::new(Active { sink, options }));
    }

    /// Records nothing from now on.
    pub fn turn_off(&self) {
        *self.lock() = None;
    }

    /// Whether anything is recorded. Whoever has to work for what they record asks first.
    #[must_use]
    pub fn is_on(&self) -> bool {
        self.lock().is_some()
    }

    /// What is recorded besides what always is.
    #[must_use]
    pub fn options(&self) -> Options {
        self.active().map(|active| active.options).unwrap_or_default()
    }

    /// One more of `counter`.
    pub fn count(&self, counter: Counter, attributes: Attributes) {
        if let Some(active) = self.active() {
            active.sink.count(counter, attributes);
        }
    }

    /// One more error of kinhin itself.
    pub fn count_error(&self, error: ErrorType, component: Component) {
        let attributes = Attributes::from([
            (attribute::ERROR_TYPE, error.as_str().to_owned()),
            (attribute::COMPONENT, component.as_str().to_owned()),
        ]);
        self.count(Counter::Errors, attributes);
    }

    /// Something took `seconds`. A time that is none, as after a change of the clock, is left out.
    pub fn record(&self, histogram: Histogram, seconds: f64, attributes: Attributes) {
        if let Some(active) = self.active().filter(|_| seconds.is_finite() && seconds >= 0.0) {
            active.sink.record(histogram, seconds, attributes);
        }
    }

    /// What `gauge` shows from now on.
    pub fn publish(&self, gauge: Gauge, series: Vec<Series>) {
        if let Some(active) = self.active() {
            active.sink.publish(gauge, series);
        }
    }

    /// Begins a trace with the span `name`. `None` when it is not recorded.
    #[must_use]
    pub fn trace(&self, name: &'static str, start: SystemTime) -> Option<OpenSpan> {
        let active = self.active()?;
        let (high, low) = (random_id(), random_id());
        let mut id = [0; 16];
        let bytes = high.into_iter().chain(low);
        id.iter_mut().zip(bytes).for_each(|(to, from)| *to = from);
        let sink = Arc::clone(&active.sink);
        active
            .sink
            .takes_trace(id)
            .then(|| OpenSpan::new(sink, id, None, name, start))
    }

    /// Where a line of `component` goes besides the log file, if anywhere.
    pub(crate) fn for_log(&self, level: Level, component: &str) -> Option<Arc<dyn Sink>> {
        let active = self.active().filter(|_| component != EXPORT_COMPONENT)?;
        let least = active.options.log_level?;
        (level >= least).then(|| Arc::clone(&active.sink))
    }

    fn active(&self) -> Option<Arc<Active>> {
        self.lock().clone()
    }

    fn lock(&self) -> MutexGuard<'_, Option<Arc<Active>>> {
        self.active.lock().unwrap_or_else(PoisonError::into_inner)
    }
}
