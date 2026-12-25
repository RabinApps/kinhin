//! The daemon from its start to its end. `Daemon.run` and `Daemon.serve`, and for a fleet without a daemon
//! `RunCommands.start`.

mod terminal;

use std::future::Future;
use std::path::PathBuf;
use std::pin::pin;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::log::{Log, LogWriter};
use kinhin_core::os::Os;
use kinhin_core::paths::{Migration, Paths, prepare_support_directories};
use tokio::task::{JoinHandle, JoinSet, spawn_blocking};
use tokio::time::{Instant, timeout};
use tokio_util::sync::CancellationToken;

use crate::alerting::tell_webhooks;
use crate::bench::Benchmarks;
use crate::cache_sweep::Sweep;
use crate::dispatch::date;
use crate::handoff::Handoff;
use crate::machine_jobs::MachineJobs;
use crate::service::{Service, Work};
use crate::tasks::Tasks;
use crate::{Client, DaemonLock, Error, Limits, Listen, Server, Stopped, Workshop, bind, lock_path, socket_path};

pub use terminal::{Terminal, TerminalError};

/// How long the calls that run may take to finish once the daemon has to end.
const CALLS_END: Duration = Duration::from_secs(10);
/// How long the engine may take after them to let go of the instances: it finishes the teardowns that are under way. The
/// tasks have as long to end, from the moment that the calls do. Both
/// together stay below the 20 seconds after which launchd kills a service. Whatever is cut off is in `fleet.json`, and the
/// next daemon goes on with it.
const DETACH: Duration = Duration::from_secs(8);
/// How long the last telemetry always has. What a collector does not take in time is lost.
const LAST_WORDS: Duration = Duration::from_secs(1);

/// Where the daemon's clients come in.
#[async_trait]
pub trait Doorway: Send + Sync {
    /// A client of the daemon that is there, if there is one.
    fn client(&self) -> Client;

    /// Takes connections from now on.
    ///
    /// # Errors
    /// Those of [`bind`].
    async fn open(&self) -> Result<Box<dyn Listen>, Error>;
}

/// The daemon's socket.
pub struct SocketDoorway {
    os: Arc<dyn Os>,
    path: PathBuf,
}

impl SocketDoorway {
    /// The socket among `paths`.
    pub fn new(os: Arc<dyn Os>, paths: &Paths) -> Self {
        Self {
            os,
            path: socket_path(paths),
        }
    }
}

#[async_trait]
impl Doorway for SocketDoorway {
    fn client(&self) -> Client {
        Client::new(&self.path)
    }

    async fn open(&self) -> Result<Box<dyn Listen>, Error> {
        bind(Arc::clone(&self.os), &self.path).await
    }
}

/// A daemon that has not started yet.
pub struct Daemon {
    /// Makes its engine. Its log is the daemon's.
    pub workshop: Workshop,
    /// Writes that log.
    pub writer: LogWriter,
    /// Where its clients come in.
    pub doorway: Arc<dyn Doorway>,
    /// The version it reports.
    pub version: String,
}

impl Daemon {
    /// Runs the fleet and answers calls until `ended` is done. Then it takes no more calls, finishes the ones that run,
    /// leaves the instances alone for the next daemon, and writes out the log.
    ///
    /// A config or token that is missing or wrong does not end it: the status says what is in the way, and a call that may
    /// have changed it tries again.
    ///
    /// Do not drop this future: what it started would go on with nobody waiting for it.
    ///
    /// # Errors
    /// When another daemon runs, or the RPC cannot be served.
    pub async fn run(self, ended: impl Future<Output = ()> + Send) -> Result<(), Error> {
        let Self {
            workshop,
            writer,
            doorway,
            version,
        } = self;
        let log = workshop.log.clone();
        let writing = open_log(&workshop, writer);
        let stop = CancellationToken::new();
        let result = {
            let mut serving = pin!(serve(workshop, &*doorway, version, stop.clone()));
            tokio::select! {
                result = &mut serving => result,
                () = ended => {
                    log.info("daemon", "asked to end; the instances stay for the next daemon");
                    stop.cancel();
                    serving.await
                }
            }
        };
        close_log(&log, writing).await;
        result
    }
}

/// Prepares the folders and starts to write the log to its file.
fn open_log(workshop: &Workshop, mut writer: LogWriter) -> JoinHandle<()> {
    let Workshop { os, paths, log, .. } = workshop;
    let prepared = prepare_support_directories(&**os, paths);
    writer.log_to_directory(Arc::clone(os), &paths.logs());
    let writing = spawn_blocking(|| writer.run());
    match prepared.migration {
        Migration::NotNeeded => {}
        Migration::Moved => log.info(
            "paths",
            "moved the support directory of an older version to its new name",
        ),
        Migration::Failed(error) => {
            let text = format!("could not move the support directory of an older version: {error}");
            log.warn("paths", &text);
        }
    }
    for warning in prepared.warnings {
        log.warn("paths", &warning.to_string());
    }
    writing
}

/// The daily sweep of the cache that `look` finds. `what` is it for the log, and `marker` the file that says when it was.
fn sweep<L>(workshop: &Workshop, what: &'static str, marker: &str, look: L) -> Sweep<L> {
    Sweep {
        what,
        look,
        os: Arc::clone(&workshop.os),
        clock: Arc::clone(&workshop.clock),
        log: workshop.log.clone(),
        marker: workshop.paths.state().join(marker),
    }
}

/// Starts what clears up now and then, until `end` is cancelled.
fn start_sweeping(workshop: &Workshop, service: &Arc<Service>, end: &CancellationToken) -> JoinSet<()> {
    let mut sweeping = JoinSet::new();
    let look = Arc::clone(service);
    let pulled = sweep(workshop, "Tart's OCI cache", "tart-cache-sweep", move || {
        look.pulled_images()
    });
    sweeping.spawn(pulled.run(end.clone()));
    let look = Arc::clone(service);
    let downloads = sweep(workshop, "the toolchain cache", "toolchain-cache-sweep", move || {
        look.toolchain_downloads()
    });
    sweeping.spawn(downloads.run(end.clone()));
    let (look, end) = (Arc::clone(service), end.clone());
    sweeping.spawn(async move {
        end.run_until_cancelled(look.clear_up_benchmarks()).await;
    });
    sweeping
}

/// Writes out the log. Nothing is left to say when that breaks down: it is where one would say it.
async fn close_log(log: &Log, writing: JoinHandle<()>) {
    log.close();
    drop(writing.await);
}

/// Takes the lock that lets one engine look after this host's instances.
async fn become_the_only_one(workshop: &Workshop, daemon: &Client) -> Result<DaemonLock, Error> {
    let lock = DaemonLock::acquire(&*workshop.os, &lock_path(&workshop.paths))?;
    // A daemon from before the lock existed still answers on the socket.
    if daemon.is_alive().await {
        return Err(Error::AlreadyServing(socket_path(&workshop.paths)));
    }
    Ok(lock)
}

async fn serve(
    workshop: Workshop,
    doorway: &dyn Doorway,
    version: String,
    stop: CancellationToken,
) -> Result<(), Error> {
    let log = workshop.log.clone();
    let _lock = become_the_only_one(&workshop, &doorway.client())
        .await
        .inspect_err(|error| log.error("daemon", &format!("not starting: {error}")))?;
    // A clock that shows an impossible date also keeps the engine from being made, which says so.
    let handoff = date(workshop.clock.wall())
        .ok()
        .and_then(|now| Handoff::take(&*workshop.os, workshop.paths.support(), now, &log));
    let socket = socket_path(&workshop.paths);
    // Whatever ends the daemon ends them, also when it cannot be reached.
    let end_tasks = stop.child_token();
    let (tasks, tasks_end) = Tasks::start(&workshop, end_tasks.clone());
    let (clock, redactor) = (Arc::clone(&workshop.clock), Arc::clone(&workshop.redactor));
    let jobs = MachineJobs::new(log.clone(), clock, redactor, stop.child_token());
    let benchmarks = Benchmarks::new(
        log.clone(),
        Arc::clone(&workshop.clock),
        Arc::clone(&workshop.redactor),
        stop.child_token(),
    );
    let work = Work {
        tasks: tasks.clone(),
        jobs: jobs.clone(),
        benchmarks: benchmarks.clone(),
        stop: stop.clone(),
    };
    let service = Service::new(workshop.clone(), work, doorway.client(), handoff, version.clone());
    let service = Arc::new(service);
    let look = Arc::clone(&service);
    let mut telling = tell_webhooks(&workshop, move || look.situation()).await;
    let mut telling_of_tasks = tell_webhooks(&workshop, move || tasks.situation()).await;
    // The start can take long, with forges that do not answer. The end of the daemon does not wait for it: letting go of
    // the instances ends it.
    let _ = stop.run_until_cancelled(service.open()).await;
    // Not before the fleet had its chance to start: the first look comes at once.
    let mut sweeping = start_sweeping(&workshop, &service, &end_tasks);
    let served = match doorway.open().await {
        Ok(listener) => {
            log.info("daemon", &format!("serving RPC on {}", socket.display()));
            let limits = Limits {
                shutdown: CALLS_END,
                ..Limits::default()
            };
            let server = Server::new(service.clone(), log.clone(), version).with_limits(limits);
            Ok(server.serve(listener, stop).await)
        }
        Err(error) => {
            log.error("daemon", &format!("not serving: {error}"));
            Err(error)
        }
    };
    telling.shutdown().await;
    telling_of_tasks.shutdown().await;
    end_tasks.cancel();
    let end = Instant::now() + DETACH;
    let (detached, tasks_ended, jobs_ended, benchmarks_ended, _) = tokio::join!(
        timeout(DETACH, service.detach()),
        timeout(DETACH, tasks_end),
        timeout(DETACH, jobs.end()),
        timeout(DETACH, benchmarks.end()),
        timeout(DETACH, async { while sweeping.join_next().await.is_some() {} }),
    );
    if detached.is_err() {
        log.warn(
            "daemon",
            "the engine did not let go of the instances in time; the next daemon goes on with them",
        );
    }
    if tasks_ended.is_err() {
        log.warn(
            "daemon",
            "a task did not end in time; the next daemon clears up after it",
        );
    }
    if benchmarks_ended.is_err() {
        log.warn(
            "daemon",
            "a benchmark did not end in time; the next one clears up after it",
        );
    }
    if jobs_ended.is_err() {
        log.warn(
            "daemon",
            "the work on this machine was cancelled and did not end in time",
        );
    }
    // Last, because what ends is measured too.
    let left = end.saturating_duration_since(Instant::now());
    service.end_telemetry(left.max(LAST_WORDS)).await;
    // The server has logged what did not finish.
    served.map(|_: Stopped| ())
}
