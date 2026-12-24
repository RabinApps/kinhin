//! The date and time as the records and the plan use it.

use std::sync::Arc;
use std::time::UNIX_EPOCH;

use kinhin_core::clock::Clock;
use kinhin_domain::{DateError, Timestamp};

/// Tells the time. A clock that is set to a year no [`Timestamp`] can hold after the start repeats the time of the start.
#[derive(Clone)]
pub(crate) struct Now {
    clock: Arc<dyn Clock>,
    started: Timestamp,
}

impl Now {
    /// Reads the time from `clock`, which has to be right at first.
    pub(crate) fn new(clock: Arc<dyn Clock>) -> Result<Self, DateError> {
        let started = read(&*clock)?;
        Ok(Self { clock, started })
    }

    /// The time now.
    pub(crate) fn get(&self) -> Timestamp {
        read(&*self.clock).unwrap_or(self.started)
    }

    /// When this was made.
    pub(crate) fn started(&self) -> Timestamp {
        self.started
    }

    /// The clock itself.
    pub(crate) fn clock(&self) -> &dyn Clock {
        &*self.clock
    }
}

fn read(clock: &dyn Clock) -> Result<Timestamp, DateError> {
    let since_1970 = clock.wall().duration_since(UNIX_EPOCH).unwrap_or_default();
    Timestamp::from_unix_seconds(since_1970.as_secs_f64())
}

#[cfg(test)]
mod tests {
    use std::sync::Mutex;
    use std::time::{Duration, SystemTime};

    use super::*;
    use crate::lock::lock;

    struct SetClock(Mutex<SystemTime>);

    impl Clock for SetClock {
        fn wall(&self) -> SystemTime {
            *lock(&self.0)
        }

        fn awake(&self) -> Duration {
            Duration::ZERO
        }

        fn elapsed(&self) -> Duration {
            self.awake()
        }
    }

    /// Seconds from 1970 to a day in 2026.
    const START: f64 = 1_797_000_000.0;
    /// The same to the year 11000.
    const TOO_LATE: f64 = 285_000_000_000.0;

    #[test]
    fn a_clock_in_an_impossible_year_repeats_the_start() {
        let clock = Arc::new(SetClock(Mutex::new(UNIX_EPOCH + Duration::from_secs_f64(START))));
        let now = Now::new(Arc::<SetClock>::clone(&clock)).unwrap();
        assert_eq!(now.get().to_iso8601(), "2026-12-11T14:40:00Z");
        assert_eq!(now.clock().elapsed(), Duration::ZERO);

        *lock(&clock.0) += Duration::from_mins(1);
        assert_eq!(now.get().to_iso8601(), "2026-12-11T14:41:00Z");

        *lock(&clock.0) = UNIX_EPOCH + Duration::from_secs_f64(TOO_LATE);
        assert_eq!(now.get().to_iso8601(), "2026-12-11T14:40:00Z");
        assert!(Now::new(clock).is_err());
    }
}
