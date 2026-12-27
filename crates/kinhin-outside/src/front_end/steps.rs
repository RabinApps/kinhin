//! Making and deleting the environment of a step, and the watch over the disk.

use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{StepEnvironmentKind, StepFrontEnd, StepPairing, StepSystem};
use tokio::sync::watch;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::turn::Turn;
use super::{Boot, Ended, Inner};
use crate::Error;
use crate::disk::Excess;
use crate::guest::{guest_path, preparation};
use crate::request::Share;
use crate::step::{StepGuest, StepMount};

/// How often the disk is looked at. A look counts no files.
const LOOK_PAUSE: Duration = Duration::from_secs(1);
/// For what a guest needs before its step.
const PREPARE_TIME: Duration = Duration::from_mins(2);
/// How often the guest of a step that was ended is deleted before that is given up. Nothing watches it any more.
const DELETE_ATTEMPTS: usize = 5;
const DELETE_PAUSE: Duration = Duration::from_secs(1);
/// What a runner that begins another step is told.
const SECOND_STEP: &str = "a second step of the same runner, which would find the folders of the first. Run it again: \
                           kinhin starts another runner after each step";
/// The most of a guest's answer that a reason shows.
const EXCERPT: usize = 500;

impl Inner {
    /// A step has the VM that clones and the one that builds, or without a clone only the latter. Any other name begins
    /// the next step, also when the runner never deleted the VM of the one before.
    ///
    /// A runner gets one step. Its sandbox has the step's folders mounted, so it can empty them but not make them anew,
    /// and nobody can tell whether it removed all that a hostile step left there. The helper starts another runner with a
    /// new disk after each step; this refuses one that was handed the next step before that.
    pub(super) async fn register(&self, name: String) -> Result<(), Error> {
        let is_next = {
            let state = self.state();
            let is_known = state.names.contains(&name);
            !is_known && (state.names.is_empty() || state.names.len() >= 2 || state.cloning.is_none())
        };
        if is_next {
            self.forget_step().await?;
            if std::mem::replace(&mut self.state().has_had_step, true) {
                return Err(Error::refused(SECOND_STEP));
            }
        }
        let mut state = self.state();
        if std::mem::take(&mut state.has_listed) {
            state.cloning = Some(name.clone());
        }
        if !state.names.contains(&name) {
            state.names.push(name);
        }
        drop(state);
        Ok(())
    }

    pub(super) async fn forget_step(&self) -> Result<(), Error> {
        let turn = {
            let mut state = self.state();
            state.names.clear();
            state.cloning = None;
            end_boot(state.live.take());
            state.turns.take()
        };
        self.changed.notify_waiters();
        self.delete(&turn).await?;
        self.state().ended = None;
        Ok(())
    }

    pub(super) async fn remove(&self, name: &str) -> Result<(), Error> {
        let turn = {
            let mut state = self.state();
            let Some(boot) = state.live.take_if(|boot| boot.name == name) else {
                return Ok(());
            };
            end_boot(Some(boot));
            state.turns.take()
        };
        self.delete(&turn).await
    }

    /// Deletes the guest once everything before has ended.
    async fn delete(&self, turn: &Turn) -> Result<(), Error> {
        turn.begin().await;
        if self.stop.is_cancelled() {
            return Err(Error::Cancelled);
        }
        self.delete_guest().await
    }

    async fn delete_guest(&self) -> Result<(), Error> {
        self.parts.environment.destroy().await?;
        self.state().watch = None;
        self.parts.host.take_back().await
    }

    /// The runner starts `tart run` in the background and drops its output, so a failure shows up when it asks for the
    /// address.
    pub(super) fn start(self: &Arc<Self>, name: String, shares: Vec<Share>) -> Result<(), Error> {
        let cancel = self.stop.child_token();
        let (answer, result) = watch::channel(None);
        let turn = {
            let mut state = self.state();
            if let Some(ended) = &state.ended {
                return Err(Error::Step(ended.why.clone()));
            }
            end_boot(state.live.take());
            state.live = Some(Boot {
                name,
                has_build: shares.iter().any(|share| share.name == "build"),
                cancel: cancel.clone(),
                result,
            });
            state.turns.take()
        };
        self.changed.notify_waiters();
        let inner = Arc::clone(self);
        self.tasks.spawn(async move {
            turn.begin().await;
            let booted = inner.boot(&shares, &cancel).await;
            answer.send_replace(Some(booted.map_err(|error| error.to_string())));
        });
        Ok(())
    }

    async fn boot(self: &Arc<Self>, shares: &[Share], cancel: &CancellationToken) -> Result<StepGuest, Error> {
        let go_on = || {
            if cancel.is_cancelled() {
                Err(Error::Cancelled)
            } else {
                Ok(())
            }
        };
        let environment = &self.parts.environment;
        go_on()?;
        self.delete_guest().await?;
        self.require_served()?;
        environment.prepare(cancel).await?;
        let folders = self.parts.host.share(shares).await?;
        if let Some(excess) = self.look().await {
            go_on()?;
            return Err(Error::Step(self.end_step(&excess, cancel)));
        }
        // An environment must not start after the end of the instance or a newer start.
        go_on()?;
        self.watch_disk();
        let mounts: Vec<_> = folders
            .into_iter()
            .map(|folder| StepMount {
                guest_path: guest_path(&folder.name),
                name: folder.name,
                host_path: folder.path,
            })
            .collect();
        let admit = |system| self.admit(system);
        let guest = environment.start(&mounts, &admit, cancel).await?;
        if guest.system == StepSystem::Linux {
            self.prepare_linux(cancel).await?;
        }
        Ok(guest)
    }

    /// Before anything of the step runs in the guest, so its answers are still those of the image.
    async fn prepare_linux(&self, cancel: &CancellationToken) -> Result<(), Error> {
        let environment = &self.parts.environment;
        let script = preparation(environment.mount_commands(StepSystem::Linux));
        let prepared = environment.exec(&script, None, PREPARE_TIME, cancel).await?;
        if prepared.succeeded() {
            return Ok(());
        }
        let said: String = prepared.stderr.trim().chars().take(EXCERPT).collect();
        Err(self.unavailable(format!("preparing the Linux VM failed: {said}")))
    }

    /// Refuses before anything is made when no system of this environment is served.
    fn require_served(&self) -> Result<(), Error> {
        let mut systems = self.parts.environment.kind().systems().iter();
        if systems.any(|system| self.admit(*system).is_ok()) {
            Ok(())
        } else {
            self.admit(StepSystem::Linux)
        }
    }

    /// Whether `strict` serves a step of a guest with `system`, and why not.
    fn admit(&self, system: StepSystem) -> Result<(), Error> {
        let environment = self.parts.environment.kind();
        let pairing = StepPairing {
            front_end: StepFrontEnd::AtlassianTart,
            environment,
            system,
        };
        if self.parts.pairings.serves(pairing) {
            return Ok(());
        }
        let live = "only once that has passed a live run against Bitbucket";
        let why = match (environment, system) {
            // The image decides which one it is.
            (StepEnvironmentKind::TartVm, StepSystem::MacOs) => {
                format!("the step's VM is macOS, and kinhin runs strict Bitbucket steps in macOS VMs {live}")
            }
            (StepEnvironmentKind::TartVm, StepSystem::Linux) => {
                format!("the step's VM is Linux, and kinhin runs strict Bitbucket steps in Linux VMs {live}")
            }
            _ => format!(
                "kinhin runs strict Bitbucket steps in {}s {live}",
                environment.display_name()
            ),
        };
        Err(self.unavailable(why))
    }

    /// Why the step must not go on.
    async fn look(&self) -> Option<Excess> {
        match self.parts.host.look().await {
            Ok(look) => self.parts.limit.excess(look),
            Err(error) => Some(Excess::Unknown(error.to_string())),
        }
    }

    fn watch_disk(self: &Arc<Self>) {
        let ends = self.stop.child_token();
        // The watch before this one ends here.
        self.state().watch = Some(ends.clone().drop_guard());
        let inner = Arc::clone(self);
        self.tasks.spawn(async move {
            let excess = ends.run_until_cancelled(async {
                loop {
                    if let Some(excess) = inner.look().await {
                        return excess;
                    }
                    sleep(LOOK_PAUSE).await;
                }
            });
            if let Some(excess) = excess.await {
                inner.end_step(&excess, &ends);
            }
        });
    }

    /// Ends the step: its commands, its guest and its files. Returns what its calls fail with.
    ///
    /// Without a live guest the step is over and its guest is being deleted. The runner has its files, and may be
    /// uploading them, so only the guest goes then. Nothing happens when `seen_by` was cancelled: who saw this
    /// speaks of a guest that is gone.
    fn end_step(self: &Arc<Self>, excess: &Excess, seen_by: &CancellationToken) -> String {
        let why = self.unavailable(format!("stopped, because {excess}")).to_string();
        let cleaned = CancellationToken::new();
        let (turn, has_files) = {
            let mut state = self.state();
            if seen_by.is_cancelled() {
                return why;
            }
            state.watch = None;
            let live = state.live.take();
            let has_files = live.is_some();
            end_boot(live);
            if has_files {
                state.ended = Some(Ended {
                    why: why.clone(),
                    cleaned: cleaned.clone(),
                });
            }
            (state.turns.take(), has_files)
        };
        self.changed.notify_waiters();
        self.parts
            .log
            .error(&self.parts.instance, &format!("stopping the step: {excess}"));
        let inner = Arc::clone(self);
        self.tasks.spawn(async move {
            // Also when this is dropped or fails: the calls of the step wait for it.
            let _cleaned = cleaned.drop_guard();
            turn.begin().await;
            let gone = inner.delete_stubbornly().await;
            let result = match gone {
                Ok(()) if has_files => inner.parts.host.discard().await,
                other => other,
            };
            if let Err(error) = result {
                inner.warn(&format!("cleaning up the stopped step failed: {error}"));
            }
        });
        why
    }

    /// One failure must not leave the guest running.
    async fn delete_stubbornly(&self) -> Result<(), Error> {
        for _ in 1..DELETE_ATTEMPTS {
            let Err(error) = self.delete_guest().await else {
                return Ok(());
            };
            self.warn(&format!("deleting the stopped step's VM failed; trying again: {error}"));
            if self.stop.run_until_cancelled(sleep(DELETE_PAUSE)).await.is_none() {
                return Err(Error::Cancelled);
            }
        }
        self.delete_guest().await
    }
}

fn end_boot(boot: Option<Boot>) {
    if let Some(boot) = boot {
        boot.cancel.cancel();
    }
}
