//! One line of the log and the two ways to write it.

use std::sync::Arc;
use std::time::SystemTime;

use kinhin_domain::{InstanceNaming, Redactor};
use serde_json::Value;

use super::context::{Context, TraceContext};
use super::zone::{Zone, iso8601};
use crate::redact::LogRedactor;
use crate::telemetry::{Attributes, attribute};

/// How much a line matters.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Level {
    /// Details for finding a bug.
    Debug,
    /// What kinhin does.
    Info,
    /// Something that may need a look.
    Warn,
    /// Something that failed.
    Error,
}

impl Level {
    /// The word in the log and in the RPC.
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Debug => "debug",
            Self::Info => "info",
            Self::Warn => "warn",
            Self::Error => "error",
        }
    }
}

/// What a line looks like in the file and on standard error.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Format {
    /// `yyyy-MM-dd HH:mm:ss [level] [component] message`, in local time.
    #[default]
    Text,
    /// A JSON object with its keys sorted: `ts` in UTC, `level`, `component` and `message`, and `vm`, `job`, `job_id`,
    /// `trace_id` and `span_id` when known.
    Json,
}

/// One line of the log.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Entry {
    /// Counts up from 1 in each process, without gaps: who has seen entry N only needs the entries after it.
    pub seq: u64,
    /// When it was logged.
    pub timestamp: SystemTime,
    /// How much it matters.
    pub level: Level,
    /// The part of kinhin it comes from, or the instance it is about.
    pub component: String,
    /// What happened, with credentials masked and nothing in it that drives a terminal.
    pub message: String,
}

/// An entry on its way to the writer, with all it takes to write it.
pub(super) struct Line {
    pub(super) entry: Arc<Entry>,
    pub(super) details: Details,
    pub(super) format: Format,
}

impl Line {
    /// The line as it is written, with its line break.
    pub(super) fn text(&self, zone: &Zone) -> String {
        match self.format {
            Format::Text => plain(&self.entry, zone),
            Format::Json => json(&self.entry, &self.details),
        }
    }
}

/// What a JSON line says besides its entry.
#[derive(Default)]
pub(super) struct Details {
    vm: Option<String>,
    job: Option<String>,
    job_id: Option<String>,
    pub(super) trace: Option<TraceContext>,
}

impl Details {
    /// The instance is `component` when that names one of ours, else the one of the context.
    pub(super) fn new(
        component: &str,
        context: Option<&Context>,
        naming: &InstanceNaming,
        redactor: &LogRedactor,
    ) -> Self {
        let own = naming.is_ours(component).then_some(component);
        let job = context.map(Context::job).unwrap_or_default();
        Self {
            vm: own.or(context.map(Context::vm)).map(str::to_owned),
            job: job.name.map(|name| redactor.redact(&name)),
            job_id: job.id,
            trace: context.and_then(Context::trace).cloned(),
        }
    }

    /// What a collector gets to know about a line of `component`.
    pub(super) fn attributes(&self, component: &str) -> Attributes {
        let known = [
            (attribute::LOG_COMPONENT, Some(component)),
            (attribute::INSTANCE, self.vm.as_deref()),
            (attribute::JOB_NAME, self.job.as_deref()),
            (attribute::JOB_ID, self.job_id.as_deref()),
        ];
        let known = known.into_iter();
        known
            .filter_map(|(key, value)| value.map(|value| (key, value.to_owned())))
            .collect()
    }
}

fn plain(entry: &Entry, zone: &Zone) -> String {
    // Continuation lines are indented, so text inside a message cannot pass for a line of its own.
    format!(
        "{} [{}] [{}] {}\n",
        zone.local(entry.timestamp),
        entry.level.as_str(),
        entry.component,
        entry.message.replace('\n', "\n    ")
    )
}

fn json(entry: &Entry, details: &Details) -> String {
    let time = iso8601(entry.timestamp);
    let trace = details.trace.as_ref();
    let members: Vec<String> = [
        ("component", Some(entry.component.as_str())),
        ("job", details.job.as_deref()),
        ("job_id", details.job_id.as_deref()),
        ("level", Some(entry.level.as_str())),
        ("message", Some(entry.message.as_str())),
        ("span_id", trace.map(|trace| trace.span_id.as_str())),
        ("trace_id", trace.map(|trace| trace.trace_id.as_str())),
        ("ts", Some(time.as_str())),
        ("vm", details.vm.as_deref()),
    ]
    .into_iter()
    .filter_map(|(key, value)| value.map(|value| format!("\"{key}\":{}", json_string(value))))
    .collect();
    format!("{{{}}}\n", members.join(","))
}

/// `value` as Swift's `JSONSerialization` writes it, which also escapes slashes.
fn json_string(value: &str) -> String {
    Value::from(value).to_string().replace('/', "\\/")
}
