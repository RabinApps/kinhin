//! What every fake provider shares: it records its calls, and a test can make any of them fail or wait.

use std::collections::{BTreeMap, VecDeque};
use std::sync::{Mutex, MutexGuard, PoisonError};

use kinhin_domain::{CategorizedError, ErrorCategory, Redactor};
use tokio::sync::{oneshot, watch};

/// Locks a fake's state. A test that panicked while holding it has already failed, so the state is used as it is.
pub(crate) fn lock<T>(state: &Mutex<T>) -> MutexGuard<'_, T> {
    state.lock().unwrap_or_else(PoisonError::into_inner)
}

/// One recorded call.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Call<O> {
    /// What was called.
    pub operation: O,
    /// What it was about, such as the instance; empty for a call about nothing in particular.
    pub subject: String,
}

type MakeError<E> = Box<dyn Fn() -> E + Send + Sync>;

/// What the coming calls of one operation do.
struct Plan<E> {
    /// Failures for the next calls, one each.
    next: VecDeque<MakeError<E>>,
    /// Lets this many calls succeed and fails every later one.
    standing: Option<(usize, MakeError<E>)>,
    /// Holds the next call.
    turnstile: Option<Turnstile<E>>,
}

/// The fake's side of a [`ParkedCall`].
struct Turnstile<E> {
    reached: watch::Sender<bool>,
    release: oneshot::Receiver<Result<(), E>>,
}

struct State<O, E> {
    calls: Vec<Call<O>>,
    plans: BTreeMap<O, Plan<E>>,
}

/// The recorded calls of a fake whose operations are `O` and whose errors are `E`, and the plan for the coming ones.
pub struct Control<O, E>(Mutex<State<O, E>>);

impl<O, E> Default for Control<O, E> {
    fn default() -> Self {
        Self(Mutex::new(State {
            calls: Vec::new(),
            plans: BTreeMap::new(),
        }))
    }
}

impl<O: Copy + Ord, E> Control<O, E> {
    /// Makes the next call of `operation` fail; the one after succeeds again. Repeated, it fails as many calls.
    pub fn fail_next(&self, operation: O, error: impl Fn() -> E + Send + Sync + 'static) {
        self.plan(operation, |plan| plan.next.push_back(Box::new(error)));
    }

    /// Makes every call of `operation` fail.
    pub fn fail_always(&self, operation: O, error: impl Fn() -> E + Send + Sync + 'static) {
        self.fail_after(operation, 0, error);
    }

    /// Lets `successes` calls of `operation` succeed and makes every later one fail.
    pub fn fail_after(&self, operation: O, successes: usize, error: impl Fn() -> E + Send + Sync + 'static) {
        self.plan(operation, |plan| plan.standing = Some((successes, Box::new(error))));
    }

    /// Holds the next call of `operation` after it was recorded and before it does anything, until the returned handle
    /// releases it: a test can act in that window without waiting on a clock.
    pub fn park_next(&self, operation: O) -> ParkedCall<E> {
        let (reached, watch_reached) = watch::channel(false);
        let (send_release, release) = oneshot::channel();
        self.plan(operation, |plan| plan.turnstile = Some(Turnstile { reached, release }));
        ParkedCall {
            reached: watch_reached,
            release: send_release,
        }
    }

    /// Every call so far, in order, failed ones included.
    pub fn calls(&self) -> Vec<Call<O>> {
        lock(&self.0).calls.clone()
    }

    /// The subjects of the calls of `operation`, in order.
    pub fn subjects(&self, operation: O) -> Vec<String> {
        let state = lock(&self.0);
        state
            .calls
            .iter()
            .filter(|call| call.operation == operation)
            .map(|call| call.subject.clone())
            .collect()
    }

    /// How many times `operation` was called.
    pub fn count(&self, operation: O) -> usize {
        lock(&self.0)
            .calls
            .iter()
            .filter(|call| call.operation == operation)
            .count()
    }

    /// Records a call.
    pub(crate) fn record(&self, operation: O, subject: &(impl ToString + Sync + ?Sized)) {
        lock(&self.0).calls.push(Call {
            operation,
            subject: subject.to_string(),
        });
    }

    /// Records a call, waits while it is parked, and gives the failure planned for it.
    pub(crate) async fn enter(&self, operation: O, subject: &(impl ToString + Sync + ?Sized)) -> Result<(), E> {
        self.record(operation, subject);
        let turnstile = lock(&self.0)
            .plans
            .get_mut(&operation)
            .and_then(|plan| plan.turnstile.take());
        if let Some(Turnstile { reached, release }) = turnstile {
            reached.send_replace(true);
            // A dropped handle releases the call.
            release.await.unwrap_or(Ok(()))?;
        }
        self.planned(operation)
    }

    fn planned(&self, operation: O) -> Result<(), E> {
        let mut state = lock(&self.0);
        let Some(plan) = state.plans.get_mut(&operation) else {
            return Ok(());
        };
        if let Some(error) = plan.next.pop_front() {
            return Err(error());
        }
        match &mut plan.standing {
            Some((0, error)) => Err(error()),
            Some((successes, _)) => {
                *successes -= 1;
                Ok(())
            }
            None => Ok(()),
        }
    }

    fn plan(&self, operation: O, change: impl FnOnce(&mut Plan<E>)) {
        let mut state = lock(&self.0);
        change(state.plans.entry(operation).or_insert_with(|| Plan {
            next: VecDeque::new(),
            standing: None,
            turnstile: None,
        }));
    }
}

/// A call held by [`Control::park_next`]. Dropping it releases the call.
pub struct ParkedCall<E> {
    reached: watch::Receiver<bool>,
    release: oneshot::Sender<Result<(), E>>,
}

impl<E> ParkedCall<E> {
    /// Waits until the call is made and held.
    pub async fn reached(&mut self) {
        // An error means the fake is gone, and with it the call.
        let _ = self.reached.wait_for(|reached| *reached).await;
    }

    /// Lets the call go on.
    pub fn release(self) {
        drop(self.release);
    }

    /// Makes the call fail, as a cancelled child process would.
    pub fn release_with(self, error: E) {
        // An error means nothing waits for the answer any more.
        let _ = self.release.send(Err(error));
    }
}

/// The error of a fake provider.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
#[error("{message}")]
pub struct FakeError {
    /// What it displays.
    pub message: String,
    /// The kind of problem it stands for.
    pub category: ErrorCategory,
}

impl FakeError {
    /// A runtime failure.
    #[must_use]
    pub fn new(message: impl Into<String>) -> Self {
        Self {
            message: message.into(),
            category: ErrorCategory::Runtime,
        }
    }

    /// A rejected token.
    #[must_use]
    pub fn auth(message: impl Into<String>) -> Self {
        Self {
            message: message.into(),
            category: ErrorCategory::Auth,
        }
    }
}

impl CategorizedError for FakeError {
    fn category(&self) -> ErrorCategory {
        self.category
    }
}

/// A [`Redactor`] that masks nothing, for tests that are not about masking.
#[derive(Clone, Copy, Debug)]
pub struct Unmasked;

impl Redactor for Unmasked {
    fn redact(&self, text: &str) -> String {
        text.to_owned()
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use super::*;

    type Letters = Control<char, FakeError>;

    #[tokio::test]
    async fn calls_are_recorded_in_order_whether_they_fail_or_not() {
        let control = Letters::default();
        control.fail_next('a', || FakeError::new("no"));
        assert_eq!(control.enter('a', &1).await, Err(FakeError::new("no")));
        assert_eq!(control.enter('b', &2).await, Ok(()));
        assert_eq!(control.enter('a', &3).await, Ok(()), "one failure, one call");
        let call = |operation, subject: &str| Call {
            operation,
            subject: subject.to_owned(),
        };
        assert_eq!(control.calls(), [call('a', "1"), call('b', "2"), call('a', "3")]);
        assert_eq!(control.subjects('a'), ["1", "3"]);
        assert_eq!((control.count('a'), control.count('c')), (2, 0));
    }

    #[tokio::test]
    async fn a_standing_failure_starts_after_its_successes_and_does_not_end() {
        let control = Letters::default();
        control.fail_after('a', 1, || FakeError::auth("expired"));
        assert_eq!(control.enter('a', "").await, Ok(()));
        for _ in 0..3 {
            assert_eq!(
                control.enter('a', "").await.unwrap_err().category(),
                ErrorCategory::Auth
            );
        }
        control.fail_always('b', || FakeError::new("down"));
        assert_eq!(control.enter('b', "").await.unwrap_err().to_string(), "down");
    }

    #[tokio::test]
    async fn a_parked_call_waits_until_it_is_released() {
        let control = Arc::new(Letters::default());
        let enter = |control: &Arc<Letters>| {
            let control = Arc::clone(control);
            tokio::spawn(async move { control.enter('a', "x").await })
        };

        let mut parked = control.park_next('a');
        let call = enter(&control);
        parked.reached().await;
        parked.reached().await;
        assert!(!call.is_finished());
        assert_eq!(control.count('a'), 1, "recorded before it is held");
        parked.release();
        assert_eq!(call.await.unwrap(), Ok(()));

        let mut parked = control.park_next('a');
        let call = enter(&control);
        parked.reached().await;
        parked.release_with(FakeError::new("cancelled"));
        assert_eq!(call.await.unwrap(), Err(FakeError::new("cancelled")));
        assert_eq!(control.enter('a', "").await, Ok(()), "only one call is held");
    }

    #[test]
    fn a_state_is_usable_after_a_panic_elsewhere() {
        let state = Mutex::new(1);
        let result = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
            let _guard = state.lock().unwrap();
            panic!("a failing test");
        }));
        assert!(result.is_err() && state.is_poisoned());
        assert_eq!(*lock(&state), 1);
    }

    #[test]
    fn unmasked_changes_nothing() {
        assert_eq!(Unmasked.redact("token"), "token");
    }
}
