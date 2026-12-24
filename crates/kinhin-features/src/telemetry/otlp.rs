//! The messages of the OpenTelemetry protocol: `opentelemetry/proto/collector/*/v1/*_service.proto` and what they are
//! made of. The numbers of the fields never change.

mod wire;

use std::collections::BTreeMap;
use std::time::{SystemTime, UNIX_EPOCH};

use kinhin_core::log::Level;
use kinhin_core::telemetry::{Attributes, LogRecord, Series, Span, Value};
use wire::Message;

use super::metrics::{BOUNDS, Snapshot, Times};

/// The values are totals since the start.
const CUMULATIVE: u64 = 2;
/// The span is work inside of kinhin.
const INTERNAL: u64 = 1;
const FAILED: u64 = 2;

/// `ExportMetricsServiceRequest`: everything that was measured from `start` to `now`.
pub(super) fn metrics(
    resource: &BTreeMap<String, String>,
    of: &Snapshot,
    start: SystemTime,
    now: SystemTime,
) -> Vec<u8> {
    let (start, now) = (nanoseconds(start), nanoseconds(now));
    let point = |attributes: &Attributes, field| {
        let point = Message::default().fixed(2, start).fixed(3, now);
        point.messages(field, attributes.iter().map(|(key, value)| text_attribute(key, value)))
    };
    let metric = |name: &str| Message::default().text(1, name);
    let gauges = of.gauges.iter().filter(|(_, series)| !series.is_empty());
    let gauges = gauges.map(|(gauge, series)| {
        let points = series
            .iter()
            .map(|Series { attributes, value }| point(attributes, 7).double(4, *value));
        metric(gauge.as_str()).message(5, &Message::default().messages(1, points))
    });
    let counters = of.counters.iter().map(|(counter, lines)| {
        let points = lines
            .iter()
            .map(|(attributes, count)| point(attributes, 7).fixed(6, *count));
        let sum = Message::default()
            .messages(1, points)
            .number(2, CUMULATIVE)
            .number(3, 1);
        metric(counter.as_str()).message(7, &sum)
    });
    let histograms = of.times.iter().map(|(histogram, lines)| {
        let points = lines.iter().map(|(attributes, times): (_, &Times)| {
            point(attributes, 9)
                .fixed(4, times.count())
                .double(5, times.sum)
                .packed(6, times.buckets)
                .packed(7, BOUNDS.map(f64::to_bits))
        });
        let histogram_data = Message::default().messages(1, points).number(2, CUMULATIVE);
        metric(histogram.as_str()).message(9, &histogram_data)
    });
    request(resource, gauges.chain(counters).chain(histograms))
}

/// `ExportTraceServiceRequest`.
pub(super) fn traces(resource: &BTreeMap<String, String>, spans: &[Span]) -> Vec<u8> {
    request(resource, spans.iter().map(span))
}

/// `ExportLogsServiceRequest`.
pub(super) fn logs(resource: &BTreeMap<String, String>, records: &[LogRecord]) -> Vec<u8> {
    request(resource, records.iter().map(log))
}

/// `items` from kinhin, which runs as `resource`. The three requests differ only in what the items are.
fn request(resource: &BTreeMap<String, String>, items: impl Iterator<Item = Message>) -> Vec<u8> {
    let attributes = resource.iter().map(|(key, value)| text_attribute(key, value));
    let resource = Message::default().messages(1, attributes);
    let scope = Message::default().text(1, "kinhin");
    let of_scope = Message::default().message(1, &scope).messages(2, items);
    let of_resource = Message::default().message(1, &resource).message(2, &of_scope);
    Message::default().message(1, &of_resource).into_bytes()
}

fn span(span: &Span) -> Message {
    let attributes = span.attributes.iter().map(|(key, value)| match value {
        Value::Text(text) => text_attribute(key, text),
        Value::Number(number) => attribute(key, &Message::default().number(3, number.cast_unsigned())),
    });
    let parent = span.parent.as_ref().map(<[u8; 8]>::as_slice).unwrap_or_default();
    let message = Message::default()
        .bytes(1, &span.trace_id)
        .bytes(2, &span.id)
        .bytes(4, parent)
        .text(5, span.name)
        .number(6, INTERNAL)
        .fixed(7, nanoseconds(span.start))
        .fixed(8, nanoseconds(span.end))
        .messages(9, attributes);
    let failure = span.error.iter();
    message.messages(
        15,
        failure.map(|error| Message::default().text(2, error).number(3, FAILED)),
    )
}

fn log(record: &LogRecord) -> Message {
    let time = nanoseconds(record.timestamp);
    let (severity, name) = match record.level {
        Level::Debug => (5, "DEBUG"),
        Level::Info => (9, "INFO"),
        Level::Warn => (13, "WARN"),
        Level::Error => (17, "ERROR"),
    };
    let attributes = record.attributes.iter().map(|(key, value)| text_attribute(key, value));
    let message = Message::default()
        .fixed(1, time)
        .number(2, severity)
        .text(3, name)
        .message(5, &Message::default().text(1, &record.message))
        .messages(6, attributes);
    let ids = record.trace.iter();
    ids.fold(message, |message, trace| {
        message
            .bytes(9, &from_hexadecimal(&trace.trace_id))
            .bytes(10, &from_hexadecimal(&trace.span_id))
    })
    .fixed(11, time)
}

fn text_attribute(key: &str, value: &str) -> Message {
    attribute(key, &Message::default().text(1, value))
}

fn attribute(key: &str, value: &Message) -> Message {
    Message::default().text(1, key).message(2, value)
}

fn nanoseconds(time: SystemTime) -> u64 {
    let since = time.duration_since(UNIX_EPOCH).unwrap_or_default();
    u64::try_from(since.as_nanos()).unwrap_or(u64::MAX)
}

/// The id that `text` has, two digits for each byte.
fn from_hexadecimal(text: &str) -> Vec<u8> {
    let digits: Vec<_> = text.chars().filter_map(|digit| digit.to_digit(16)).collect();
    let pairs = digits
        .chunks_exact(2)
        .map(|pair| pair.iter().fold(0, |byte, digit| byte << 4 | digit));
    pairs.filter_map(|byte| u8::try_from(byte).ok()).collect()
}

#[cfg(test)]
mod tests;
