//! Work that is done strictly one after another, in the order in which it was asked for.

use tokio_util::sync::{CancellationToken, DropGuard};

/// The line. Lives behind the lock of the state, so that a change of the state and a place in the line are one step.
#[derive(Default)]
pub(super) struct Turns(Option<CancellationToken>);

/// A place in it. The next one comes when this is dropped, however the work ended.
pub(super) struct Turn {
    before: Option<CancellationToken>,
    _done: DropGuard,
}

impl Turns {
    /// The last place.
    pub(super) fn take(&mut self) -> Turn {
        let done = CancellationToken::new();
        Turn {
            before: self.0.replace(done.clone()),
            _done: done.drop_guard(),
        }
    }
}

impl Turn {
    /// Returns once everything before it has ended.
    pub(super) async fn begin(&self) {
        if let Some(before) = &self.before {
            before.cancelled().await;
        }
    }
}
