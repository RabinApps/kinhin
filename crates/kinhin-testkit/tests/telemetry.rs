//! The recorder of telemetry.
#![cfg(test)]

use std::sync::Arc;
use std::time::UNIX_EPOCH;

use kinhin_core::telemetry::{Attributes, Counter, Gauge, Histogram, Options, Series, Telemetry};
use kinhin_testkit::telemetry::Recorder;

#[test]
fn everything_can_be_read_again() {
    let telemetry = Telemetry::default();
    let recorder = Recorder::of(&telemetry, Options::default());
    let about = |value: &str| Attributes::from([("a", value.to_owned())]);
    telemetry.count(Counter::Errors, about("1"));
    telemetry.record(Histogram::RunDuration, 2.0, about("2"));
    let series = |value| {
        vec![Series {
            attributes: Attributes::new(),
            value,
        }]
    };
    telemetry.publish(Gauge::QueueAge, series(1.0));
    telemetry.publish(Gauge::QueueAge, series(2.0));
    telemetry.trace("job", UNIX_EPOCH).unwrap().end(UNIX_EPOCH, None);

    let found = recorder.read();
    assert_eq!(found.counted(Counter::Errors), [about("1")]);
    assert!(found.counted(Counter::JobsCompleted).is_empty());
    assert_eq!(found.timed(Histogram::RunDuration), [(2.0, about("2"))]);
    assert_eq!(found.shown(Gauge::QueueAge), Some(series(2.0)));
    assert_eq!(found.shown(Gauge::Workers), None);
    assert_eq!(found.spans_named("job").len(), 1);

    telemetry.turn_on(Arc::new(Recorder::without_traces()), Options::default());
    assert!(telemetry.trace("job", UNIX_EPOCH).is_none());
}
