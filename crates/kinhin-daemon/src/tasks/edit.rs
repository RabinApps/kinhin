//! What saving a task has to do with the tasks that run.

use kinhin_config::Task;
use kinhin_domain::Timestamp;
use kinhin_features::tasks::next_run;

use super::Tasks;
use crate::Refusal;

/// How many of the next runs a preview names.
const RUNS: usize = 3;

impl Tasks {
    /// Lets the schedule start `name` or not, and returns whether it did before.
    pub(crate) fn switch(&self, name: &str, is_enabled: bool) -> Result<bool, Refusal> {
        let was_enabled = self.is_enabled(name);
        let written = self.store.set_enabled(name, is_enabled);
        written
            .map(|()| was_enabled)
            .map_err(|error| Refusal::new(error.to_string()))
    }

    pub(crate) fn is_enabled(&self, name: &str) -> bool {
        !self.store.disabled().contains(name)
    }

    /// The next times that `task` is due.
    pub(crate) fn next_runs(&self, task: &Task) -> Vec<Timestamp> {
        let after = |time: &Timestamp| task.schedule.as_ref().and_then(|schedule| next_run(schedule, *time));
        let first = after(&self.clock.wall().into());
        std::iter::successors(first, after).take(RUNS).collect()
    }
}
