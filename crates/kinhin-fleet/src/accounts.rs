//! Attaching the accounts, and trying again what failed. `FleetEngine+Accounts.swift` and `FleetForgeRetry.swift`.

use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{CategorizedError, ErrorCategory, Forge, RedactedText, Secret};
use tokio::time::Instant;

use crate::board::Obstacle;
use crate::error::ActionError;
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

/// Why an account was not attached.
struct NotAttached {
    problem: RedactedText,
    category: ErrorCategory,
    /// The forge was not even asked: there is no token to show it.
    is_about_token: bool,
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

    /// The accounts without a forge.
    pub(crate) fn detached(&self) -> Vec<AccountSettings> {
        let forges = self.forges();
        let accounts = self.parts.settings.accounts.iter();
        accounts
            .filter(|account| !forges.contains_key(account.name()))
            .cloned()
            .collect()
    }

    /// Tries each account that is not attached. One that fails costs the others nothing.
    pub(crate) async fn attach_detached(self: &Arc<Self>) {
        for account in self.detached() {
            if lock(&self.run).is_cancelled() {
                return;
            }
            let name = account.name().to_owned();
            match self.connect(account, None).await {
                Ok(forge) => self.attached(&name, &forge, false).await,
                Err(problem) => {
                    self.not_attached(&name, &problem);
                    // A new token may have attached it meanwhile. It cleared the alert after that, so one of the two sees
                    // the other.
                    if self.forge(&name).is_some() {
                        self.board.show_account(&name, None);
                    }
                }
            }
        }
    }

    /// Attaches `account` with a new token in the place of the forge it has, if any. The instances go on. What fails
    /// leaves that forge where it is.
    pub(crate) async fn attach_again(
        self: &Arc<Self>,
        account: AccountSettings,
        token: Secret<String>,
    ) -> Result<(), ActionError> {
        let name = account.name().to_owned();
        match self.connect(account, Some(token)).await {
            Ok(forge) => {
                self.attached(&name, &forge, true).await;
                Ok(())
            }
            Err(problem) => {
                self.not_attached(&name, &problem);
                let NotAttached { problem, category, .. } = problem;
                Err(ActionError::NotAttached { problem, category })
            }
        }
    }

    /// Uses `forge` for the account `name` from now on. One that is there already stays unless `replaces` is set: it may
    /// have a newer token.
    async fn attached(&self, name: &str, forge: &Arc<dyn Forge>, replaces: bool) {
        let _turn = self.attaching.lock().await;
        let is_used = replaces || self.forge(name).is_none();
        let old = is_used.then(|| lock(&self.forges).insert(name.to_owned(), Arc::clone(forge)));
        let text = format!(
            "account '{name}' attached ({}: {})",
            forge.id().as_str(),
            forge.credentials().scope
        );
        self.info("engine", &text);
        self.board.show_account(name, None);
        if let Some(old) = old {
            self.listen(&**forge, old).await;
        }
    }

    fn not_attached(&self, name: &str, why: &NotAttached) {
        let problem = why.problem.as_str();
        self.error("engine", problem);
        let obstacle = if why.is_about_token {
            Obstacle::Token(problem)
        } else {
            Obstacle::Forge(problem)
        };
        self.board.show_account(name, Some(obstacle));
    }

    /// Connects one account, or says why not.
    async fn connect(
        self: &Arc<Self>,
        account: AccountSettings,
        token: Option<Secret<String>>,
    ) -> Result<Arc<dyn Forge>, NotAttached> {
        let name = account.name().to_owned();
        let fleet = Arc::clone(self);
        let connect = async move {
            let parts = &fleet.parts;
            parts.connector.connect(&account, &parts.settings, token).await
        };
        let (problem, category, is_about_token) = match supervised(&self.tasks, connect).await {
            Ok(Ok(forge)) => return Ok(forge),
            Ok(Err(error)) => {
                let is_about_token = error.is_about_token();
                let text = if is_about_token {
                    // This text names the account already.
                    error.to_string()
                } else {
                    format!("account '{name}': {error}")
                };
                (text, error.category(), is_about_token)
            }
            Err(panic) => (format!("account '{name}': {panic}"), ErrorCategory::Runtime, false),
        };
        Err(NotAttached {
            problem: self.redacted(&problem),
            category,
            is_about_token,
        })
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
