//! What a line is about.

use std::sync::{Mutex, MutexGuard, PoisonError};

/// The trace and span a line belongs to, as the hexadecimal ids of W3C trace context.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TraceContext {
    /// The trace, in 32 digits.
    pub trace_id: String,
    /// The span, in 16 digits.
    pub span_id: String,
}

/// The instance, the job and the trace that lines belong to. The lifecycle of an instance logs through a
/// [`Log`](super::Log) that carries one, and the reconcile loop fills in the job once the forge has named it.
///
/// Its lock is a leaf, held only to copy the names in or out.
#[derive(Debug)]
pub struct Context {
    vm: String,
    trace: Option<TraceContext>,
    job: Mutex<Job>,
}

#[derive(Clone, Debug, Default)]
pub(super) struct Job {
    pub(super) name: Option<String>,
    pub(super) id: Option<String>,
}

impl Context {
    /// The context of the instance `vm`, which has no job yet.
    #[must_use]
    pub fn new(vm: impl Into<String>, trace: Option<TraceContext>) -> Self {
        Self {
            vm: vm.into(),
            trace,
            job: Mutex::default(),
        }
    }

    /// Names the job in the lines from now on.
    pub fn set_job(&self, name: impl Into<String>) {
        self.lock().name = Some(name.into());
    }

    /// Adds the forge's id of the job, when it gave one, to the lines from now on.
    pub fn set_job_id(&self, id: impl Into<String>) {
        self.lock().id = Some(id.into());
    }

    pub(super) fn vm(&self) -> &str {
        &self.vm
    }

    pub(super) fn trace(&self) -> Option<&TraceContext> {
        self.trace.as_ref()
    }

    pub(super) fn job(&self) -> Job {
        self.lock().clone()
    }

    fn lock(&self) -> MutexGuard<'_, Job> {
        self.job.lock().unwrap_or_else(PoisonError::into_inner)
    }
}
