//! The jobs the user wants to run next. The pins of `FleetEngine+Control.swift` and `FleetReconcile+Queue.swift`.
//!
//! A forge decides which job a runner takes, so a pin does not reorder the queue: it decides for which job the next
//! instance is started, and what the status lists first.

use crate::status::QueuedJob;

/// The ids of the pinned jobs, the first to run first.
#[derive(Clone, Debug, Default)]
pub(crate) struct Pins(Vec<String>);

impl Pins {
    /// Pins the job among `jobs` that `id` names: by its whole id, or by the start of only one. It goes to the place
    /// `index` among the pins, or to the end. One that is pinned already moves there. `None` when `id` names no job.
    pub(crate) fn add(&mut self, id: &str, index: Option<usize>, jobs: &[QueuedJob]) -> Option<QueuedJob> {
        let job = named(id, jobs, |job| &job.id)?;
        self.0.retain(|pin| *pin != job.id);
        let end = self.0.len();
        self.0.insert(index.unwrap_or(end).min(end), job.id.clone());
        Some(job.clone())
    }

    /// Removes the pin `id` names. The whole id of a pin or of one of `jobs` means that job only; anything else means the
    /// one pin that starts with it. A job without a pin is no error. Returns whether `id` was clear.
    pub(crate) fn remove(&mut self, id: &str, jobs: &[QueuedJob]) -> bool {
        let is_whole = self.0.iter().any(|pin| pin == id) || jobs.iter().any(|job| job.id == id);
        let is_named = |pin: &String| if is_whole { pin == id } else { pin.starts_with(id) };
        let is_clear = !id.is_empty() && (is_whole || self.0.iter().filter(|pin| is_named(pin)).count() <= 1);
        if is_clear {
            self.0.retain(|pin| !is_named(pin));
        }
        is_clear
    }

    /// Whether a job with the key `key` is pinned. Equal jobs share a key, and all but the first have an id that starts with
    /// it.
    pub(crate) fn has(&self, key: &str) -> bool {
        let is_one = |pin: &String| {
            pin.strip_prefix(key)
                .is_some_and(|rest| rest.is_empty() || rest.starts_with('~'))
        };
        self.0.iter().any(is_one)
    }

    /// The place among the pins of the job with the key `key`.
    pub(crate) fn position(&self, key: &str) -> Option<usize> {
        self.0.iter().position(|pin| pin == key)
    }

    /// Forgets the pins of jobs that are not among `jobs`, which are all that wait.
    pub(crate) fn keep_only(&mut self, jobs: &[QueuedJob]) {
        self.0.retain(|pin| jobs.iter().any(|job| job.id == *pin));
    }

    /// `jobs` with the pinned ones marked and first, in the order of the pins, and the others by age.
    pub(crate) fn arrange(&self, mut jobs: Vec<QueuedJob>) -> Vec<QueuedJob> {
        for job in &mut jobs {
            job.pinned = self.0.contains(&job.id);
        }
        let place = |job: &QueuedJob| self.0.iter().position(|pin| *pin == job.id);
        jobs.sort_by_key(|job| (place(job).unwrap_or(usize::MAX), job.position));
        jobs
    }
}

/// The one of `items` with this id, or else the only one whose id starts with it.
fn named<'a, T>(id: &str, items: &'a [T], id_of: impl Fn(&T) -> &str) -> Option<&'a T> {
    if let Some(item) = items.iter().find(|item| id_of(item) == id) {
        return Some(item);
    }
    let mut matches = items
        .iter()
        .filter(|item| !id.is_empty() && id_of(item).starts_with(id));
    matches.next().filter(|_| matches.next().is_none())
}

#[cfg(test)]
mod tests;
