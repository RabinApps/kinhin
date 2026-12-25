//! The clocks and the accounts of the scenarios.

use std::collections::BTreeMap;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, PoisonError};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use async_trait::async_trait;
use kinhin_core::clock::Clock;
use kinhin_domain::{Forge, Secret};
use kinhin_fleet::{AccountSettings, ConnectError, ForgeConnector, Settings};
use kinhin_testkit::control::FakeError;
use tokio::sync::Notify;
use tokio::time::Instant;

use crate::forge::TestForge;
use crate::world::NOW;

/// The date, on the clock of the async runtime.
pub struct TestClock {
    began: Instant,
    /// By how many seconds the user set the date forward.
    set_by: Mutex<f64>,
}

impl TestClock {
    pub fn new() -> Self {
        Self {
            began: Instant::now(),
            set_by: Mutex::default(),
        }
    }

    /// Sets the date forward, or back, as a user or the network does. The time that passes stays the same.
    pub fn set_date_by(&self, seconds: f64) {
        *self.set_by.lock().unwrap() += seconds;
    }
}

impl Clock for TestClock {
    fn wall(&self) -> SystemTime {
        UNIX_EPOCH + Duration::from_secs_f64(NOW + *self.set_by.lock().unwrap()) + self.began.elapsed()
    }

    fn awake(&self) -> Duration {
        self.began.elapsed()
    }

    fn elapsed(&self) -> Duration {
        self.began.elapsed()
    }
}

/// A clock that always shows the same.
pub struct StoppedClock(pub SystemTime);

impl Clock for StoppedClock {
    fn wall(&self) -> SystemTime {
        self.0
    }

    fn awake(&self) -> Duration {
        Duration::ZERO
    }

    fn elapsed(&self) -> Duration {
        Duration::ZERO
    }
}

/// Gives the forges of the scenario.
#[derive(Default)]
pub struct TestConnector {
    pub forges: BTreeMap<String, Arc<TestForge>>,
    /// How many attempts of an account fail.
    pub failures: Mutex<BTreeMap<&'static str, usize>>,
    pub panics: AtomicBool,
    /// What an account gets with a new token instead of its forge.
    pub renewed: Mutex<BTreeMap<&'static str, Arc<TestForge>>>,
    /// The new tokens, in order.
    pub tokens: Mutex<Vec<String>>,
    /// No account has a token while this is set.
    pub has_no_tokens: AtomicBool,
    /// Nor has this one.
    pub tokenless: Mutex<Option<&'static str>>,
    /// An attempt waits while this is set.
    pub is_held: AtomicBool,
    pub reached: Notify,
    pub release: Notify,
}

#[async_trait]
impl ForgeConnector for TestConnector {
    async fn connect(
        &self,
        account: &AccountSettings,
        _settings: &Settings,
        token: Option<Secret<String>>,
    ) -> Result<Arc<dyn Forge>, ConnectError> {
        let is_renewed = token.is_some();
        if let Some(token) = token {
            self.tokens.lock().unwrap().push(token.expose().clone());
        }
        if self.is_held.swap(false, Ordering::SeqCst) {
            self.reached.notify_one();
            self.release.notified().await;
        }
        assert!(!self.panics.swap(false, Ordering::SeqCst), "the connector panics");
        let name = &account.account.name;
        let is_tokenless = *self.tokenless.lock().unwrap() == Some(name.as_str());
        if is_tokenless || self.has_no_tokens.load(Ordering::SeqCst) {
            return Err(ConnectError::NoToken(name.clone()));
        }
        let mut failures = self.failures.lock().unwrap_or_else(PoisonError::into_inner);
        if let Some(left) = failures.get_mut(name.as_str()).filter(|left| **left > 0) {
            *left -= 1;
            return Err(ConnectError::Forge(FakeError::auth("the token was refused").into()));
        }
        let renewed = self.renewed.lock().unwrap().get(name.as_str()).cloned();
        let renewed = renewed.filter(|_| is_renewed);
        Ok(renewed.unwrap_or_else(|| self.forges[name.as_str()].clone()))
    }
}
