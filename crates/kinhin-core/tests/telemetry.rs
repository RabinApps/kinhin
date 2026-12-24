//! What is recorded, and under which names. `TelemetryTests`, `TelemetryLogTests` in Swift.
#![cfg(test)]

use std::collections::BTreeSet;
use std::sync::Arc;
use std::time::{Duration, UNIX_EPOCH};

use kinhin_core::clock::SystemClock;
use kinhin_core::log::{Context, Level, Log, LogOptions};
use kinhin_core::redact::{LogRedactor, MASK};
use kinhin_core::telemetry::{
    Attributes, Component, Counter, EXPORT_COMPONENT, ErrorType, Gauge, Histogram, Options, Phase, Series, Telemetry,
    Value, attribute,
};
use kinhin_testkit::telemetry::Recorder;

const TELEMETRY: &str = include_str!("../../../Sources/KinhinKit/Telemetry/Telemetry.swift");
const ERRORS: &str = include_str!("../../../Sources/KinhinKit/Telemetry/TelemetryErrors.swift");
const TRACE: &str = include_str!("../../../Sources/KinhinKit/Telemetry/JobTrace.swift");
const BACKEND: &str = include_str!("../../../Sources/KinhinKit/Telemetry/OTelBackend.swift");
const LOG: &str = include_str!("../../../Sources/KinhinKit/Core/Log.swift");

/// The block of `source` that begins with `start`, up to the first line that only closes it.
fn block<'a>(source: &'a str, start: &str) -> &'a str {
    let (_, rest) = source.split_once(start).unwrap();
    let ends = ["\n    }\n", "\n}\n"].iter().filter_map(|end| rest.find(end));
    &rest[..ends.min().unwrap()]
}

/// The texts in the lines of `block` that contain `marker`. A Swift case without one is called as it is named.
fn names(block: &str, marker: &str) -> BTreeSet<String> {
    let lines = block.lines().map(str::trim).filter(|line| line.starts_with(marker));
    lines
        .flat_map(|line| match line.split('"').nth(1) {
            Some(text) => vec![text.to_owned()],
            None => line[marker.len()..]
                .split(',')
                .map(|name| name.trim().to_owned())
                .collect(),
        })
        .collect()
}

fn set(names: impl IntoIterator<Item = &'static str>) -> BTreeSet<String> {
    names.into_iter().map(str::to_owned).collect()
}

#[test]
fn every_name_is_the_one_swift_uses() {
    let cases = |source, start| names(block(source, start), "case ");
    let counters = Counter::ALL.iter().map(|it| it.as_str());
    assert_eq!(set(counters), cases(TELEMETRY, "enum Counter: "));
    let histograms = Histogram::ALL.iter().map(|it| it.as_str());
    assert_eq!(set(histograms), cases(TELEMETRY, "enum Histogram: "));
    let gauges = Gauge::ALL.iter().map(|it| it.as_str());
    assert_eq!(set(gauges), cases(TELEMETRY, "enum Gauge: "));

    let (phases, metric_names) = block(TELEMETRY, "enum Phase: ").split_once("var metricName").unwrap();
    assert_eq!(set(Phase::ALL.iter().map(|it| it.as_str())), names(phases, "case "));
    assert_eq!(
        set(Phase::ALL.iter().map(|it| it.metric_name())),
        names(metric_names, "case ")
    );

    let (types, components) = ERRORS.split_once("enum Component: ").unwrap();
    assert_eq!(
        set(Component::ALL.iter().map(|it| it.as_str())),
        names(components.split_once('}').unwrap().0, "case ")
    );
    assert_eq!(set(ErrorType::ALL.iter().map(|it| it.as_str())), names(types, "case "));
}

#[test]
fn every_attribute_is_the_one_swift_uses() {
    let own = [
        attribute::POOL,
        attribute::CONTAINER_POOL,
        attribute::IMAGE,
        attribute::FORGE,
        attribute::ACCOUNT,
        attribute::LABELS,
        attribute::STATE,
        attribute::PHASE,
        attribute::RESULT,
        attribute::WORKFLOW,
        attribute::REPOSITORY,
        attribute::ERROR_TYPE,
        attribute::COMPONENT,
        attribute::STATUS_CLASS,
        attribute::HEALING_RESULT,
        attribute::VERSION,
        attribute::HOLD_REASON,
        attribute::OUTCOME,
        attribute::CACHE,
    ];
    assert_eq!(set(own), names(block(TELEMETRY, "enum Attr {"), "static let "));
    // The others have no name of their own there.
    for (name, source) in [
        (attribute::INSTANCE, TRACE),
        (attribute::INSTANCE, LOG),
        (attribute::RUNNER, TRACE),
        (attribute::JOB_ID, TRACE),
        (attribute::JOB_ID, LOG),
        (attribute::JOB_NAME, LOG),
        (attribute::RUN_ID, TRACE),
        (attribute::RUN_ATTEMPT, TRACE),
        (attribute::TASK, TRACE),
        (attribute::SOURCE, TRACE),
        (attribute::LOG_COMPONENT, BACKEND),
    ] {
        assert!(source.contains(&format!("\"{name}\"")), "{name}");
    }
}

fn about(key: &'static str, value: &str) -> Attributes {
    Attributes::from([(key, value.to_owned())])
}

/// `testNoopHandleRecordsNothing` and the swap of the backend.
#[test]
fn nothing_is_recorded_while_it_is_off() {
    let telemetry = Telemetry::default();
    let record = |telemetry: &Telemetry| {
        telemetry.count(Counter::JobsPickedUp, about(attribute::POOL, "docker"));
        telemetry.count_error(ErrorType::InstanceLost, Component::Lifecycle);
        telemetry.record(Histogram::RunDuration, 1.5, Attributes::new());
        telemetry.record(Histogram::RunDuration, -1.0, Attributes::new());
        telemetry.record(Histogram::RunDuration, f64::NAN, Attributes::new());
        telemetry.publish(
            Gauge::QueueAge,
            vec![Series {
                attributes: Attributes::new(),
                value: 3.0,
            }],
        );
        let trace = telemetry.trace("kinhin.job", UNIX_EPOCH);
        let is_traced = trace.is_some();
        if let Some(trace) = trace {
            trace.end(UNIX_EPOCH, None);
        }
        is_traced
    };
    assert!(!telemetry.is_on());
    assert!(!record(&telemetry));
    let options = Options {
        by_workflow: true,
        ..Options::default()
    };
    // A handle from before.
    let recorder = Recorder::of(&telemetry.clone(), options);
    assert!(telemetry.is_on());
    assert_eq!(telemetry.options(), options);
    assert!(record(&telemetry));
    telemetry.turn_off();
    assert_eq!(telemetry.options(), Options::default());
    assert!(!record(&telemetry));

    let found = recorder.read();
    let mut error = about(attribute::ERROR_TYPE, "instance_lost");
    error.insert(attribute::COMPONENT, "lifecycle".to_owned());
    assert_eq!(
        found.counts,
        [
            (Counter::JobsPickedUp, about(attribute::POOL, "docker")),
            (Counter::Errors, error)
        ]
    );
    assert_eq!(found.times.len(), 1, "a time that is none is left out");
    assert_eq!((found.gauges.len(), found.spans.len()), (1, 1));
}

#[test]
fn spans_are_part_of_one_trace() {
    let telemetry = Telemetry::default();
    let recorder = Recorder::of(&telemetry, Options::default());
    let at = |seconds| UNIX_EPOCH + Duration::from_secs(seconds);
    let mut job = telemetry.trace("kinhin.job", at(10)).unwrap();
    job.set(attribute::RUN_ATTEMPT, Value::Number(2));
    job.set_known(attribute::TASK, Some("build"));
    job.set_known(attribute::WORKFLOW, None);
    job.child("run", at(20)).end(at(30), Some("step failed"));
    let context = job.context();
    job.end(at(5), None);

    let [run, job] = <[_; 2]>::try_from(recorder.read().spans).unwrap();
    assert_eq!((run.name, run.start, run.end), ("run", at(20), at(30)));
    assert_eq!(run.error.as_deref(), Some("step failed"));
    assert_eq!((run.trace_id, run.parent), (job.trace_id, Some(job.id)));
    assert_ne!(run.id, job.id);
    assert_eq!(
        (job.start, job.end),
        (at(10), at(10)),
        "a span cannot end before it begins"
    );
    assert_eq!((job.parent, job.error), (None, None));
    let attributes = [
        (attribute::TASK, "build".into()),
        (attribute::RUN_ATTEMPT, Value::Number(2)),
    ];
    assert_eq!(job.attributes, attributes.into());
    assert_eq!(context.trace_id, format!("{:032x}", u128::from_be_bytes(job.trace_id)));
    assert_eq!(context.span_id, format!("{:016x}", u64::from_be_bytes(job.id)));
}

/// `TelemetryLogTests`: `telemetry.log_level` and the level of the log file do not depend on each other.
#[test]
fn log_lines_go_there_too_without_secrets() {
    let redactor = LogRedactor::new().unwrap();
    redactor.register_secret("super-secret-registration-value");
    let options = LogOptions {
        minimum: Level::Warn,
        ..LogOptions::default()
    };
    let clock = Arc::new(SystemClock::new());
    let (log, _writer) = Log::new(options, Arc::new(redactor), clock, Box::new(std::io::sink()));
    let with_level = |log_level| Options {
        log_level,
        ..Options::default()
    };
    let recorder = Recorder::of(log.telemetry(), with_level(Some(Level::Info)));
    let trace = log.telemetry().trace("kinhin.job", UNIX_EPOCH).unwrap().context();
    let context = Arc::new(Context::new("kinhin-1-aa", Some(trace.clone())));
    context.set_job("deploy super-secret-registration-value");
    context.set_job_id("77");
    let own = log.in_context(context);
    own.debug("engine", "below both");
    own.info("engine", "token super-secret-registration-value");
    log.error(EXPORT_COMPONENT, "stays here");
    log.warn("engine", "to both");

    let kept: Vec<_> = log.recent(9).iter().map(|entry| entry.message.clone()).collect();
    assert_eq!(kept, ["stays here", "to both"]);
    let [first, second] = <[_; 2]>::try_from(recorder.read().logs).unwrap();
    assert_eq!((first.level, first.message), (Level::Info, format!("token {MASK}")));
    assert_eq!(first.trace, Some(trace));
    let expected = [
        (attribute::LOG_COMPONENT, "engine".to_owned()),
        (attribute::INSTANCE, "kinhin-1-aa".to_owned()),
        (attribute::JOB_NAME, format!("deploy {MASK}")),
        (attribute::JOB_ID, "77".to_owned()),
    ];
    assert_eq!(first.attributes, expected.into());
    assert_eq!((second.message.as_str(), second.trace), ("to both", None));
    assert_eq!(second.attributes, about(attribute::LOG_COMPONENT, "engine"));

    let recorder = Recorder::of(log.telemetry(), with_level(None));
    log.error("engine", "no lines asked for");
    assert!(recorder.read().logs.is_empty());
}
