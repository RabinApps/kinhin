//! Takes what is recorded and sends it, again and again. `OTelBackend.swift`.
//!
//! Metrics are totals, so one that is not sent is made up for by the next. Spans and log lines wait in an [`Outbox`]
//! until the collector has them.

use std::sync::{Arc, Mutex, PoisonError};
use std::time::SystemTime;

use kinhin_config::Signal;
use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_core::redact::LogRedactor;
use kinhin_core::telemetry::{Attributes, Counter, Gauge, Histogram, LogRecord, Series, Sink, Span, Value};
use kinhin_domain::Redactor;
use reqwest::Url;
use tokio::sync::Notify;
use tokio::time::{Instant, MissedTickBehavior, interval_at};
use tokio_util::sync::CancellationToken;

use super::health::{Failures, Health};
use super::metrics::Metrics;
use super::outbox::Outbox;
use super::sender::Sender;
use super::settings::Settings;
use super::{otlp, prometheus};

/// How many spans or log lines wait to be put in a message. The SDK's limit.
const MOST: usize = 2_048;
/// How many are in one message, and from how many on they are sent at once.
const BATCH: usize = 512;

/// Items that wait. The lock is a leaf, held to add one or take them all.
struct Waiting<T>(Mutex<(Vec<T>, usize)>);

impl<T> Default for Waiting<T> {
    fn default() -> Self {
        Self(Mutex::default())
    }
}

impl<T> Waiting<T> {
    /// Adds `item`, unless there are too many. Returns whether there are enough for a message.
    fn add(&self, item: T) -> bool {
        let mut waiting = self.0.lock().unwrap_or_else(PoisonError::into_inner);
        let (items, lost) = &mut *waiting;
        if items.len() < MOST {
            items.push(item);
        } else {
            *lost += 1;
        }
        items.len() >= BATCH
    }

    /// Takes all of them, and how many there was no room for.
    fn take(&self) -> (Vec<T>, usize) {
        std::mem::take(&mut *self.0.lock().unwrap_or_else(PoisonError::into_inner))
    }
}

/// What is recorded, on its way to a collector.
pub(super) struct Pipeline {
    settings: Settings,
    redactor: Arc<LogRedactor>,
    clock: Arc<dyn Clock>,
    pub(super) started: SystemTime,
    metrics: Metrics,
    spans: Waiting<Span>,
    lines: Waiting<LogRecord>,
    health: Health,
    /// There are enough spans or lines for a message.
    is_crowded: Notify,
}

/// Where the messages wait.
pub(super) struct Outboxes {
    pub(super) traces: Outbox,
    pub(super) logs: Outbox,
}

impl Pipeline {
    pub(super) fn new(settings: Settings, redactor: Arc<LogRedactor>, clock: Arc<dyn Clock>, log: Log) -> Self {
        Self {
            settings,
            started: clock.wall(),
            metrics: Metrics::default(),
            spans: Waiting::default(),
            lines: Waiting::default(),
            health: Health::new(Arc::clone(&clock), log, Arc::clone(&redactor)),
            is_crowded: Notify::new(),
            redactor,
            clock,
        }
    }

    pub(super) const fn settings(&self) -> &Settings {
        &self.settings
    }

    pub(super) fn failures(&self) -> Failures {
        self.health.read()
    }

    /// The metrics as Prometheus reads them.
    pub(super) fn page(&self) -> String {
        prometheus::text(&self.metrics.read())
    }

    /// Sends what is recorded until `end`, and then what is left.
    pub(super) async fn run(self: Arc<Self>, sender: Sender, mut outboxes: Outboxes, end: CancellationToken) {
        let interval = self.settings.interval;
        let mut turns = interval_at(Instant::now() + interval, interval);
        turns.set_missed_tick_behavior(MissedTickBehavior::Delay);
        loop {
            let has_metrics = tokio::select! {
                () = end.cancelled() => break,
                _ = turns.tick() => true,
                () = self.is_crowded.notified() => false,
            };
            self.send_all(&sender, &mut outboxes, has_metrics).await;
        }
        self.send_all(&sender, &mut outboxes, true).await;
    }

    async fn send_all(&self, sender: &Sender, outboxes: &mut Outboxes, has_metrics: bool) {
        let Outboxes { traces, logs } = outboxes;
        let resource = &self.settings.resource;
        tokio::join!(
            async {
                if let Some(url) = sender.endpoint(Signal::Metrics).filter(|_| has_metrics) {
                    self.send_metrics(sender, url).await;
                }
            },
            self.send(sender, Signal::Traces, &self.spans, traces, |spans| otlp::traces(
                resource, spans
            )),
            self.send(sender, Signal::Logs, &self.lines, logs, |lines| otlp::logs(
                resource, lines
            )),
        );
    }

    async fn send_metrics(&self, sender: &Sender, url: &Url) {
        let metrics = self.metrics.read();
        let message = otlp::metrics(&self.settings.resource, &metrics, self.started, self.clock.wall());
        if let Err(refused) = sender.send(Signal::Metrics, url, message).await {
            self.fail(&refused.problem);
        }
    }

    /// Puts the items of `waiting` into messages and sends those, up to the first that the collector does not take now.
    async fn send<T>(
        &self,
        sender: &Sender,
        signal: Signal,
        waiting: &Waiting<T>,
        outbox: &mut Outbox,
        message: impl Fn(&[T]) -> Vec<u8>,
    ) {
        let Some(url) = sender.endpoint(signal) else {
            return;
        };
        let (items, lost) = waiting.take();
        if lost > 0 {
            self.fail(&format!("{lost} of the {} were too many to keep", signal.as_str()));
        }
        for batch in items.chunks(BATCH).map(message) {
            if let Err(why) = outbox.add(batch, self.clock.wall()).await {
                self.fail(&why);
            }
        }
        loop {
            let oldest = match outbox.oldest(self.clock.wall()).await {
                Ok(Some(oldest)) => sender.send(signal, url, oldest).await,
                Ok(None) => return,
                Err(why) => {
                    self.fail(&why);
                    Ok(())
                }
            };
            if let Err(refused) = oldest {
                self.fail(&refused.problem);
                if refused.may_pass {
                    return;
                }
            }
            if let Err(why) = outbox.remove_oldest().await {
                // It would be sent again and again.
                self.fail(&why);
                return;
            }
        }
    }

    fn fail(&self, problem: &str) {
        self.metrics.count(Counter::ExportFailures, Attributes::new());
        self.health.note(problem);
    }

    /// What is recorded comes from configs, forges and jobs, which can hold anything.
    fn cleaned(&self, mut attributes: Attributes) -> Attributes {
        for value in attributes.values_mut() {
            *value = self.redactor.redact(value);
        }
        attributes
    }
}

impl Sink for Pipeline {
    fn count(&self, counter: Counter, attributes: Attributes) {
        self.metrics.count(counter, self.cleaned(attributes));
    }

    fn record(&self, histogram: Histogram, seconds: f64, attributes: Attributes) {
        self.metrics.record(histogram, seconds, self.cleaned(attributes));
    }

    fn publish(&self, gauge: Gauge, series: Vec<Series>) {
        let cleaned = series.into_iter().map(|series| Series {
            attributes: self.cleaned(series.attributes),
            ..series
        });
        self.metrics.publish(gauge, cleaned.collect());
    }

    fn takes_trace(&self, id: [u8; 16]) -> bool {
        self.settings.endpoints.contains_key(&Signal::Traces) && self.settings.sampler.takes(id)
    }

    fn span(&self, mut span: Span) {
        for value in span.attributes.values_mut() {
            if let Value::Text(text) = value {
                *text = self.redactor.redact(text);
            }
        }
        span.error = span.error.map(|error| self.redactor.redact(&error));
        if self.spans.add(span) {
            self.is_crowded.notify_one();
        }
    }

    fn log(&self, record: LogRecord) {
        if self.lines.add(record) {
            self.is_crowded.notify_one();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn what_no_longer_fits_is_only_counted() {
        let waiting = Waiting::default();
        let is_enough: Vec<_> = (0..=MOST).map(|number| waiting.add(number)).collect();
        assert_eq!(is_enough.iter().position(|is_enough| *is_enough), Some(BATCH - 1));
        let (items, lost) = waiting.take();
        assert_eq!((items.len(), lost), (MOST, 1));
        assert_eq!(waiting.take(), (Vec::new(), 0));
    }
}
