//! The parts of a trace.

use std::collections::BTreeMap;
use std::hash::{BuildHasher, Hasher, RandomState};
use std::sync::Arc;
use std::time::SystemTime;

use super::Sink;
use crate::log::TraceContext;

/// Something about a span.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Value {
    /// A text.
    Text(String),
    /// A number.
    Number(i64),
}

impl From<&str> for Value {
    fn from(text: &str) -> Self {
        Self::Text(text.to_owned())
    }
}

/// Something that took time, and that has ended.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Span {
    /// The trace it is part of.
    pub trace_id: [u8; 16],
    /// Its own id.
    pub id: [u8; 8],
    /// The span it is part of; `None` for the first one of a trace.
    pub parent: Option<[u8; 8]>,
    /// What it is.
    pub name: &'static str,
    /// When it began.
    pub start: SystemTime,
    /// When it ended.
    pub end: SystemTime,
    /// More about it.
    pub attributes: BTreeMap<&'static str, Value>,
    /// Why it failed, if it did.
    pub error: Option<String>,
}

/// A span that has not ended. One that is dropped is never recorded.
pub struct OpenSpan {
    sink: Arc<dyn Sink>,
    span: Span,
}

impl OpenSpan {
    pub(super) fn new(
        sink: Arc<dyn Sink>,
        trace_id: [u8; 16],
        parent: Option<[u8; 8]>,
        name: &'static str,
        start: SystemTime,
    ) -> Self {
        let span = Span {
            trace_id,
            id: random_id(),
            parent,
            name,
            start,
            end: start,
            attributes: BTreeMap::new(),
            error: None,
        };
        Self { sink, span }
    }

    /// Begins a span inside this one.
    #[must_use]
    pub fn child(&self, name: &'static str, start: SystemTime) -> Self {
        let Span { trace_id, id, .. } = self.span;
        Self::new(Arc::clone(&self.sink), trace_id, Some(id), name, start)
    }

    /// Says something about it.
    pub fn set(&mut self, key: &'static str, value: impl Into<Value>) {
        self.span.attributes.insert(key, value.into());
    }

    /// The same, when there is something to say.
    pub fn set_known(&mut self, key: &'static str, value: Option<&str>) {
        if let Some(value) = value {
            self.set(key, value);
        }
    }

    /// Its ids, for the log lines that belong to it.
    #[must_use]
    pub fn context(&self) -> TraceContext {
        TraceContext {
            trace_id: hexadecimal(&self.span.trace_id),
            span_id: hexadecimal(&self.span.id),
        }
    }

    /// Records it. One that ended before it began took no time.
    pub fn end(mut self, end: SystemTime, error: Option<&str>) {
        self.span.end = end.max(self.span.start);
        self.span.error = error.map(str::to_owned);
        self.sink.span(self.span);
    }
}

fn hexadecimal(id: &[u8]) -> String {
    let digits = id.iter().flat_map(|byte| [byte >> 4, byte & 0xF]);
    digits.filter_map(|digit| char::from_digit(digit.into(), 16)).collect()
}

/// A new id. It has to be another one than any before, not a secret one. All zeros would be none.
pub(super) fn random_id() -> [u8; 8] {
    // Each has keys of its own, which come from the random numbers of the system.
    RandomState::new().build_hasher().finish().max(1).to_be_bytes()
}
