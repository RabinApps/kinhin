//! The messages, read again by a reader that only knows the format. The numbers of the fields are those of
//! <https://github.com/open-telemetry/opentelemetry-proto>.

use std::time::Duration;

use kinhin_core::log::TraceContext;
use kinhin_core::telemetry::{Counter, Gauge, Histogram, attribute};

use super::super::metrics::Metrics;
use super::*;

/// The value of a field.
#[derive(Clone, Debug, PartialEq)]
enum Read {
    Number(u64),
    Bytes(Vec<u8>),
}

fn varint(bytes: &mut &[u8]) -> u64 {
    let length = bytes.iter().position(|byte| byte & 0x80 == 0).unwrap() + 1;
    let (own, rest) = bytes.split_at(length);
    *bytes = rest;
    own.iter()
        .rev()
        .fold(0, |value, byte| value << 7 | u64::from(byte & 0x7F))
}

/// The fields of a message, in their order.
fn fields(mut bytes: &[u8]) -> Vec<(u64, Read)> {
    let mut fields = Vec::new();
    while !bytes.is_empty() {
        let tag = varint(&mut bytes);
        let value = match tag & 7 {
            0 => Read::Number(varint(&mut bytes)),
            1 => {
                let (own, rest) = bytes.split_at(8);
                bytes = rest;
                Read::Number(u64::from_le_bytes(own.try_into().unwrap()))
            }
            _ => {
                let length = varint(&mut bytes);
                let (own, rest) = bytes.split_at(usize::try_from(length).unwrap());
                bytes = rest;
                Read::Bytes(own.to_vec())
            }
        };
        fields.push((tag >> 3, value));
    }
    fields
}

/// Every value at the end of `path`, which says which field to take in each message.
fn all(message: &[u8], path: &[u64]) -> Vec<Read> {
    let (first, rest) = path.split_first().unwrap();
    let own = fields(message).into_iter().filter(|(field, _)| field == first);
    let own = own.map(|(_, value)| value);
    own.flat_map(|value| match &value {
        Read::Bytes(inner) if !rest.is_empty() => all(inner, rest),
        _ => vec![value],
    })
    .collect()
}

fn text(value: &str) -> Read {
    Read::Bytes(value.as_bytes().to_vec())
}

fn at(seconds: u64) -> SystemTime {
    UNIX_EPOCH + Duration::from_secs(seconds)
}

fn resource() -> BTreeMap<String, String> {
    [("service.name".to_owned(), "kinhin".to_owned())].into()
}

#[test]
fn metrics_are_totals_since_the_start() {
    let metrics = Metrics::default();
    let pool = || Attributes::from([(attribute::POOL, "docker".to_owned())]);
    metrics.count(Counter::JobsPickedUp, pool());
    metrics.count(Counter::JobsPickedUp, pool());
    metrics.record(Histogram::RunDuration, 7.0, pool());
    metrics.publish(
        Gauge::QueueAge,
        vec![Series {
            attributes: pool(),
            value: 1.5,
        }],
    );
    metrics.publish(Gauge::QueueDepth, Vec::new());
    let message = super::metrics(&resource(), &metrics.read(), at(1), at(2));

    let metric = |path: &[u64]| all(&message, &[&[1, 2, 2], path].concat());
    assert_eq!(all(&message, &[1, 1, 1, 1]), [text("service.name")]);
    assert_eq!(all(&message, &[1, 1, 1, 2, 1]), [text("kinhin")]);
    assert_eq!(all(&message, &[1, 2, 1, 1]), [text("kinhin")]);
    // A gauge without a line is not there.
    let names = [
        Gauge::QueueAge.as_str(),
        Counter::JobsPickedUp.as_str(),
        Histogram::RunDuration.as_str(),
    ];
    assert_eq!(metric(&[1]), names.map(text));
    let (start, now) = (Read::Number(1_000_000_000), Read::Number(2_000_000_000));
    for (kind, attributes) in [(5, 7), (7, 7), (9, 9)] {
        assert_eq!(metric(&[kind, 1, 2]), std::slice::from_ref(&start));
        assert_eq!(metric(&[kind, 1, 3]), std::slice::from_ref(&now));
        assert_eq!(metric(&[kind, 1, attributes, 1]), [text(attribute::POOL)]);
        assert_eq!(metric(&[kind, 1, attributes, 2, 1]), [text("docker")]);
    }
    assert_eq!(metric(&[5, 1, 4]), [Read::Number(1.5_f64.to_bits())]);
    assert_eq!(metric(&[7, 1, 6]), [Read::Number(2)]);
    assert_eq!(
        [metric(&[7, 2]), metric(&[7, 3])],
        [[Read::Number(2)], [Read::Number(1)]]
    );
    assert_eq!(metric(&[9, 2]), [Read::Number(2)]);
    assert_eq!(metric(&[9, 1, 4]), [Read::Number(1)]);
    assert_eq!(metric(&[9, 1, 5]), [Read::Number(7.0_f64.to_bits())]);
    let numbers = |numbers: Vec<u64>| [Read::Bytes(numbers.into_iter().flat_map(u64::to_le_bytes).collect())];
    assert_eq!(
        metric(&[9, 1, 6]),
        numbers(vec![0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0])
    );
    assert_eq!(
        metric(&[9, 1, 7]),
        numbers(BOUNDS.iter().map(|it| it.to_bits()).collect())
    );
}

#[test]
fn a_span_has_its_place_in_the_trace() {
    let run = Span {
        trace_id: [1; 16],
        id: [2; 8],
        parent: Some([3; 8]),
        name: "run",
        start: at(1),
        end: at(2),
        attributes: [
            (attribute::RUN_ATTEMPT, Value::Number(2)),
            (attribute::TASK, "build".into()),
        ]
        .into(),
        error: Some("it failed".to_owned()),
    };
    let root = Span {
        parent: None,
        error: None,
        ..run.clone()
    };
    let message = traces(&resource(), &[run, root]);
    let span = |path: &[u64]| all(&message, &[&[1, 2, 2], path].concat())[0].clone();
    assert_eq!(span(&[1]), Read::Bytes(vec![1; 16]));
    assert_eq!(span(&[2]), Read::Bytes(vec![2; 8]));
    let parents = all(&message, &[1, 2, 2, 4]);
    assert_eq!(parents, [Read::Bytes(vec![3; 8]), Read::Bytes(Vec::new())]);
    assert_eq!((span(&[5]), span(&[6])), (text("run"), Read::Number(1)));
    assert_eq!(span(&[7]), Read::Number(1_000_000_000));
    assert_eq!(span(&[8]), Read::Number(2_000_000_000));
    let keys = [text(attribute::TASK), text(attribute::RUN_ATTEMPT)];
    assert_eq!(all(&message, &[1, 2, 2, 9, 1])[..2], keys);
    assert_eq!((span(&[9, 2, 1]), span(&[9, 2, 3])), (text("build"), Read::Number(2)));
    assert_eq!(all(&message, &[1, 2, 2, 15, 2]), [text("it failed")]);
    assert_eq!(all(&message, &[1, 2, 2, 15, 3]), [Read::Number(2)]);
}

#[test]
fn a_log_line_names_its_span() {
    let record = |level, trace| LogRecord {
        timestamp: at(1),
        level,
        message: "it started".to_owned(),
        attributes: [(attribute::LOG_COMPONENT, "engine".to_owned())].into(),
        trace,
    };
    let trace = TraceContext {
        trace_id: "0a".repeat(16),
        span_id: "ff".repeat(8),
    };
    let records = [
        record(Level::Debug, None),
        record(Level::Info, Some(trace)),
        record(Level::Warn, None),
        record(Level::Error, None),
    ];
    let message = logs(&resource(), &records);
    let line = |path: &[u64]| all(&message, &[&[1, 2, 2], path].concat());
    assert_eq!(line(&[1]), vec![Read::Number(1_000_000_000); 4]);
    assert_eq!(line(&[11]), line(&[1]));
    assert_eq!(line(&[2]), [5, 9, 13, 17].map(Read::Number));
    assert_eq!(line(&[3]), ["DEBUG", "INFO", "WARN", "ERROR"].map(text));
    assert_eq!(line(&[5, 1]), vec![text("it started"); 4]);
    assert_eq!(line(&[6, 2, 1]), vec![text("engine"); 4]);
    assert_eq!(line(&[9]), [Read::Bytes(vec![0x0A; 16])]);
    assert_eq!(line(&[10]), [Read::Bytes(vec![0xFF; 8])]);
}
