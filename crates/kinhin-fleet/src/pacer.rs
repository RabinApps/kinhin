//! Spreads the starts of new instances out, so that a burst of them does not choke the disk. `SpawnPacer.swift`.

use std::sync::Mutex;
use std::time::Duration;

use tokio::time::Instant;

use crate::lock::lock;

/// Gives each new instance its turn.
pub(crate) struct Pacer {
    interval: Duration,
    /// The next free turn. A leaf lock, held to read and set it.
    next: Mutex<Option<Instant>>,
}

impl Pacer {
    /// Turns are at least `interval` apart.
    pub(crate) fn new(interval: Duration) -> Self {
        Self {
            interval,
            next: Mutex::default(),
        }
    }

    /// Takes the next turn and returns when it is. One that is not used stays empty.
    pub(crate) fn take(&self) -> Instant {
        let now = Instant::now();
        let mut next = lock(&self.next);
        let turn = next.map_or(now, |next| next.max(now));
        *next = Some(turn + self.interval);
        turn
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test(start_paused = true)]
    async fn turns_are_apart_only_while_they_are_wanted() {
        let start = Instant::now();
        let pacer = Pacer::new(Duration::from_secs(2));
        let turns = [pacer.take(), pacer.take(), pacer.take()].map(|turn| (turn - start).as_secs());
        assert_eq!(turns, [0, 2, 4]);
        tokio::time::advance(Duration::from_mins(1)).await;
        assert_eq!(pacer.take(), Instant::now());
    }
}
