//! Listens for the jobs of one scale set. Ported from `GitHubScaleSetListener.swift` and its extensions.
//!
//! One task holds the session: it opens it, waits for a message, takes that in, acquires jobs, takes the message out of the
//! queue and waits again. When something fails it opens the session again after a pause that grows.
//!
//! A job is acquired only while the fleet has a runner for it ([`Listener::offer`]), and an offer that comes at another
//! time is kept until then. So a paused fleet, or one that stops, holds no job that another could run. The messages are
//! taken out of the queue last: what a crash cuts short comes again. What was acquired before a crash is in the count that
//! GitHub sends with the next session, so the next engine starts a runner for it.

use std::collections::BTreeSet;
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{ForgeJob, ForgeListener, Secret, counted};
use tokio::sync::{oneshot, watch};
use tokio::task::{JoinHandle, spawn_blocking};
use tokio::time::timeout;
use tokio_util::sync::CancellationToken;

use super::endpoint::SessionId;
use super::error::ScaleSetError;
use super::failures::Failures;
use super::jobs::Jobs;
use super::models::{Message, Statistics};
use super::service::{Service, Session};
use super::store::SessionStore;
use crate::Error;

/// The wait between two messages, when there is none.
const POLL_PAUSE: Duration = Duration::from_secs(2);
/// What to say when somebody keeps the other session alive.
const HELD_ELSEWHERE: &str = "scale-set session refresh failed: GitHub still holds a session for this scale set that \
    kinhin has no record of — another kinhin instance (or an earlier run on another machine) is using it. It frees up on \
    its own within a few minutes once that instance stops; nothing needs to be re-created.";

/// Called when other jobs wait than before.
pub(super) type Wake = Arc<dyn Fn() + Send + Sync>;

/// Listens to one scale set, between `start` and `stop`.
pub(super) struct Listener {
    work: Arc<Work>,
    /// Held to put the task there or take it out.
    running: Mutex<Option<Running>>,
}

struct Running {
    stop: CancellationToken,
    task: JoinHandle<()>,
}

/// What the task and the forge share.
struct Work {
    service: Arc<Service>,
    name: String,
    group: String,
    store: SessionStore,
    /// How long what is under way may take after `stop`.
    grace: Duration,
    /// How many jobs the fleet can run at once.
    slots: watch::Sender<usize>,
    /// The scale set's number. Held while it is asked for, so that it is made once.
    id: tokio::sync::Mutex<Option<i64>>,
    /// Held to read or change it.
    state: Mutex<State>,
}

struct State {
    jobs: Jobs,
    /// Why nobody knows which jobs wait.
    problem: Option<String>,
    wake: Wake,
}

impl Listener {
    pub(super) fn new(
        service: Arc<Service>,
        name: String,
        group: String,
        store: SessionStore,
        grace: Duration,
    ) -> Self {
        let state = State {
            jobs: Jobs::default(),
            problem: Some(ScaleSetError::NotListening.to_string()),
            wake: Arc::new(|| {}),
        };
        Self {
            work: Arc::new(Work {
                service,
                name,
                group,
                store,
                grace,
                slots: watch::Sender::new(0),
                id: tokio::sync::Mutex::default(),
                state: Mutex::new(state),
            }),
            running: Mutex::default(),
        }
    }

    /// Lets it acquire jobs until the scale set has `slots` of them, running ones included.
    pub(super) fn offer(&self, slots: usize) {
        let change = |offered: &mut usize| std::mem::replace(offered, slots) != slots;
        self.work.slots.send_if_modified(change);
    }

    pub(super) fn notify(&self, wake: Wake) {
        self.work.state().wake = wake;
    }

    /// The jobs that need a runner or have one.
    pub(super) fn jobs(&self) -> Result<Vec<ForgeJob>, String> {
        let repository = self.work.service.account().client().credentials().repository();
        let state = self.work.state();
        match &state.problem {
            Some(problem) => Err(problem.clone()),
            None => Ok(state.jobs.list(repository)),
        }
    }

    pub(super) fn finished(&self, names: &[String]) -> BTreeSet<String> {
        self.work.state().jobs.finished(names)
    }

    /// What the runner `name` starts with.
    pub(super) async fn jit_config(&self, name: &str) -> Result<Secret<String>, Error> {
        let set = self.work.id().await?;
        let config = self.work.service.jit_config(set, name).await;
        if matches!(config, Err(Error::NotFound { .. })) {
            // Somebody deleted the scale set.
            self.work.forget_id().await;
        }
        config.map_err(|error| ScaleSetError::Jit(Box::new(error)).into())
    }
}

#[async_trait]
impl ForgeListener for Listener {
    /// Returns when the session is open, or the first attempt has failed. Others follow.
    async fn start(&self) {
        let (tried, first_try) = oneshot::channel();
        {
            let mut running = lock(&self.running);
            if running.is_some() {
                return;
            }
            let stop = CancellationToken::new();
            let task = tokio::spawn(Arc::clone(&self.work).run(stop.clone(), tried));
            *running = Some(Running { stop, task });
        }
        // An error is the end of the task.
        let _ = first_try.await;
    }

    /// Returns when the session is deleted, so that another engine can open one.
    async fn stop(&self) {
        let running = lock(&self.running).take();
        if let Some(Running { stop, task }) = running {
            stop.cancel();
            if let Err(error) = task.await {
                self.work.warn(&format!("the listener failed: {error}"));
            }
            self.work.set_problem(&ScaleSetError::NotListening);
        }
    }
}

/// Why a session is not listened to any more.
enum End {
    Stopped,
    Failed(Error),
}

impl Work {
    async fn run(self: Arc<Self>, stop: CancellationToken, tried: oneshot::Sender<()>) {
        let mut tried = Some(tried);
        let mut failures = Failures::default();
        let mut session = None::<Session>;
        while !stop.is_cancelled() {
            let error = match self.finish(&stop, self.open(session.as_ref())).await {
                Ok(opened) => {
                    let opened = session.insert(opened);
                    // Whoever waits for the first attempt may have left.
                    drop(tried.take());
                    self.listen(opened, &mut failures, &stop).await
                }
                Err(end) => end,
            };
            drop(tried.take());
            let End::Failed(error) = error else {
                break;
            };
            failures.note(&error);
            self.report(&error, &failures).await;
            let pause = failures.pause(&error, self.service.services().now());
            let pause = self.service.services().pacer.pause(pause);
            stop.run_until_cancelled(pause).await;
        }
        if let Some(session) = session {
            self.close(&session).await;
        }
    }

    /// Does `work` to its end, or until some time after `stop`. A session that GitHub has opened is so not lost, and a job
    /// that was acquired is recorded.
    async fn finish<T>(
        &self,
        stop: &CancellationToken,
        work: impl Future<Output = Result<T, Error>> + Send,
    ) -> Result<T, End> {
        let overdue = async {
            stop.cancelled().await;
            tokio::time::sleep(self.grace).await;
        };
        tokio::select! {
            biased;
            done = work => done.map_err(End::Failed),
            () = overdue => Err(End::Stopped),
        }
    }

    /// Goes on with the session there was, `last` or the one that an earlier run left behind. When GitHub has dropped that,
    /// opens another.
    async fn open(&self, last: Option<&Session>) -> Result<Session, Error> {
        let set = self.id().await?;
        let known = if let Some(session) = last {
            Some(session.id.clone())
        } else {
            let record = self.on_disk(SessionStore::load).await.flatten();
            let record = record.filter(|record| record.scale_set_id == set);
            record.and_then(|record| SessionId::new(record.session_id))
        };
        let kept = match known {
            Some(known) => self.refreshed(set, &known).await?,
            None => None,
        };
        let mut session = if let Some(session) = kept {
            session
        } else {
            let session = self.service.open_session(set).await?;
            self.state().jobs.restart();
            session
        };
        let (id, owner) = (session.id.as_str().to_owned(), self.service.owner().to_owned());
        self.on_disk(move |store| store.save(set, id, owner)).await;
        if session.statistics.is_none() {
            session.statistics = self.service.statistics(set).await?;
        }
        let text = format!("session {} established; listening for jobs", session.id.as_str());
        self.service.services().log.info("scaleset", &text);
        self.change(|state| {
            state.problem = None;
            state.count(session.statistics);
        });
        Ok(session)
    }

    /// The session `known` with a new token; `None` when GitHub has dropped it, for which it also says 400, or gave it to
    /// somebody else.
    async fn refreshed(&self, set: i64, known: &SessionId) -> Result<Option<Session>, Error> {
        match self.service.refresh_session(set, known).await {
            Err(
                Error::NotFound { .. }
                | Error::Http { status: 400, .. }
                | Error::ScaleSet(ScaleSetError::Conflict | ScaleSetError::Service(_)),
            ) => Ok(None),
            refreshed => refreshed.map(Some),
        }
    }

    /// Takes in one message after another.
    async fn listen(&self, session: &mut Session, failures: &mut Failures, stop: &CancellationToken) -> End {
        let mut last = None;
        loop {
            match self.next(session, last, stop).await {
                Ok(message) => last = message.or(last),
                Err(end) => return end,
            }
            *failures = Failures::default();
        }
    }

    /// Waits for the message after `last` and takes it in. Returns its number, or `None` when there was none.
    async fn next(
        &self,
        session: &mut Session,
        last: Option<i64>,
        stop: &CancellationToken,
    ) -> Result<Option<i64>, End> {
        let mut slots = self.slots.subscribe();
        let offered = *slots.borrow_and_update();
        // Some that were offered may have a runner now.
        self.finish(stop, self.acquire(session, offered)).await?;
        let polled = tokio::select! {
            biased;
            () = stop.cancelled() => return Err(End::Stopped),
            // GitHub has to know at once. What it sent meanwhile it sends again.
            _ = slots.changed() => return Ok(None),
            polled = self.service.next_message(session, last, offered) => polled,
        };
        match polled {
            Ok(Some(message)) => {
                let id = message.id;
                self.finish(stop, self.take_in(session, message, offered)).await?;
                Ok(Some(id))
            }
            Ok(None) => {
                let count = async {
                    self.recount(session).await;
                    Ok(())
                };
                self.finish(stop, count).await?;
                self.rest(stop).await
            }
            Err(error) if is_expired(&error) => {
                self.finish(stop, self.refresh(session)).await?;
                self.rest(stop).await
            }
            Err(Error::Network { source, .. }) if source.is_timeout() => self.rest(stop).await,
            Err(error) => Err(End::Failed(error)),
        }
    }

    async fn rest(&self, stop: &CancellationToken) -> Result<Option<i64>, End> {
        let pause = self.service.services().pacer.pause(POLL_PAUSE);
        stop.run_until_cancelled(pause).await.map(|()| None).ok_or(End::Stopped)
    }

    async fn take_in(&self, session: &mut Session, message: Message, slots: usize) -> Result<(), Error> {
        let Message {
            id,
            statistics,
            events,
            unknown,
        } = message;
        let log = &self.service.services().log;
        if unknown > 0 {
            let parts = counted(unknown, "part", "parts");
            self.warn(&format!("message {id} has {parts} that kinhin does not know; skipped"));
        }
        if !events.is_empty() {
            let kinds = events
                .iter()
                .map(|event| format!("{:?}#{}", event.kind, event.request.0));
            log.info(
                "scaleset",
                &format!("message {id}: {}", kinds.collect::<Vec<_>>().join(", ")),
            );
        }
        self.change(|state| {
            for event in events {
                state.jobs.note(event);
            }
            state.count(statistics);
        });
        self.acquire(session, slots).await?;
        let deleted = self.service.delete_message(session, id).await;
        match deleted {
            Err(error) if is_expired(&error) => {
                self.refresh(session).await?;
                self.service.delete_message(session, id).await
            }
            deleted => deleted,
        }
    }

    /// Takes on the offered jobs that `slots` leaves room for.
    async fn acquire(&self, session: &mut Session, slots: usize) -> Result<(), Error> {
        let wanted = self.state().jobs.takeable(slots);
        if wanted.is_empty() {
            return Ok(());
        }
        let acquired = match self.service.acquire(session, &wanted).await {
            Err(error) if is_expired(&error) => {
                self.refresh(session).await?;
                self.service.acquire(session, &wanted).await?
            }
            acquired => acquired?,
        };
        let available = counted(wanted.len(), "available job", "available jobs");
        let text = format!("acquired {} of {available}", acquired.len());
        self.service.services().log.info("scaleset", &text);
        self.change(|state| state.jobs.acquired(&wanted, &acquired));
        Ok(())
    }

    /// Gets a new token for the queue.
    async fn refresh(&self, session: &mut Session) -> Result<(), Error> {
        *session = self.service.refresh_session(session.set, &session.id).await?;
        self.change(|state| state.count(session.statistics));
        Ok(())
    }

    /// Reads the count, which comes with messages otherwise. Without an answer the last one stays.
    async fn recount(&self, session: &Session) {
        match self.service.statistics(session.set).await {
            Ok(statistics) => self.change(|state| state.count(statistics)),
            Err(error) => self.warn(&format!(
                "statistics refresh failed; serving the last known ones: {error}"
            )),
        }
    }

    async fn close(&self, session: &Session) {
        let delete = self.service.delete_session(session);
        match timeout(self.grace, delete).await {
            Ok(Ok(()) | Err(Error::NotFound { .. })) => {
                self.on_disk(SessionStore::clear).await;
            }
            // Its record stays, so that the next start can go on with it.
            Ok(Err(error)) => self.warn(&format!("could not delete the session: {error}")),
            Err(_) => self.warn("could not delete the session: GitHub did not answer in time"),
        }
    }

    async fn on_disk<T: Send + 'static>(&self, work: impl FnOnce(&SessionStore) -> T + Send + 'static) -> Option<T> {
        let store = self.store.clone();
        spawn_blocking(move || work(&store)).await.ok()
    }

    /// The number of the scale set, which is made when it is not there.
    async fn id(&self) -> Result<i64, Error> {
        let mut id = self.id.lock().await;
        if let Some(id) = *id {
            return Ok(id);
        }
        let found = self.service.ensure(&self.name, &self.group).await;
        let found = found.map_err(|error| ScaleSetError::Id(Box::new(error)))?;
        let name = &self.name;
        let text = format!("scale set '{name}' (id {found}) ready — use `runs-on: {name}`");
        self.service.services().log.info("scaleset", &text);
        *id = Some(found);
        Ok(found)
    }

    async fn forget_id(&self) {
        *self.id.lock().await = None;
    }

    async fn report(&self, error: &Error, failures: &Failures) {
        let problem = ScaleSetError::Listener(if failures.are_lasting_conflicts() {
            HELD_ELSEWHERE.to_owned()
        } else {
            error.to_string()
        });
        self.warn(&format!("listening failed: {problem}"));
        self.set_problem(&problem);
        if matches!(error, Error::NotFound { .. }) {
            self.forget_id().await;
        }
    }

    fn set_problem(&self, problem: &ScaleSetError) {
        self.change(|state| state.problem = Some(problem.to_string()));
    }

    fn warn(&self, text: &str) {
        self.service
            .services()
            .log
            .warn("scaleset", &format!("{}: {text}", self.name));
    }

    /// Changes the state and has the fleet look at it.
    fn change(&self, change: impl FnOnce(&mut State)) {
        let mut state = self.state();
        change(&mut state);
        let wake = Arc::clone(&state.wake);
        drop(state);
        wake();
    }

    fn state(&self) -> MutexGuard<'_, State> {
        lock(&self.state)
    }
}

impl State {
    fn count(&mut self, statistics: Option<Statistics>) {
        if let Some(statistics) = statistics {
            self.jobs.count(statistics);
        }
    }
}

fn is_expired(error: &Error) -> bool {
    matches!(error, Error::ScaleSet(ScaleSetError::TokenExpired))
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}
