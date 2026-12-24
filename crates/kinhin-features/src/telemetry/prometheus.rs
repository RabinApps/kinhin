//! The metrics in the text format of Prometheus (0.0.4). `PrometheusText.swift`.

pub(super) mod listener;

use std::fmt::Write;

use kinhin_core::telemetry::Attributes;

use super::metrics::{BOUNDS, Snapshot, Times};

/// Every metric. The names have underscores where OpenTelemetry has points.
pub(super) fn text(of: &Snapshot) -> String {
    let mut text = Text::default();
    for (counter, lines) in &of.counters {
        let name = text.begin(counter.as_str(), "counter");
        for (attributes, count) in lines {
            text.line(&name, attributes, None, &count.to_string());
        }
    }
    for (gauge, series) in &of.gauges {
        let name = text.begin(gauge.as_str(), "gauge");
        for one in series {
            text.line(&name, &one.attributes, None, &one.value.to_string());
        }
    }
    for (histogram, lines) in &of.times {
        let name = text.begin(histogram.as_str(), "histogram");
        for (attributes, times) in lines {
            text.times(&name, attributes, times);
        }
    }
    text.0
}

#[derive(Default)]
struct Text(String);

impl Text {
    /// Returns the name in this format.
    fn begin(&mut self, name: &str, kind: &str) -> String {
        let name = safe(name);
        self.write(format_args!("# TYPE {name} {kind}\n"));
        name
    }

    /// The bucket `le` holds everything up to it, so also what is in the buckets before.
    fn times(&mut self, name: &str, attributes: &Attributes, times: &Times) {
        let bucket = format!("{name}_bucket");
        let mut total = 0;
        let bounds = BOUNDS.iter().map(f64::to_string).chain(["+Inf".to_owned()]);
        for (count, bound) in times.buckets.iter().zip(bounds) {
            total += count;
            self.line(&bucket, attributes, Some(&bound), &total.to_string());
        }
        self.line(&format!("{name}_sum"), attributes, None, &times.sum.to_string());
        self.line(&format!("{name}_count"), attributes, None, &total.to_string());
    }

    fn line(&mut self, name: &str, attributes: &Attributes, bound: Option<&str>, value: &str) {
        let labels = attributes.iter().map(|(key, value)| (safe(key), value.as_str()));
        let labels = labels.chain(bound.map(|bound| ("le".to_owned(), bound)));
        let labels: Vec<_> = labels
            .map(|(key, value)| format!("{key}=\"{}\"", escaped(value)))
            .collect();
        if labels.is_empty() {
            self.write(format_args!("{name} {value}\n"));
        } else {
            self.write(format_args!("{name}{{{}}} {value}\n", labels.join(",")));
        }
    }

    fn write(&mut self, line: std::fmt::Arguments<'_>) {
        // A text takes everything.
        let _ = self.0.write_fmt(line);
    }
}

fn safe(name: &str) -> String {
    let is_safe = |c: char| c.is_ascii_alphanumeric() || c == '_';
    name.chars().map(|c| if is_safe(c) { c } else { '_' }).collect()
}

fn escaped(value: &str) -> String {
    value.replace('\\', "\\\\").replace('\n', "\\n").replace('"', "\\\"")
}

#[cfg(test)]
mod tests {
    use kinhin_core::telemetry::{Counter, Gauge, Histogram, Series, attribute};

    use super::super::metrics::Metrics;
    use super::*;

    /// `PrometheusTextTests`
    #[test]
    fn metrics_are_written_as_prometheus_reads_them() {
        let metrics = Metrics::default();
        let image = |name: &str| Attributes::from([(attribute::IMAGE, name.to_owned())]);
        metrics.count(Counter::ImageBakes, image("a\\b\"c\nd"));
        metrics.record(Histogram::ImageBakeDuration, 0.25, image("x"));
        metrics.record(Histogram::ImageBakeDuration, 4_000.0, image("x"));
        let series = |value| Series {
            attributes: Attributes::new(),
            value,
        };
        metrics.publish(Gauge::QueueAge, vec![series(1.5)]);
        let written = text(&metrics.read());
        let start = "# TYPE kinhin_image_bakes counter\nkinhin_image_bakes{kinhin_image=\"a\\\\b\\\"c\\nd\"} 1\n\
                     # TYPE kinhin_queue_age gauge\nkinhin_queue_age 1.5\n\
                     # TYPE kinhin_image_bake_duration histogram\n\
                     kinhin_image_bake_duration_bucket{kinhin_image=\"x\",le=\"0.1\"} 0\n\
                     kinhin_image_bake_duration_bucket{kinhin_image=\"x\",le=\"0.5\"} 1\n\
                     kinhin_image_bake_duration_bucket{kinhin_image=\"x\",le=\"1\"} 1\n";
        assert!(written.starts_with(start), "{written}");
        let end = "kinhin_image_bake_duration_bucket{kinhin_image=\"x\",le=\"3600\"} 1\n\
                   kinhin_image_bake_duration_bucket{kinhin_image=\"x\",le=\"+Inf\"} 2\n\
                   kinhin_image_bake_duration_sum{kinhin_image=\"x\"} 4000.25\n\
                   kinhin_image_bake_duration_count{kinhin_image=\"x\"} 2\n";
        assert!(written.ends_with(end), "{written}");
    }
}
