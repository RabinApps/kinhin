//! Attaching the accounts, and trying again what failed. `FleetEngine+Accounts.swift` and `FleetForgeRetry.swift`.

use std::sync::Arc;
use std::time::Duration;

use tokio::time::Instant;

use crate::error::ConnectError;
use crate::fleet::{Fleet, supervised};
use crate::lock::lock;
use crate::settings::AccountSettings;

/// When the accounts that could not be attached are tried again.
#[derive(Clone, Copy, Debug)]
pub(crate) struct Retry {
    delay: Duration,
    next: Option<Instant>,
    /// An attempt is under way. There is one at a time.
    is_running: bool,
}

impl Retry {
    /// The first attempt is due at once, the one after it `first` later.
    pub(crate) const fn new(first: Duration) -> Self {
        Self {
            delay: first,
            next: None,
            is_running: false,
        }
    }

    /// Whether an attempt is due at `now`. It then counts as under way.
    fn begin(&mut self, now: Instant) -> bool {
        let is_due = !self.is_running && self.next.is_none_or(|next| now >= next);
        self.is_running |= is_due;
        is_due
    }

    /// The attempt that began at `began` left accounts behind: the wait doubles, up to `longest`.
    fn back_off(&mut self, began: Instant, longest: Duration) {
        self.delay = self.delay.saturating_mul(2).min(longest);
        self.next = Some(began + self.delay);
        self.is_running = false;
    }

    /// Waits `first` from `began` on.
    fn reset(&mut self, began: Instant, first: Duration) {
        self.delay = first;
        self.next = Some(began + first);
        self.is_running = false;
    }
}

impl Fleet {
    /// Attaches every account for the first time. What fails is tried again after the first wait.
    pub(crate) async fn attach_accounts(self: &Arc<Self>) {
        lock(&self.forges).clear();
        self.attach_detached().await;
        lock(&self.retry).reset(Instant::now(), self.parts.timings.retry);
    }

    /// Tries the accounts that are not attached again when that is due. It runs beside the pass, which must not wait for
    /// a forge that does not answer.
    pub(crate) fn retry_accounts(self: &Arc<Self>) {
        let began = Instant::now();
        if self.detached().is_empty() || !lock(&self.retry).begin(began) {
            return;
        }
        let fleet = Arc::clone(self);
        self.tasks.spawn(async move {
            fleet.attach_detached().await;
            let is_complete = fleet.detached().is_empty();
            let timings = fleet.parts.timings;
            let mut retry = lock(&fleet.retry);
            if is_complete {
                retry.reset(began, timings.retry);
            } else {
                retry.back_off(began, timings.max_retry);
            }
        });
    }

    fn detached(&self) -> Vec<AccountSettings> {
        let forges = self.forges();
        let accounts = self.parts.settings.accounts.iter();
        accounts
            .filter(|account| !forges.contains_key(account.name()))
            .cloned()
            .collect()
    }

    /// Tries each account that is not attached. One that fails costs the others nothing.
    async fn attach_detached(self: &Arc<Self>) {
        for account in self.detached() {
            if lock(&self.run).is_cancelled() {
                return;
            }
            let source = format!("account:{}", account.name());
            let problem = self.attach(account).await.err();
            if let Some(problem) = &problem {
                self.error("engine", problem);
            }
            self.board.alert(&source, problem);
        }
    }

    /// Attaches one account, or says why not.
    async fn attach(self: &Arc<Self>, account: AccountSettings) -> Result<(), String> {
        let name = account.name().to_owned();
        let attached = format!(
            "account '{name}' attached ({}: {})",
            account.account.forge.as_str(),
            account.account.scope
        );
        let fleet = Arc::clone(self);
        let connect = async move { fleet.parts.connector.connect(&account, &fleet.parts.settings).await };
        match supervised(&self.tasks, connect).await {
            Ok(Ok(forge)) => {
                lock(&self.forges).insert(name, forge);
                self.info("engine", &attached);
                Ok(())
            }
            // This text names the account already.
            Ok(Err(error @ (ConnectError::NoToken(_) | ConnectError::UnreadableToken { .. }))) => {
                Err(error.to_string())
            }
            Ok(Err(error @ ConnectError::Forge(_))) => Err(format!("account '{name}': {error}")),
            Err(panic) => Err(format!("account '{name}': {panic}")),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const FIRST: Duration = Duration::from_secs(30);
    const LONGEST: Duration = Duration::from_mins(5);

    /// `ForgeRetryTests` for the waits: 30 s, doubling to 5 min, one attempt at a time.
    #[test]
    fn the_wait_doubles_until_everything_is_attached() {
        let mut now = Instant::now();
        let mut retry = Retry::new(FIRST);
        assert!(retry.begin(now));
        assert!(!retry.begin(now), "an attempt is under way");
        retry.reset(now, FIRST);

        for seconds in [30, 60, 120, 240, 300, 300] {
            now += Duration::from_secs(seconds - 1);
            assert!(!retry.begin(now), "before {seconds} s");
            now += Duration::from_secs(1);
            assert!(retry.begin(now), "after {seconds} s");
            retry.back_off(now, LONGEST);
        }
        retry.reset(now, FIRST);
        assert!(!retry.begin(now));
        assert!(retry.begin(now + FIRST));
    }
}
