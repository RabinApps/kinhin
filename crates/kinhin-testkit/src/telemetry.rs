//! Telemetry that a test can read.

use std::sync::{Arc, Mutex, PoisonError};

use kinhin_core::telemetry::{
    Attributes, Counter, Gauge, Histogram, LogRecord, Options, Series, Sink, Span, Telemetry,
};

/// Everything that was recorded, in its order.
#[derive(Clone, Debug, Default)]
pub struct Recorded {
    /// The counters.
    pub counts: Vec<(Counter, Attributes)>,
    /// The times.
    pub times: Vec<(Histogram, f64, Attributes)>,
    /// The gauges.
    pub gauges: Vec<(Gauge, Vec<Series>)>,
    /// The spans that ended.
    pub spans: Vec<Span>,
    /// The log lines.
    pub logs: Vec<LogRecord>,
}

impl Recorded {
    /// The attributes of each time `counter` was counted.
    #[must_use]
    pub fn counted(&self, counter: Counter) -> Vec<Attributes> {
        let own = self.counts.iter().filter(|(name, _)| *name == counter);
        own.map(|(_, attributes)| attributes.clone()).collect()
    }

    /// Each time that was recorded for `histogram`.
    #[must_use]
    pub fn timed(&self, histogram: Histogram) -> Vec<(f64, Attributes)> {
        let own = self.times.iter().filter(|(name, ..)| *name == histogram);
        own.map(|(_, seconds, attributes)| (*seconds, attributes.clone()))
            .collect()
    }

    /// What `gauge` showed last; `None` when it never was published.
    #[must_use]
    pub fn shown(&self, gauge: Gauge) -> Option<Vec<Series>> {
        let mut own = self.gauges.iter().rev().filter(|(name, _)| *name == gauge);
        own.next().map(|(_, series)| series.clone())
    }

    /// The spans with this name.
    #[must_use]
    pub fn spans_named(&self, name: &str) -> Vec<Span> {
        self.spans.iter().filter(|span| span.name == name).cloned().collect()
    }
}

/// Keeps what is recorded.
#[derive(Default)]
pub struct Recorder {
    recorded: Mutex<Recorded>,
    drops_traces: bool,
}

impl Recorder {
    /// One that gets everything `telemetry` records.
    #[must_use]
    pub fn of(telemetry: &Telemetry, options: Options) -> Arc<Self> {
        let recorder = Arc::new(Self::default());
        telemetry.turn_on(recorder.clone(), options);
        recorder
    }

    /// One that takes no trace.
    #[must_use]
    pub fn without_traces() -> Self {
        Self {
            drops_traces: true,
            ..Self::default()
        }
    }

    /// What was recorded so far.
    #[must_use]
    pub fn read(&self) -> Recorded {
        self.change(|recorded| recorded.clone())
    }

    fn change<T>(&self, change: impl FnOnce(&mut Recorded) -> T) -> T {
        change(&mut self.recorded.lock().unwrap_or_else(PoisonError::into_inner))
    }
}

impl Sink for Recorder {
    fn count(&self, counter: Counter, attributes: Attributes) {
        self.change(|recorded| recorded.counts.push((counter, attributes)));
    }

    fn record(&self, histogram: Histogram, seconds: f64, attributes: Attributes) {
        self.change(|recorded| recorded.times.push((histogram, seconds, attributes)));
    }

    fn publish(&self, gauge: Gauge, series: Vec<Series>) {
        self.change(|recorded| recorded.gauges.push((gauge, series)));
    }

    fn takes_trace(&self, _id: [u8; 16]) -> bool {
        !self.drops_traces
    }

    fn span(&self, span: Span) {
        self.change(|recorded| recorded.spans.push(span));
    }

    fn log(&self, record: LogRecord) {
        self.change(|recorded| recorded.logs.push(record));
    }
}
