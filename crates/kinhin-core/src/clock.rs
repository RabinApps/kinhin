//! Time. Swift's `ContinuousClock` counts the time a machine is asleep and Rust's `Instant` on macOS and Linux does not,
//! so each kind of time has its own method.

use std::time::{Duration, Instant, SystemTime};

/// Where the code gets its time from.
pub trait Clock: Send + Sync {
    /// The date and time. It jumps when the user or the network sets the clock.
    fn wall(&self) -> SystemTime;

    /// Time since a fixed moment, without the time the machine was asleep (Swift's `SuspendingClock`). On Windows it does
    /// count sleep: the standard library offers no clock there that stops.
    fn awake(&self) -> Duration;

    /// Time since a fixed moment, with the time the machine was asleep (Swift's `ContinuousClock`). Only the difference
    /// between two readings of one clock means anything, and it cannot be compared with [`Clock::awake`].
    fn elapsed(&self) -> Duration;
}

/// The machine's clocks.
#[derive(Debug, Clone, Copy)]
pub struct SystemClock {
    origin: Instant,
}

impl SystemClock {
    /// Clocks whose [`Clock::awake`] starts at zero now.
    #[must_use]
    pub fn new() -> Self {
        Self { origin: Instant::now() }
    }
}

impl Default for SystemClock {
    fn default() -> Self {
        Self::new()
    }
}

impl Clock for SystemClock {
    fn wall(&self) -> SystemTime {
        SystemTime::now()
    }

    fn awake(&self) -> Duration {
        self.origin.elapsed()
    }

    #[cfg(unix)]
    fn elapsed(&self) -> Duration {
        // The kernel never reports a negative time since boot, the only value this conversion refuses.
        Duration::try_from(rustix::time::clock_gettime(COUNTS_SLEEP)).unwrap_or_default()
    }

    /// `Instant` is `QueryPerformanceCounter` here, which keeps counting in sleep.
    #[cfg(windows)]
    fn elapsed(&self) -> Duration {
        self.origin.elapsed()
    }
}

/// Linux stops `CLOCK_MONOTONIC` in sleep and has this one for the whole time since boot.
#[cfg(target_os = "linux")]
const COUNTS_SLEEP: rustix::time::ClockId = rustix::time::ClockId::Boottime;

/// macOS keeps `CLOCK_MONOTONIC` running in sleep. The one that stops is `CLOCK_UPTIME_RAW`, which is what `Instant` uses.
#[cfg(target_os = "macos")]
const COUNTS_SLEEP: rustix::time::ClockId = rustix::time::ClockId::Monotonic;
