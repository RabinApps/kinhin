//! How far a run is: it writes, and whoever waits for it reads. `BenchmarkProgress.swift`.

use std::sync::{Mutex, MutexGuard, PoisonError};

use kinhin_domain::RuntimeId;
use kinhin_domain::bench::{BenchmarkProgress, BenchmarkSuiteResult};

use super::text::progress_line;

/// The phase in which the suites run. It is not shown: they say more.
pub(super) const RUNNING: &str = "running";

type OnLine = dyn Fn(&str) + Send + Sync;

/// The progress of one run.
pub struct Progress {
    /// A leaf lock, held only to change or copy it.
    now: Mutex<BenchmarkProgress>,
    on_line: Option<Box<OnLine>>,
}

impl Default for Progress {
    fn default() -> Self {
        let now = BenchmarkProgress {
            completed: Vec::new(),
            phase: "starting".to_owned(),
            runtime: None,
            step: None,
            suite: None,
        };
        Self {
            now: Mutex::new(now),
            on_line: None,
        }
    }
}

impl Progress {
    /// Hands each new line to `on_line` too.
    #[must_use]
    pub fn told(on_line: impl Fn(&str) + Send + Sync + 'static) -> Self {
        Self {
            on_line: Some(Box::new(on_line)),
            ..Self::default()
        }
    }

    /// How far it is now.
    #[must_use]
    pub fn now(&self) -> BenchmarkProgress {
        self.lock().clone()
    }

    fn lock(&self) -> MutexGuard<'_, BenchmarkProgress> {
        self.now.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Something else than the suites is done.
    pub(super) fn phase(&self, phase: &str) {
        self.change(|now| {
            phase.clone_into(&mut now.phase);
            (now.suite, now.runtime, now.step) = (None, None, None);
        });
    }

    pub(super) fn suite(&self, suite: &str, runtime: RuntimeId) {
        self.change(|now| {
            now.suite = Some(suite.to_owned());
            now.runtime = Some(runtime.as_str().to_owned());
            now.step = None;
        });
    }

    pub(super) fn step(&self, step: impl Into<String>) {
        self.change(|now| now.step = Some(step.into()));
    }

    pub(super) fn complete(&self, result: BenchmarkSuiteResult) {
        self.lock().completed.push(result);
    }

    fn change(&self, change: impl FnOnce(&mut BenchmarkProgress)) {
        let mut now = self.lock();
        change(&mut now);
        let line = progress_line(&now);
        drop(now);
        if let Some(on_line) = self.on_line.as_ref().filter(|_| !line.is_empty()) {
            on_line(&line);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_new_phase_ends_what_was_done_before() {
        let progress = Progress::default();
        progress.suite("boot", RuntimeId::Docker);
        progress.step("start");
        let now = progress.now();
        assert_eq!(
            (now.suite.as_deref(), now.step.as_deref()),
            (Some("boot"), Some("start"))
        );
        progress.phase("cleaning up");
        let now = progress.now();
        let rest = (now.suite, now.runtime, now.step);
        assert_eq!((now.phase.as_str(), rest), ("cleaning up", (None, None, None)));
    }
}
