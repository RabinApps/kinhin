//! Holds the connection of one machine. Ported from `RelayListener.swift` and `RelayListener+Connection.swift`.
//!
//! One task has the socket. It sends what [`Runs`] has for the server and takes in what comes. When the connection breaks
//! it opens another after a pause. It stops for good when the token is not accepted any more, another program took over
//! the machine, or the server needs a newer kinhin; [`RelaySnapshot::problem`] then says so.
//!
//! The engine's calls only change [`Runs`] and never wait for the network.

use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{ForgeListener, Redactor as _, ResourceUsage, RuntimeId, Secret};
use serde_json::json;
use tokio::sync::Notify;
use tokio::task::{JoinHandle, spawn_blocking};
use tokio::time::{Instant, MissedTickBehavior, interval_at};
use tokio_util::sync::CancellationToken;

use super::client::Client;
use super::error::RelayError;
use super::frames::{FinishedRun, Incoming, Item, Outgoing, Refusal, Run, Tag, Waiting};
use super::pools::FleetFacts;
use super::runs::{Placed, Runs};
use super::server::RelayCredentials;
use super::socket::{Ending, Socket};
use crate::ForgeHttp;

/// The longest the server waits for a status.
const LONGEST_BEAT: Duration = Duration::from_secs(30);
/// After so many beats without a word from the server the connection is dead. It answers every beat.
const SILENT_BEATS: u32 = 3;
/// The pause after a failed attempt, which doubles up to the longest.
const FIRST_PAUSE: Duration = Duration::from_secs(1);
const LONGEST_PAUSE: Duration = Duration::from_secs(30);
/// After a connection that worked, machines come back spread over this time and not all at once.
const SPREAD: Duration = Duration::from_secs(10);
/// How many ended jobs are remembered.
const FINISHED_KEPT: usize = 50;
/// The number of the request whose stream has everything: the first of each connection.
const STREAM: &str = "0";
/// What Relay needs when it does not say.
const NEWER: &str = "a newer version";

/// Stores the new token of the machine in place of the old one, or says why it cannot. It may block.
pub type SaveToken = Arc<dyn Fn(&Secret<String>) -> Result<(), String> + Send + Sync>;

/// What a listener needs.
pub struct RelaySettings {
    /// The account, for the log.
    pub account: String,
    /// The machine.
    pub credentials: RelayCredentials,
    /// The version of this kinhin.
    pub version: String,
    /// How often to send a status, at most every 30 seconds. 25 is usual.
    pub beat: Duration,
    /// How long a run may wait for an instance until Relay gets it back. 10 minutes is usual.
    pub claim_limit: Duration,
    /// What the fleet offers now.
    pub facts: Arc<dyn Fn() -> FleetFacts + Send + Sync>,
    /// Where a new token goes.
    pub save_token: SaveToken,
    /// Called when a run waits, or one that waited does not any more.
    pub wake: Arc<dyn Fn() + Send + Sync>,
}

/// Listens to Relay, between `start` and `stop`.
pub struct RelayListener {
    work: Arc<Work>,
    /// Held to put the task there or take it out.
    running: Mutex<Option<Running>>,
}

struct Running {
    stop: CancellationToken,
    task: JoinHandle<()>,
}

/// How a listener is doing.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RelaySnapshot {
    /// Whether there is a connection.
    pub is_connected: bool,
    /// Whether Relay sends no jobs, because somebody paused the machine there.
    pub is_paused: bool,
    /// Who that was.
    pub paused_by: Option<String>,
    /// How many runs wait for an instance.
    pub queued: usize,
    /// How many have one.
    pub running: usize,
    /// The jobs that wait at Relay.
    pub waiting: Waiting,
    /// GitHub's word on the last jobs, the newest last.
    pub finished: Vec<FinishedRun>,
    /// Why there is no connection.
    pub problem: Option<RelayError>,
}

/// What the task and the engine share.
struct Work {
    client: Client,
    settings: RelaySettings,
    /// Held to read or change it.
    state: Mutex<State>,
    /// There is something to send.
    queued: Notify,
}

struct State {
    runs: Runs,
    token: Secret<String>,
    is_paused: bool,
    paused_by: Option<String>,
    waiting: Waiting,
    finished: Vec<FinishedRun>,
    problem: Option<RelayError>,
}

/// How an attempt to connect ended.
enum End {
    /// Another attempt would end the same.
    Lasting(RelayError),
    /// The connection was there, and broke.
    Broken(String),
    /// There was none.
    Unopened(RelayError),
}

/// What the server said on this connection that explains why it closes it.
#[derive(Default)]
struct Complaints {
    refusal: Option<Refusal>,
    minimum: Option<String>,
}

impl RelayListener {
    /// A listener that does nothing yet.
    #[must_use]
    pub fn new(http: ForgeHttp, mut settings: RelaySettings) -> Self {
        settings.beat = settings.beat.min(LONGEST_BEAT);
        let token = settings.credentials.token.clone();
        http.services().redactor.register_secret(token.expose());
        let server = settings.credentials.server.clone();
        let state = State {
            runs: Runs::default(),
            token,
            is_paused: false,
            paused_by: None,
            waiting: Waiting::default(),
            finished: Vec::new(),
            problem: None,
        };
        Self {
            work: Arc::new(Work {
                client: Client { http, server },
                settings,
                state: Mutex::new(state),
                queued: Notify::new(),
            }),
            running: Mutex::default(),
        }
    }

    /// Gives the run that waits longest for `runtime`, or for any, to the instance of `runner`. `None` when none waits.
    /// Asked again for the same runner, it is the same run.
    #[must_use]
    pub fn claim(&self, runner: &str, runtime: Option<RuntimeId>) -> Option<Run> {
        self.work.state().runs.claim(runner, runtime)
    }

    /// The runner works on its run now. Its instance has `cpus` cores and `memory_mb` of memory.
    pub fn runner_started(&self, runner: &str, cpus: u32, memory_mb: u32) {
        let facts = self.work.facts();
        self.work.tell(|runs| runs.started(runner, cpus, memory_mb, &facts));
    }

    /// What the instance of a started runner uses now.
    pub fn record_usage(&self, runner: &str, usage: &ResourceUsage) {
        self.work.state().runs.sample(runner, usage);
    }

    /// The runner is gone: it ended by itself (`succeeded`), it failed, or its instance could not start it. Relay hears it
    /// on the next connection if there is none now. Only the first call for a runner counts.
    pub fn runner_ended(&self, runner: &str, succeeded: bool, message: Option<String>) {
        // It can hold what the runner wrote.
        let redactor = &*self.work.client.http.services().redactor;
        let message = message.map(|message| redactor.redact(&message));
        let facts = self.work.facts();
        self.work.tell(|runs| runs.ended(runner, succeeded, message, &facts));
    }

    /// While `on`, every run that waits or comes goes back to Relay, so that kinhin can quit when the last job ends.
    pub fn set_draining(&self, on: bool) {
        let os = self.work.facts().host.os;
        self.work.tell(|runs| runs.drain(on, os));
        (self.work.settings.wake)();
    }

    /// Sends a status, and hands back what has waited for too long. The listener does it by itself at every beat.
    pub fn beat(&self) {
        self.work.beat();
    }

    /// The machine with the token it has now.
    pub(super) fn credentials(&self) -> RelayCredentials {
        self.work.credentials()
    }

    /// The runs that are here.
    pub(super) fn runs(&self) -> Vec<Placed> {
        self.work.state().runs.all()
    }

    /// How it is doing.
    #[must_use]
    pub fn snapshot(&self) -> RelaySnapshot {
        let state = self.work.state();
        RelaySnapshot {
            is_connected: state.runs.is_connected(),
            is_paused: state.is_paused,
            paused_by: state.paused_by.clone(),
            queued: state.runs.pending(),
            running: state.runs.bound(),
            waiting: state.waiting.clone(),
            finished: state.finished.clone(),
            problem: state.problem.clone(),
        }
    }
}

#[async_trait]
impl ForgeListener for RelayListener {
    /// Returns at once. After it stopped for good, this starts it again.
    async fn start(&self) {
        let mut running = lock(&self.running);
        if running.as_ref().is_some_and(|running| !running.task.is_finished()) {
            return;
        }
        let stop = CancellationToken::new();
        let task = tokio::spawn(Arc::clone(&self.work).run(stop.clone()));
        *running = Some(Running { stop, task });
    }

    /// Tells the server what is left to tell, and closes the connection. Runs that wait go elsewhere then.
    async fn stop(&self) {
        let running = lock(&self.running).take();
        if let Some(Running { stop, task }) = running {
            stop.cancel();
            if let Err(error) = task.await {
                self.work
                    .client
                    .http
                    .services()
                    .log
                    .error("relay", &format!("the listener failed: {error}"));
            }
            self.work.state().runs.forget_pending();
        }
    }
}

impl Work {
    async fn run(self: Arc<Self>, stop: CancellationToken) {
        let mut failures = 0;
        while let Some(end) = self.attempt(&stop).await {
            let why = match end {
                End::Lasting(problem) => return self.give_up(problem),
                End::Broken(why) => {
                    failures = 0;
                    why
                }
                End::Unopened(problem) => {
                    failures += 1;
                    let why = problem.to_string();
                    self.state().problem = Some(problem);
                    why
                }
            };
            let pacer = &self.client.http.services().pacer;
            let pause = pause(failures, pacer.jitter());
            self.warn(&format!(
                "disconnected ({why}); retrying in {:.1} s",
                pause.as_secs_f64()
            ));
            stop.run_until_cancelled(pacer.pause(pause)).await;
        }
    }

    /// Connects once, and stays until that ends. `None` when kinhin ended it.
    async fn attempt(&self, stop: &CancellationToken) -> Option<End> {
        let checked = stop.run_until_cancelled(self.client.check_version(&self.settings.version));
        if let Err(problem) = checked.await? {
            return Some(End::Lasting(problem));
        }
        let facts = self.facts();
        let credentials = self.credentials();
        let Some(connect) = facts.connect(&credentials.machine_id, &self.settings.version) else {
            return Some(End::Unopened(RelayError::NoPools));
        };
        let opened = stop.run_until_cancelled(Socket::open(&self.client.http, &credentials));
        let mut socket = match opened.await? {
            Ok(socket) => socket,
            Err(ending) => {
                let lasting = self.lasting(&ending, Complaints::default());
                let why = || RelayError::Unreachable(self.client.masked(&ending.to_string()));
                return Some(lasting.map_or_else(|| End::Unopened(why()), End::Lasting));
            }
        };
        {
            let mut state = self.state();
            state.problem = None;
            state.runs.connected(Outgoing::request(Tag::Connect, connect), &facts);
        }
        self.info(&format!("account '{}' online; waiting for jobs", self.settings.account));
        let mut complaints = Complaints::default();
        let ending = self.converse(&mut socket, &mut complaints, stop).await;
        self.state().runs.disconnected();
        let Some(ending) = ending else {
            socket.close(self.settings.beat).await;
            return None;
        };
        let lasting = self.lasting(&ending, complaints);
        Some(lasting.map_or_else(|| End::Broken(ending.to_string()), End::Lasting))
    }

    /// Sends and receives until the connection ends, or `None` when kinhin ends it.
    async fn converse(
        &self,
        socket: &mut Socket,
        complaints: &mut Complaints,
        stop: &CancellationToken,
    ) -> Option<Ending> {
        let mut beats = interval_at(Instant::now() + self.settings.beat, self.settings.beat);
        beats.set_missed_tick_behavior(MissedTickBehavior::Delay);
        let mut next_id = 0;
        let mut silent = 0;
        loop {
            if let Err(ending) = self.send_all(socket, &mut next_id).await {
                return Some(ending);
            }
            tokio::select! {
                biased;
                () = stop.cancelled() => {
                    // What cannot be sent now is lost with the process.
                    let _ = self.send_all(socket, &mut next_id).await;
                    return None;
                }
                received = socket.receive() => {
                    silent = 0;
                    match received {
                        Ok(text) => self.take_in(text.as_deref(), complaints).await,
                        Err(ending) => return Some(ending),
                    }
                }
                () = self.queued.notified() => {}
                _ = beats.tick() => {
                    if silent == SILENT_BEATS {
                        return Some(Ending::Dropped("the server fell silent".to_owned()));
                    }
                    silent += 1;
                    self.beat();
                }
            }
        }
    }

    async fn send_all(&self, socket: &mut Socket, next_id: &mut u64) -> Result<(), Ending> {
        // The lock is not held while it sends.
        let next = || self.state().runs.next_outgoing();
        while let Some(outgoing) = next() {
            let text = outgoing.encode(*next_id);
            *next_id += u64::from(matches!(outgoing, Outgoing::Request { .. }));
            if let Err(ending) = socket.send(text, self.settings.beat).await {
                self.state().runs.put_back(outgoing);
                return Err(ending);
            }
        }
        Ok(())
    }

    fn beat(&self) {
        let facts = self.facts();
        let now = self.client.http.services().clock.elapsed();
        self.tell(|runs| {
            runs.give_up_waiting(now, self.settings.claim_limit);
            runs.say(Outgoing::Ping);
            runs.say_status(&facts);
        });
    }

    /// Takes in one message.
    async fn take_in(&self, text: Option<&str>, complaints: &mut Complaints) {
        let Some(text) = text else {
            return;
        };
        match Incoming::read(text) {
            None => self.warn("skipped a message that is not of the protocol"),
            Some(Incoming::Chunk { request, items, unread }) if request == STREAM => {
                if unread > 0 {
                    self.warn(&format!(
                        "skipped {unread} of the server's items that kinhin could not read"
                    ));
                }
                for item in items {
                    self.handle(item, complaints).await;
                }
                // Last, so that the server sends no faster than kinhin takes in.
                self.state().runs.say(Outgoing::Ack(request));
            }
            Some(Incoming::Exit {
                request,
                refusal: Some(refusal),
            }) => {
                self.warn(&format!(
                    "the server refused a request: {}: {}",
                    refusal.code, refusal.message
                ));
                let refusal = (request == STREAM).then_some(refusal);
                complaints.refusal = refusal.or(complaints.refusal.take());
            }
            Some(Incoming::Exit { request, .. }) if request == STREAM => self.warn("the server ended the job stream"),
            Some(Incoming::Chunk { .. } | Incoming::Exit { .. } | Incoming::Pong) => {}
            Some(Incoming::Unknown(tag)) => self.info(&format!("skipped a '{tag}' message that kinhin does not know")),
        }
    }

    async fn handle(&self, item: Item, complaints: &mut Complaints) {
        match item {
            Item::Run(run) => self.accept(run),
            Item::Refused { route_id, why } => {
                self.warn(&format!("turned down job {route_id}: {why}"));
                self.state().runs.refuse(route_id, why);
            }
            Item::Paused { paused, by, message } => {
                let usual = if paused { "paused: no new jobs" } else { "resumed" };
                self.info(if message.is_empty() { usual } else { &message });
                let mut state = self.state();
                state.is_paused = paused;
                state.paused_by = by;
            }
            Item::Waiting(waiting) => self.state().waiting = waiting,
            Item::Finished(run) => {
                self.info(&format!("job {}: {}", run.route_id, run.conclusion));
                let mut state = self.state();
                state.finished.push(run);
                let surplus = state.finished.len().saturating_sub(FINISHED_KEPT);
                state.finished.drain(..surplus);
            }
            Item::Token(token) => self.rotate(token).await,
            Item::UpgradeRequired { minimum, message } => {
                self.warn(&format!("Kinhin Relay needs kinhin {minimum} or later. {message}"));
                complaints.minimum = Some(minimum);
            }
            Item::Unknown(kind) => self.info(&format!("skipped a '{kind}' item that kinhin does not know")),
        }
    }

    fn accept(&self, run: Run) {
        let services = self.client.http.services();
        services.redactor.register_registration_secret(run.jit_config.expose());
        if let Some(token) = &run.token {
            services.redactor.register_registration_secret(token.expose());
        }
        let facts = self.facts();
        let text = format!("job {} came for {}", run.route_id, run.pool_id);
        let is_queued = self.state().runs.accept(run, &facts, services.clock.elapsed());
        self.info(&format!("{text}: {}", if is_queued { "queued" } else { "not taken" }));
        if is_queued {
            (self.settings.wake)();
        }
    }

    /// Saves the new token first: once the server hears that, the old one stops working.
    async fn rotate(&self, token: Secret<String>) {
        self.client.http.services().redactor.register_secret(token.expose());
        let (save, new) = (Arc::clone(&self.settings.save_token), token.clone());
        let saved = spawn_blocking(move || save(&new)).await;
        match saved.unwrap_or_else(|error| Err(error.to_string())) {
            Ok(()) => {
                let mut state = self.state();
                state.token = token;
                state.runs.say(Outgoing::request(Tag::TokenSaved, json!({})));
            }
            Err(why) => self.warn(&format!(
                "could not save the machine's new token ({why}); keeping the old one"
            )),
        }
    }

    /// What no further attempt would change: 4001 to 4003 and a refused protocol. A time-out (4000) and a broken
    /// connection pass.
    fn lasting(&self, ending: &Ending, complaints: Complaints) -> Option<RelayError> {
        let Complaints { refusal, minimum } = complaints;
        let outdated = || RelayError::UpdateRequired {
            minimum: minimum.unwrap_or_else(|| NEWER.to_owned()),
            current: self.settings.version.clone(),
        };
        match ending {
            Ending::Unauthorized | Ending::Closed(4001, _) => Some(RelayError::Revoked),
            Ending::Closed(4002, _) => Some(RelayError::Replaced),
            Ending::Closed(4003, _) => Some(outdated()),
            Ending::Closed(1008, reason) => Some(match refusal {
                Some(refusal) if refusal.code == "upgrade_required" => outdated(),
                Some(refusal) => RelayError::Rejected(self.client.masked(&refusal.message)),
                None if reason.is_empty() => RelayError::Rejected(self.client.masked("protocol error")),
                None => RelayError::Rejected(self.client.masked(reason)),
            }),
            Ending::Closed(..) | Ending::Dropped(_) => None,
        }
    }

    fn give_up(&self, problem: RelayError) {
        let text = format!("account '{}': {problem}", self.settings.account);
        self.client.http.services().log.error("relay", &text);
        {
            let mut state = self.state();
            state.problem = Some(problem);
            state.runs.forget_pending();
        }
        (self.settings.wake)();
    }

    fn info(&self, text: &str) {
        self.client.http.services().log.info("relay", text);
    }

    fn warn(&self, text: &str) {
        self.client.http.services().log.warn("relay", text);
    }

    fn credentials(&self) -> RelayCredentials {
        RelayCredentials {
            token: self.state().token.clone(),
            ..self.settings.credentials.clone()
        }
    }

    fn facts(&self) -> FleetFacts {
        (self.settings.facts)()
    }

    /// Changes the runs and has the task send what follows from it.
    fn tell(&self, change: impl FnOnce(&mut Runs)) {
        change(&mut self.state().runs);
        self.queued.notify_one();
    }

    fn state(&self) -> MutexGuard<'_, State> {
        lock(&self.state)
    }
}

/// How long to wait after `failures` attempts in a row that opened no connection, or after one that broke. `jitter` is from
/// 0 up to 1.
fn pause(failures: u32, jitter: f64) -> Duration {
    let Some(doublings) = failures.checked_sub(1) else {
        return SPREAD.mul_f64(jitter);
    };
    let pause = FIRST_PAUSE.saturating_mul(2_u32.saturating_pow(doublings));
    pause.min(LONGEST_PAUSE).mul_f64(0.75 + jitter * 0.5)
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

#[cfg(test)]
mod tests {
    use super::*;

    // RelayListenerTests.testBackoffGrowsAndIsCapped
    #[test]
    fn the_pauses_grow_up_to_a_limit() {
        for (failures, jitter, milliseconds) in [
            (0, 0.0, 0),
            (0, 0.5, 5000),
            (1, 0.0, 750),
            (1, 0.5, 1000),
            (3, 0.5, 4000),
            (20, 0.5, 30_000),
            (u32::MAX, 1.0, 37_500),
        ] {
            assert_eq!(
                pause(failures, jitter),
                Duration::from_millis(milliseconds),
                "{failures} {jitter}"
            );
        }
    }
}
