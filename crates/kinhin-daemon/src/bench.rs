//! The benchmarks of this daemon. One takes minutes, which no call may, so `bench_start` only starts it and clients ask how
//! far it is. `BenchmarkRegistry.swift`.

mod fleet;
mod guests;
#[cfg(test)]
mod tests;

use std::collections::VecDeque;
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::Redactor;
use kinhin_features::bench::{BenchError, Progress};
use kinhin_schema::Timestamp;
use kinhin_schema::rpc::{BenchmarkReport, BenchmarkRunStatus, BenchmarkRunStatusState as State};
use tokio_util::sync::CancellationToken;
use tokio_util::task::TaskTracker;

pub(crate) use fleet::FleetOfDaemon;
pub use fleet::fleet_load;

/// How many are remembered, for a client that asks for one after the next has started.
const REMEMBERED: usize = 5;

/// The benchmarks since the daemon started. A clone is another handle.
#[derive(Clone)]
pub(crate) struct Benchmarks(Arc<Shared>);

struct Shared {
    log: Log,
    clock: Arc<dyn Clock>,
    redactor: Arc<LogRedactor>,
    /// Is cancelled when the daemon ends.
    stop: CancellationToken,
    tasks: TaskTracker,
    /// A leaf lock, held only to copy a run, to add one or to write down its end.
    runs: Mutex<VecDeque<Run>>,
}

#[derive(Clone)]
struct Run {
    id: String,
    started_at: Timestamp,
    /// When it started, by the clock that nobody sets.
    start: Duration,
    progress: Arc<Progress>,
    cancel: CancellationToken,
    /// `None` while it runs.
    end: Option<End>,
}

#[derive(Clone)]
struct End {
    took: Duration,
    result: Result<Box<BenchmarkReport>, BenchError>,
}

impl Benchmarks {
    /// None yet. What starts later ends when `stop` is cancelled.
    pub(crate) fn new(log: Log, clock: Arc<dyn Clock>, redactor: Arc<LogRedactor>, stop: CancellationToken) -> Self {
        Self(Arc::new(Shared {
            log,
            clock,
            redactor,
            stop,
            tasks: TaskTracker::new(),
            runs: Mutex::default(),
        }))
    }

    /// Starts the run `id`, unless another one goes on. `work` measures: it tells how far it is, and ends soon after the
    /// token is cancelled.
    ///
    /// # Errors
    /// [`BenchError::AlreadyRunning`]
    pub(crate) fn start<Work>(
        &self,
        id: String,
        work: impl FnOnce(Arc<Progress>, CancellationToken) -> Work,
    ) -> Result<(), BenchError>
    where
        Work: Future<Output = Result<BenchmarkReport, BenchError>> + Send + 'static,
    {
        let run = Run {
            id,
            started_at: self.0.clock.wall().into(),
            start: self.0.clock.elapsed(),
            progress: Arc::default(),
            cancel: self.0.stop.child_token(),
            end: None,
        };
        let mut runs = self.0.runs();
        if let Some(running) = runs.back().filter(|run| run.end.is_none()) {
            return Err(BenchError::AlreadyRunning(running.id.clone()));
        }
        if runs.len() >= REMEMBERED {
            runs.pop_front();
        }
        runs.push_back(run.clone());
        let work = work(Arc::clone(&run.progress), run.cancel.clone());
        self.0.tasks.spawn(Arc::clone(&self.0).follow(run, work));
        Ok(())
    }

    /// Whether one runs now. A restart would lose it.
    pub(crate) fn is_running(&self) -> bool {
        self.0.runs().back().is_some_and(|run| run.end.is_none())
    }

    /// How far the run `id` is, or the newest.
    ///
    /// # Errors
    /// [`BenchError::UnknownRun`]
    pub(crate) fn status(&self, id: Option<&str>) -> Result<BenchmarkRunStatus, BenchError> {
        let run = self.find(id).ok_or_else(|| unknown(id, "(none started)"))?;
        let now = self.0.clock.elapsed();
        Ok(run.status(now, &self.0.redactor))
    }

    /// Asks the run `id`, or the newest, to end. It still removes what it made.
    ///
    /// # Errors
    /// [`BenchError::UnknownRun`], also when it has ended: there is nothing to cancel.
    pub(crate) fn cancel(&self, id: Option<&str>) -> Result<(), BenchError> {
        let running = self.find(id).filter(|run| run.end.is_none());
        let run = running.ok_or_else(|| unknown(id, "(none running)"))?;
        run.cancel.cancel();
        Ok(())
    }

    /// Ends the one that runs, and waits until it has cleaned up.
    pub(crate) async fn end(&self) {
        self.0.stop.cancel();
        self.0.tasks.close();
        self.0.tasks.wait().await;
    }

    fn find(&self, id: Option<&str>) -> Option<Run> {
        let runs = self.0.runs();
        let mut newest_first = runs.iter().rev();
        newest_first.find(|run| id.is_none_or(|id| run.id == id)).cloned()
    }
}

fn unknown(id: Option<&str>, none: &str) -> BenchError {
    BenchError::UnknownRun(id.unwrap_or(none).to_owned())
}

impl Shared {
    fn runs(&self) -> MutexGuard<'_, VecDeque<Run>> {
        self.runs.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Does `run` and writes down how it ended.
    async fn follow(
        self: Arc<Self>,
        run: Run,
        work: impl Future<Output = Result<BenchmarkReport, BenchError>> + Send + 'static,
    ) {
        let Run { id, start, cancel, .. } = run;
        // In a task of its own, so that a panic is only the end of the run.
        let result = tokio::spawn(work).await.unwrap_or_else(|error| {
            self.log.error("bench", &format!("run {id} broke down: {error}"));
            let why = "the daemon failed while it did this; its log says more";
            Err(BenchError::Runtime(why.to_owned()))
        });
        // What a command says when it is stopped is not why the run ended.
        let result = result.map_err(|error| {
            if cancel.is_cancelled() {
                BenchError::Cancelled
            } else {
                self.log.error("bench", &format!("run {id} failed: {error}"));
                error
            }
        });
        let took = self.clock.elapsed().saturating_sub(start);
        let result = result.map(Box::new);
        let mut runs = self.runs();
        // The newest: no other one starts while it runs.
        let newest = runs.back_mut();
        drop(newest.map(|run| run.end.replace(End { took, result })));
    }
}

impl Run {
    fn status(self, now: Duration, redactor: &LogRedactor) -> BenchmarkRunStatus {
        let (took, result) = self.end.map_or_else(
            || (now.saturating_sub(self.start), None),
            |end| (end.took, Some(end.result)),
        );
        let (state, report, error) = match result {
            None => (State::Running, None, None),
            Some(Ok(report)) => (State::Finished, Some(*report), None),
            Some(Err(error)) => {
                let state = if error == BenchError::Cancelled {
                    State::Cancelled
                } else {
                    State::Failed
                };
                (state, None, Some(redactor.redact(&error.to_string())))
            }
        };
        BenchmarkRunStatus {
            elapsed_seconds: took.as_secs_f64(),
            error,
            progress: self.progress.now(),
            report,
            run_id: self.id,
            started_at: self.started_at.into(),
            state,
        }
    }
}
