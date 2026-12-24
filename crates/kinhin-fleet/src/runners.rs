//! The runner lists of the forges, shared between the watches. Ported from `RunnerDirectory.swift`.
//!
//! Every watch looks at its runners once a second. They read one list that is a few seconds old instead of asking the
//! forge each time. It is right about what it shows, only late, so whoever acts on a runner being gone or idle asks for a
//! fresh one first.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_domain::{Forge, ForgeError, ForgeRunner};
use tokio::time::Instant;

use crate::lock::lock;

/// A list that could not be read. Several watches can get the same failure.
#[derive(Clone, Debug, thiserror::Error)]
#[error("{0}")]
pub(crate) struct Unread(#[source] Arc<ForgeError>);

impl From<ForgeError> for Unread {
    fn from(error: ForgeError) -> Self {
        Self(Arc::new(error))
    }
}

/// An answer of a forge.
#[derive(Clone)]
struct Answer {
    /// When it was asked: the list is as old as that.
    asked: Instant,
    ended: Instant,
    runners: Result<Vec<ForgeRunner>, Unread>,
}

#[derive(Default)]
struct Slot {
    /// Held while a shared list is read, so that all who miss it wait for one call. The only lock here that is held
    /// across an await, which is why it is not a std one. Nothing is locked for long under it.
    reading: tokio::sync::Mutex<()>,
    /// A leaf lock.
    latest: Mutex<Option<Answer>>,
}

impl Slot {
    /// The latest list while it is new enough, or a failure of a call that was still under way at `since`.
    fn current(&self, since: Instant, ttl: Duration) -> Option<Result<Vec<ForgeRunner>, Unread>> {
        let latest = lock(&self.latest).clone();
        latest
            .filter(|answer| match answer.runners {
                Ok(_) => answer.asked.elapsed() < ttl,
                Err(_) => answer.ended > since,
            })
            .map(|answer| answer.runners)
    }

    /// Keeps an answer, unless there is a newer one.
    fn keep(&self, asked: Instant, runners: Result<Vec<ForgeRunner>, Unread>) {
        let mut latest = lock(&self.latest);
        if latest.as_ref().is_none_or(|answer| answer.asked <= asked) {
            *latest = Some(Answer {
                asked,
                ended: Instant::now(),
                runners,
            });
        }
    }
}

/// The latest runner list of each account.
pub(crate) struct Directory {
    ttl: Duration,
    /// A leaf lock.
    slots: Mutex<BTreeMap<String, Arc<Slot>>>,
}

impl Directory {
    /// Lists are read again after `ttl`.
    pub(crate) fn new(ttl: Duration) -> Self {
        Self {
            ttl,
            slots: Mutex::default(),
        }
    }

    /// The runners of `forge`, at most the time-to-live old.
    pub(crate) async fn recent(&self, forge: &dyn Forge) -> Result<Vec<ForgeRunner>, Unread> {
        let slot = self.slot(forge);
        let since = Instant::now();
        if let Some(runners) = slot.current(since, self.ttl) {
            return runners;
        }
        let _reading = slot.reading.lock().await;
        if let Some(runners) = slot.current(since, self.ttl) {
            return runners;
        }
        let asked = Instant::now();
        let runners = forge.runners().await.map_err(Unread::from);
        slot.keep(asked, runners.clone());
        runners
    }

    /// The runners of `forge` as it has them now. A call that is under way was asked too early and is not shared.
    pub(crate) async fn fresh(&self, forge: &dyn Forge) -> Result<Vec<ForgeRunner>, Unread> {
        let asked = Instant::now();
        let runners = forge.fresh_runners().await?;
        self.slot(forge).keep(asked, Ok(runners.clone()));
        Ok(runners)
    }

    fn slot(&self, forge: &dyn Forge) -> Arc<Slot> {
        let account = forge.account().to_string();
        Arc::clone(lock(&self.slots).entry(account).or_default())
    }
}

#[cfg(test)]
mod tests;
