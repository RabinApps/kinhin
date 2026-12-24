//! What could not be sent. `TelemetryHealth` in `TelemetryStatus.swift`.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex, PoisonError};
use std::time::{Duration, SystemTime};

use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_core::redact::LogRedactor;
use kinhin_core::telemetry::EXPORT_COMPONENT;

/// How long the same problem is not logged again.
const QUIET: Duration = Duration::from_mins(1);
/// How much of a problem is shown.
const SHOWN: usize = 200;
/// Problems that begin the same way are the same.
const SAME: usize = 80;
/// How many problems are told apart. A collector can answer with another text each time.
const TOLD_APART: usize = 64;

/// What went wrong so far.
#[derive(Clone, Debug, Default)]
pub(super) struct Failures {
    pub(super) count: u64,
    pub(super) last: Option<(SystemTime, String)>,
    /// When each problem was logged last, on the clock that counts sleep.
    logged: BTreeMap<String, Duration>,
}

/// The lock is a leaf, held to change or copy it.
pub(super) struct Health {
    failures: Mutex<Failures>,
    clock: Arc<dyn Clock>,
    log: Log,
    redactor: Arc<LogRedactor>,
}

impl Health {
    pub(super) fn new(clock: Arc<dyn Clock>, log: Log, redactor: Arc<LogRedactor>) -> Self {
        Self {
            failures: Mutex::default(),
            clock,
            log,
            redactor,
        }
    }

    pub(super) fn read(&self) -> Failures {
        self.failures.lock().unwrap_or_else(PoisonError::into_inner).clone()
    }

    /// Notes that something could not be sent, and logs it unless it was logged a moment ago.
    pub(super) fn note(&self, problem: &str) {
        let problem = problem.replace('\n', " ");
        let mut text = self.redactor.head(&problem, SHOWN);
        if text.len() < self.redactor.head(&problem, SHOWN + 1).len() {
            text.push('…');
        }
        let key: String = text.chars().take(SAME).collect();
        let now = self.clock.elapsed();
        let mut failures = self.failures.lock().unwrap_or_else(PoisonError::into_inner);
        failures.count += 1;
        failures.last = Some((self.clock.wall(), text.clone()));
        let last = failures.logged.get(&key);
        let is_new = last.is_none_or(|last| now.saturating_sub(*last) >= QUIET);
        if is_new {
            if failures.logged.len() >= TOLD_APART {
                failures.logged.clear();
            }
            failures.logged.insert(key, now);
        }
        drop(failures);
        if is_new {
            self.log.warn(EXPORT_COMPONENT, &format!("export problem: {text}"));
        }
    }
}

#[cfg(test)]
mod tests {
    use std::sync::atomic::{AtomicU64, Ordering};
    use std::time::UNIX_EPOCH;

    use kinhin_core::log::LogOptions;

    use super::*;

    /// Shows the seconds it has.
    #[derive(Default)]
    struct Hand(AtomicU64);

    impl Clock for Hand {
        fn wall(&self) -> SystemTime {
            UNIX_EPOCH + self.elapsed()
        }

        fn awake(&self) -> Duration {
            self.elapsed()
        }

        fn elapsed(&self) -> Duration {
            Duration::from_secs(self.0.load(Ordering::Relaxed))
        }
    }

    /// `TelemetryHealthTests`
    #[test]
    fn a_problem_is_counted_each_time_and_logged_once_a_minute() {
        let (hand, redactor) = (Arc::new(Hand::default()), Arc::new(LogRedactor::new().unwrap()));
        redactor.register_secret("collector-token");
        let sink = Box::new(std::io::sink());
        let (log, _writer) = Log::new(LogOptions::default(), redactor.clone(), hand.clone(), sink);
        let health = Health::new(hand.clone(), log.clone(), redactor);
        assert!(health.read().last.is_none());
        health.note("collector-token\nrefused");
        health.note("collector-token\nrefused");
        let logged = || log.recent(1_000).len();
        assert_eq!(logged(), 1);
        hand.0.store(60, Ordering::Relaxed);
        assert_eq!(hand.awake(), hand.elapsed());
        health.note("collector-token\nrefused");
        assert_eq!(logged(), 2);
        let failures = health.read();
        assert_eq!(failures.count, 3);
        let (at, why) = failures.last.unwrap();
        assert_eq!(at, hand.wall());
        assert!(why.ends_with(" refused") && !why.contains("collector-token"));

        health.note(&"x".repeat(SHOWN + 1));
        assert_eq!(health.read().last.unwrap().1, format!("{}…", "x".repeat(SHOWN)));
        for number in 0..TOLD_APART {
            health.note(&format!("{number}"));
        }
        assert!(health.read().logged.len() <= TOLD_APART);
        assert_eq!(logged(), 3 + TOLD_APART);
    }
}
