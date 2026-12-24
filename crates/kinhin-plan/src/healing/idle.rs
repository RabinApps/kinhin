//! Since when the fleet has had nothing to do. The clock of `FleetEngine+IdleReclaim.swift`.

use kinhin_domain::Timestamp;

/// Measures how long the fleet has been idle.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct IdleClock {
    since: Option<Timestamp>,
}

impl IdleClock {
    /// Takes in whether the fleet is idle at `now`. Returns the seconds since it began to be; `None` while it has work.
    pub fn look(&mut self, is_idle: bool, now: Timestamp) -> Option<f64> {
        self.since = is_idle.then(|| self.since.unwrap_or(now));
        self.since.map(|since| now.seconds_since(since))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn work_starts_the_clock_again() {
        let at = |seconds: f64| Timestamp::from_unix_seconds(seconds).unwrap();
        let mut clock = IdleClock::default();
        assert_eq!(clock.look(false, at(0.0)), None);
        assert_eq!(clock.look(true, at(10.0)), Some(0.0));
        assert_eq!(clock.look(true, at(70.0)), Some(60.0));
        assert_eq!(clock.look(false, at(80.0)), None);
        assert_eq!(clock.look(true, at(90.0)), Some(0.0));
    }
}
