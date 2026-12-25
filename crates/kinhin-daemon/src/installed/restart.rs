//! Restarting the service without losing work. `Daemon.restart` in `Daemon+Drain.swift`.
//!
//! Jobs that run are not at risk: their instances outlive the daemon, and the next one goes on with them. What a restart
//! would lose are instances that are still being made, task runs and long work on the machine, so it holds new ones back and
//! waits for those.

use std::time::Duration;

use kinhin_domain::{Redactor, counted};
use kinhin_schema::rpc::{FleetStatus, MachineJobKind, RpcMethod, VmPhase};
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use super::launch_agent::reason;
use super::{InstalledDaemon, Manager, ServiceError};
use crate::dispatch::date;
use crate::handoff::Handoff;
use crate::{Client, Error, machine_jobs};

/// How much of the end of the log is searched for an error.
const LOG_BYTES: usize = 64 * 1024;

/// How long a restart waits.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Patience {
    /// For what is still starting or running. `None` does not wait, and cancels the tasks and the work
    /// on the machine that run.
    pub drain: Option<Duration>,
    /// Between two looks at the daemon.
    pub poll: Duration,
    /// For the new daemon to answer.
    pub answer: Duration,
}

impl Patience {
    /// The usual waits, with this one for the drain.
    #[must_use]
    pub const fn new(drain: Option<Duration>) -> Self {
        Self {
            drain,
            poll: Duration::from_secs(2),
            answer: Duration::from_secs(90),
        }
    }
}

impl InstalledDaemon {
    /// Restarts the service, whose daemon `daemon` reaches, and returns the version of the new daemon if it says one. A pause
    /// or a stop that the user had set survives.
    ///
    /// When it fails or is cancelled before the old daemon is replaced, that one goes on as it was.
    ///
    /// # Errors
    /// [`ServiceError::TasksStillRunning`] and [`ServiceError::WorkStillRunning`] when something outlasts the drain, [`ServiceError::NotAnswering`] when no new daemon
    /// comes up, and others with the step that failed.
    pub async fn restart(
        &self,
        daemon: &Client,
        patience: Patience,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, ServiceError> {
        if !self.is_installed() {
            return Err(ServiceError::NotInstalled);
        }
        let restart = self.restarting(daemon, patience, cancel);
        restart.after_hand_over(restart.replace_daemon()).await?;
        restart.wait_for_new_daemon().await
    }

    /// The service, when its program cannot be replaced while it runs: when it is installed, on Windows.
    #[must_use]
    pub fn program_in_use(&self) -> Option<ProgramInUse<'_>> {
        (self.manager == Manager::TaskScheduler && self.is_installed()).then_some(ProgramInUse(self))
    }

    const fn restarting<'a>(
        &'a self,
        daemon: &'a Client,
        patience: Patience,
        cancel: &'a CancellationToken,
    ) -> Restart<'a> {
        Restart {
            service: self,
            daemon,
            patience,
            cancel,
        }
    }

    /// The message of the newest error in the daemon's log, without its date.
    pub(super) fn last_logged_error(&self) -> Option<String> {
        // A log that is missing or cannot be read only means that there is nothing to quote.
        let log = std::fs::read(self.host.paths.logs().join("kinhin.log")).unwrap_or_default();
        let end = log.get(log.len().saturating_sub(LOG_BYTES)..).unwrap_or_default();
        let end = String::from_utf8_lossy(end);
        let error = end.lines().rev().find_map(|line| line.split_once(" [error] "));
        error.map(|(_, message)| self.host.redactor.redact(message))
    }
}

/// A service that has to stop while its program is replaced.
pub struct ProgramInUse<'a>(&'a InstalledDaemon);

impl ProgramInUse<'_> {
    /// Ends the daemon as a restart does. [`start`](Self::start) has to follow, also when the program was not replaced.
    ///
    /// # Errors
    /// Those of [`InstalledDaemon::restart`]. A daemon that still runs then goes on as it was.
    pub async fn stop(
        &self,
        daemon: &Client,
        patience: Patience,
        cancel: &CancellationToken,
    ) -> Result<(), ServiceError> {
        let restart = self.0.restarting(daemon, patience, cancel);
        // As in a restart, what ends the daemon is not cut short.
        restart
            .after_hand_over(self.0.stop_task(&CancellationToken::new()))
            .await
    }

    /// Starts the daemon that [`stop`](Self::stop) ended, and returns its version if it says one.
    ///
    /// # Errors
    /// [`ServiceError::NotAnswering`] when it does not come up, and others with the step that failed.
    pub async fn start(&self, daemon: &Client, patience: Patience) -> Result<Option<String>, ServiceError> {
        let cancel = &CancellationToken::new();
        let host = &self.0.host;
        let now = date(host.clock.wall()).map_err(super::HandoffError::from)?;
        // The question of Windows can wait for an answer for longer than a handoff lasts.
        let renewed = Handoff::renew(&*host.os, host.paths.support(), now, self.0.log());
        renewed.map_err(super::HandoffError::from)?;
        self.0.start_task(cancel).await?;
        self.0.restarting(daemon, patience, cancel).wait_for_new_daemon().await
    }
}

/// One restart.
struct Restart<'a> {
    service: &'a InstalledDaemon,
    daemon: &'a Client,
    patience: Patience,
    cancel: &'a CancellationToken,
}

impl Restart<'_> {
    /// Does `replace`, which ends the old daemon, once nothing would be lost by it. When one of them fails, the old daemon
    /// still runs, and its fleet goes back to work.
    async fn after_hand_over(
        &self,
        replace: impl Future<Output = Result<(), ServiceError>>,
    ) -> Result<(), ServiceError> {
        let mut release = None;
        let done = match self.let_go(&mut release).await {
            Ok(()) => replace.await,
            error => error,
        };
        if done.is_err() {
            let service = self.service;
            Handoff::remove(&*service.host.os, service.host.paths.support(), service.log());
            if let Some(release) = release {
                self.try_to("release the drain", release).await;
            }
        }
        done
    }

    /// Everything before the old daemon goes. `release` is the call that lets the fleet go on, from when something is held
    /// back.
    async fn let_go(&self, release: &mut Option<RpcMethod>) -> Result<(), ServiceError> {
        match self.or_cancelled(self.daemon.status(true)).await? {
            Ok(before) => self.hand_over(&before, release).await?,
            Err(error) => {
                let text = format!("no daemon answers; restarting without a drain ({error})");
                self.service.log().info("daemon", &text);
            }
        }
        if self.cancel.is_cancelled() {
            return Err(ServiceError::Cancelled);
        }
        Ok(())
    }

    /// Has the system end the old daemon and start a new one.
    async fn replace_daemon(&self) -> Result<(), ServiceError> {
        // From here on the old daemon goes, whoever waits for it. So this is not cut short: a new daemon that comes up
        // without the handoff could start a fleet that the user stopped.
        let to_its_end = CancellationToken::new();
        let (step, result) = match self.service.manager {
            Manager::Launchd => ("launchctl kickstart", self.service.restart_agent(&to_its_end).await?),
            Manager::Systemd => ("systemctl restart", self.service.restart_unit(&to_its_end).await?),
            Manager::TaskScheduler => {
                self.service.stop_task(&to_its_end).await?;
                return self.service.start_task(&to_its_end).await;
            }
        };
        if result.succeeded() {
            Ok(())
        } else {
            Err(ServiceError::RestartFailed {
                step,
                why: reason(&result),
            })
        }
    }

    /// Waits for what a restart would lose, and writes down for the new daemon what the user had set.
    async fn hand_over(&self, before: &FleetStatus, release: &mut Option<RpcMethod>) -> Result<(), ServiceError> {
        if self.patience.drain.is_none() && before.machine_job == Some(MachineJobKind::Benchmark) {
            self.end_benchmark().await?;
        }
        let has_tasks = before.running_tasks.is_some_and(|tasks| tasks > 0);
        if let Some(limit) = self.patience.drain {
            *release = self.hold_new_instances(before.paused).await;
            self.wait_for_drain(limit, *release == Some(RpcMethod::Undrain)).await?;
        } else if has_tasks {
            // They are lost either way. Cancelling them writes that down and stops their processes.
            *release = self.hold_new_instances(before.paused).await;
            self.try_to("cancel the running tasks", RpcMethod::CancelTasks).await;
        }
        // The wait can be long, and the user may have stopped or paused the fleet meanwhile.
        let latest = self.or_cancelled(self.daemon.status(true)).await?;
        let latest = latest.unwrap_or_else(|error| {
            let text = format!("re-read the fleet before the restart failed: {error}");
            self.service.log().warn("daemon", &text);
            before.clone()
        });
        // A fleet that could not start is not one that the user stopped: the new daemon tries again.
        let failed_to_start = latest.alerts.iter().flatten().any(|alert| alert.source == "startup");
        // A pause that this restart set itself, on a daemon that cannot drain, is not the user's.
        let paused = latest.paused && *release != Some(RpcMethod::Resume);
        let host = &self.service.host;
        let now = date(host.clock.wall()).map_err(super::HandoffError::from)?;
        let handoff = Handoff::new(paused, !latest.running && !failed_to_start, now);
        let written = handoff.write(&*host.os, host.paths.support());
        written.map_err(|error| super::HandoffError::from(error).into())
    }

    /// Cancels the benchmark that runs, and waits until it has cleaned up: it pauses the fleet, and the new daemon would take
    /// that for a pause of the user.
    async fn end_benchmark(&self) -> Result<(), ServiceError> {
        self.try_to("cancel the running benchmark", RpcMethod::BenchCancel)
            .await;
        let deadline = Instant::now() + self.patience.answer;
        while Instant::now() < deadline {
            let status = self.or_cancelled(self.daemon.status(true)).await?;
            let kind = status.ok().and_then(|status| status.machine_job);
            if kind != Some(MachineJobKind::Benchmark) {
                return Ok(());
            }
            self.or_cancelled(sleep(self.patience.poll)).await?;
        }
        let log = self.service.log();
        log.warn("daemon", "the benchmark does not end; restarting anyway");
        Ok(())
    }

    /// Returns the call that undoes it, or `None` when nothing was changed. A daemon from before `drain` is paused instead.
    ///
    /// Not cut short by a cancel: whether the daemon heard it decides what has to be undone.
    async fn hold_new_instances(&self, was_paused: bool) -> Option<RpcMethod> {
        let log = self.service.log();
        let Err(error) = self.send(RpcMethod::Drain).await else {
            return Some(RpcMethod::Undrain);
        };
        let text = format!("this daemon cannot drain ({error}); pausing it instead");
        log.info("daemon", &text);
        if was_paused {
            return None;
        }
        let paused = self.send(RpcMethod::Pause).await;
        paused
            .inspect_err(|error| log.warn("daemon", &format!("could not pause before the restart: {error}")))
            .is_ok()
            .then_some(RpcMethod::Resume)
    }

    /// Waits until no instance is being made and neither a task nor work on the machine runs. Instances that take longer than
    /// `limit` are not waited for; the others are an error then. `is_drained` says that the daemon drains, which it stops when nobody asks again.
    async fn wait_for_drain(&self, limit: Duration, is_drained: bool) -> Result<(), ServiceError> {
        let log = self.service.log();
        let deadline = Instant::now() + limit;
        let mut tasks = 0;
        let mut work = None;
        while Instant::now() < deadline {
            let status = match self.or_cancelled(self.daemon.status(true)).await? {
                Ok(status) => status,
                Err(error) => {
                    log.warn("daemon", &format!("lost the daemon while draining: {error}"));
                    return Ok(());
                }
            };
            let running = status.running_tasks.unwrap_or_default();
            if running != tasks && running > 0 {
                let runs = counted(running, "running task", "running tasks");
                let text = format!("waiting for {runs}; --force restarts without waiting");
                log.info("daemon", &text);
            }
            tasks = running;
            if work.is_none()
                && let Some(kind) = &status.machine_job
            {
                let text = format!(
                    "waiting for this work: {}; --force cancels it",
                    machine_jobs::name(kind)
                );
                log.info("daemon", &text);
            }
            let is_starting = is_still_starting(&status);
            work = status.machine_job;
            if tasks <= 0 && work.is_none() && !is_starting {
                return Ok(());
            }
            self.or_cancelled(sleep(self.patience.poll)).await?;
            if is_drained {
                self.try_to("renew the drain", RpcMethod::Drain).await;
            }
        }
        if tasks > 0 {
            return Err(ServiceError::TasksStillRunning(tasks));
        }
        if let Some(kind) = work {
            return Err(ServiceError::WorkStillRunning(machine_jobs::name(&kind)));
        }
        let text = format!("instances are still starting after {limit:?}; restarting anyway");
        log.warn("daemon", &text);
        Ok(())
    }

    /// Asks until a daemon answers. The old one is gone by now, so that is the new one.
    async fn wait_for_new_daemon(&self) -> Result<Option<String>, ServiceError> {
        let deadline = Instant::now() + self.patience.answer;
        loop {
            match self.or_cancelled(self.daemon.ping()).await? {
                Ok(ping) => return Ok(ping.version),
                Err(error) => {
                    let text = format!("the restarted daemon does not answer yet: {error}");
                    self.service.log().debug("daemon", &text);
                }
            }
            if Instant::now() >= deadline {
                return Err(ServiceError::NotAnswering(self.service.last_logged_error()));
            }
            self.or_cancelled(sleep(self.patience.poll)).await?;
        }
    }

    async fn send(&self, method: RpcMethod) -> Result<(), Error> {
        self.daemon.command(method, None).await.map(drop)
    }

    /// Sends `method`, and only logs when `what` it is for fails.
    async fn try_to(&self, what: &str, method: RpcMethod) {
        if let Err(error) = self.send(method).await {
            self.service.log().warn("daemon", &format!("{what} failed: {error}"));
        }
    }

    /// Waits for `work`, but no longer than until the user asks to stop.
    async fn or_cancelled<T>(&self, work: impl Future<Output = T>) -> Result<T, ServiceError> {
        let done = self.cancel.run_until_cancelled(work).await;
        done.ok_or(ServiceError::Cancelled)
    }
}

/// Whether a restart would leave an instance half made.
fn is_still_starting(status: &FleetStatus) -> bool {
    let is_starting = |phase: &VmPhase| matches!(phase, VmPhase::Cloning | VmPhase::Booting | VmPhase::Registering);
    status.records.iter().any(|record| is_starting(&record.phase))
}
