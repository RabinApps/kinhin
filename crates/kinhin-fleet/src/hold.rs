//! Holding back new instances and task runs while a restart is waited for. `DrainHold` in `FleetEngineState.swift`.

use std::sync::Mutex;
use std::time::Duration;

use kinhin_core::clock::Clock;

use crate::lock::lock;

/// A hold that ends by itself: whoever waits for it may be killed and never lift it. The times are those of
/// [`Clock::awake`], so that a machine that sleeps does not use it up.
#[derive(Debug, Default)]
pub struct DrainHold(Mutex<Option<Duration>>);

impl DrainHold {
    /// Holds for `lease` from now on. Returns whether that is new.
    pub fn take(&self, lease: Duration, clock: &dyn Clock) -> bool {
        let until = clock.awake().saturating_add(lease);
        !is_active(lock(&self.0).replace(until), clock)
    }

    /// Ends it. Returns whether there was one.
    pub fn lift(&self, clock: &dyn Clock) -> bool {
        is_active(lock(&self.0).take(), clock)
    }

    /// Whether it holds now.
    #[must_use]
    pub fn is_active(&self, clock: &dyn Clock) -> bool {
        is_active(*lock(&self.0), clock)
    }
}

fn is_active(until: Option<Duration>, clock: &dyn Clock) -> bool {
    until.is_some_and(|until| clock.awake() < until)
}
