//! Adds up what was measured since telemetry started.

use std::collections::BTreeMap;
use std::sync::{Mutex, MutexGuard, PoisonError};

use kinhin_core::telemetry::{Attributes, Counter, Gauge, Histogram, Series};

/// The upper ends of the buckets of a time, in seconds. There is one more for everything longer.
pub(super) const BOUNDS: [f64; 13] = [
    0.1, 0.5, 1.0, 2.5, 5.0, 10.0, 30.0, 60.0, 120.0, 300.0, 600.0, 1_800.0, 3_600.0,
];
/// How many lines one metric can have. OpenTelemetry's limit: a config that counts by workflow can have many.
const MOST_LINES: usize = 2_000;
/// What the line has that takes everything beyond.
const OVERFLOW: &str = "otel.metric.overflow";

/// Times of one kind.
#[derive(Clone, Debug, Default, PartialEq)]
pub(super) struct Times {
    /// How many are in each bucket.
    pub(super) buckets: [u64; BOUNDS.len() + 1],
    /// All of them together.
    pub(super) sum: f64,
}

impl Times {
    pub(super) fn count(&self) -> u64 {
        self.buckets.iter().sum()
    }

    fn add(&mut self, seconds: f64) {
        let bucket = BOUNDS.iter().filter(|bound| seconds > **bound).count();
        self.buckets
            .iter_mut()
            .skip(bucket)
            .take(1)
            .for_each(|count| *count += 1);
        self.sum += seconds;
    }
}

/// Everything there is.
#[derive(Clone, Debug, Default, PartialEq)]
pub(super) struct Snapshot {
    pub(super) counters: BTreeMap<Counter, BTreeMap<Attributes, u64>>,
    pub(super) times: BTreeMap<Histogram, BTreeMap<Attributes, Times>>,
    pub(super) gauges: BTreeMap<Gauge, Vec<Series>>,
}

/// The lock is a leaf, held to change or copy the numbers.
#[derive(Default)]
pub(super) struct Metrics(Mutex<Snapshot>);

impl Metrics {
    pub(super) fn count(&self, counter: Counter, attributes: Attributes) {
        *line(self.lock().counters.entry(counter).or_default(), attributes) += 1;
    }

    pub(super) fn record(&self, histogram: Histogram, seconds: f64, attributes: Attributes) {
        line(self.lock().times.entry(histogram).or_default(), attributes).add(seconds);
    }

    pub(super) fn publish(&self, gauge: Gauge, series: Vec<Series>) {
        self.lock().gauges.insert(gauge, series);
    }

    pub(super) fn read(&self) -> Snapshot {
        self.lock().clone()
    }

    fn lock(&self) -> MutexGuard<'_, Snapshot> {
        self.0.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

fn line<T: Default>(lines: &mut BTreeMap<Attributes, T>, attributes: Attributes) -> &mut T {
    let is_full = lines.len() >= MOST_LINES && !lines.contains_key(&attributes);
    let key = if is_full {
        Attributes::from([(OVERFLOW, "true".to_owned())])
    } else {
        attributes
    };
    lines.entry(key).or_default()
}

#[cfg(test)]
mod tests {
    use kinhin_core::telemetry::attribute;

    use super::*;

    #[test]
    fn a_time_is_in_the_first_bucket_that_holds_it() {
        let mut times = Times::default();
        for seconds in [0.0, 0.1, 0.2, 3_600.0, 3_601.0] {
            times.add(seconds);
        }
        assert_eq!(times.buckets, [2, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1]);
        assert_eq!(times.count(), 5);
        assert!((times.sum - 7_201.3).abs() < 1e-9);
    }

    #[test]
    fn a_metric_does_not_grow_without_end() {
        let metrics = Metrics::default();
        let workflow = |number: usize| Attributes::from([(attribute::WORKFLOW, number.to_string())]);
        for number in 0..MOST_LINES + 5 {
            metrics.count(Counter::JobsCompleted, workflow(number));
        }
        metrics.count(Counter::JobsCompleted, workflow(0));
        let lines = metrics.read().counters.remove(&Counter::JobsCompleted).unwrap();
        assert_eq!(lines.len(), MOST_LINES + 1);
        assert_eq!(lines[&workflow(0)], 2);
        assert_eq!(lines[&Attributes::from([(OVERFLOW, "true".to_owned())])], 5);
    }
}
