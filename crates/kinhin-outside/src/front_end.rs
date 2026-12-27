//! Answers the `tart` and `sshpass` calls of Atlassian's runner in its `macos-tart` mode with the one environment of an
//! outside runner, under the instance's own name whatever the runner calls it. `AtlassianTartFrontEnd.swift`.
//!
//! The runner names two VMs for each step, one for the clone and one for the build, and asks for both before it starts the
//! first. So `clone` only remembers a name, and the environment is made when the runner starts it. Making and deleting
//! are done strictly one after another: each takes a [`Turn`].
//!
//! Lock order: only `state`, held to copy data in or out and never across an `.await`.

mod steps;
mod turn;

use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::log::Log;
use kinhin_domain::{StepPairings, StepSystem};
use tokio::sync::{Notify, watch};
use tokio_util::sync::{CancellationToken, DropGuard};
use tokio_util::task::TaskTracker;

use crate::Error;
use crate::broker::Handler;
use crate::disk::DiskLimit;
use crate::frame::Stream;
use crate::guest::{clone_command, step_command};
use crate::request::Request;
use crate::step::{StepEnvironment, StepGuest, StepHost, StepOutput};
use turn::Turns;

/// Longer than any step: Bitbucket ends those itself.
const COMMAND_TIME: Duration = Duration::from_hours(30 * 24);
/// How long after asking for an address the runner may take to start the VM, which it does in the background.
const START_TIME: Duration = Duration::from_secs(30);

/// What the steps of one instance need.
pub struct Parts {
    /// The instance.
    pub instance: String,
    /// What each step runs in.
    pub environment: Arc<dyn StepEnvironment>,
    /// The folders and the disk of this machine.
    pub host: Arc<dyn StepHost>,
    /// How much of the disk a step may use.
    pub limit: DiskLimit,
    /// What `strict` serves.
    pub pairings: StepPairings,
    /// Gets what the runner is not told.
    pub log: Log,
}

/// The front end of one instance.
#[derive(Clone)]
pub struct FrontEnd(Arc<Inner>);

struct Inner {
    parts: Parts,
    state: Mutex<State>,
    /// A VM was started or forgotten, or the step ended.
    changed: Notify,
    /// Cancelled when the instance ends.
    stop: CancellationToken,
    /// The starts, the watches and the clean-ups.
    tasks: TaskTracker,
}

/// How a start went. The reason is text, because several calls wait for it.
type Booted = Option<Result<StepGuest, String>>;

/// A VM that the runner started.
#[derive(Clone)]
struct Boot {
    /// What the runner calls it.
    name: String,
    /// Whether the runner's build folder is one of its shares.
    has_build: bool,
    /// Ends the start, and the commands in it.
    cancel: CancellationToken,
    result: watch::Receiver<Booted>,
}

/// A step that was ended for its use of the disk.
#[derive(Clone)]
struct Ended {
    /// What its calls fail with.
    why: String,
    /// Cancelled once its guest and its files are gone, or could not be removed.
    cleaned: CancellationToken,
}

#[derive(Default)]
struct State {
    /// The runner's names for VMs that it has not deleted yet.
    names: Vec<String>,
    live: Option<Boot>,
    /// The name whose VM clones the repository. Only that one's script lists before it asks for its VM.
    cloning: Option<String>,
    has_listed: bool,
    /// Whether a step began. There is no other one after it.
    has_had_step: bool,
    turns: Turns,
    /// Ends the watch over the disk, which looks from before a VM starts until it is deleted.
    watch: Option<DropGuard>,
    /// Until the runner lists its VMs again.
    ended: Option<Ended>,
}

impl FrontEnd {
    /// The front end of an instance that has no step yet.
    #[must_use]
    pub fn new(parts: Parts) -> Self {
        Self(Arc::new(Inner {
            parts,
            state: Mutex::default(),
            changed: Notify::new(),
            stop: CancellationToken::new(),
            tasks: TaskTracker::new(),
        }))
    }

    /// Ends the start or the command in progress and allows no other. The environment stays, for the caller to destroy.
    pub async fn close(&self) {
        self.0.stop.cancel();
        self.0.state().watch = None;
        self.0.tasks.close();
        self.0.tasks.wait().await;
    }

    /// Deletes the environment of a step, for a runner that has ended.
    ///
    /// # Errors
    /// It may still be there, so no other step may start.
    pub async fn remove_everything(&self) -> Result<(), Error> {
        self.0.forget_step().await
    }
}

impl Inner {
    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn warn(&self, text: &str) {
        self.parts.log.warn(&self.parts.instance, text);
    }

    fn unavailable(&self, reason: impl Into<String>) -> Error {
        Error::unavailable(&self.parts.instance, reason)
    }

    fn ended(&self) -> Option<Ended> {
        self.state().ended.clone()
    }

    async fn answer(
        self: &Arc<Self>,
        request: Request,
        output: &dyn StepOutput,
        cancel: &CancellationToken,
    ) -> Result<i32, Error> {
        match request {
            Request::List => {
                // The script deletes what it is told of, so an empty answer leaves it nothing to do.
                self.forget_step().await?;
                self.state().has_listed = true;
            }
            Request::Pull => {}
            Request::Clone(name) => self.register(name).await?,
            Request::Set(name) => self.require(&name)?,
            Request::Run { name, shares } => {
                self.require(&name)?;
                self.start(name, shares)?;
            }
            Request::Ip(name) => {
                let guest = self.guest_of(&name, cancel).await?;
                let address = format!("{}\n", guest.address);
                output.write(Stream::Stdout, address.as_bytes()).await;
            }
            Request::Stop(name) => self.remove(&name).await?,
            Request::Delete(names) => {
                for name in names {
                    self.remove(&name).await?;
                    self.state().names.retain(|other| *other != name);
                }
            }
            Request::Ssh { address, command } => {
                let refused = || Error::refused("ssh to an address that is not this runner's VM");
                let boot = self.state().live.clone().ok_or_else(refused)?;
                let guest = booted(boot.result.clone(), cancel).await?;
                if guest.address != address {
                    return Err(refused());
                }
                let script = self.script(&command, &boot, guest);
                return self.run(&script, &boot.cancel, output, cancel).await;
            }
        }
        Ok(0)
    }

    fn require(&self, name: &str) -> Result<(), Error> {
        if self.state().names.iter().any(|known| known == name) {
            Ok(())
        } else {
            Err(Error::refused(format!("the unknown VM '{name}'")))
        }
    }

    /// The guest behind `name`, once a command can run in it.
    async fn guest_of(&self, name: &str, cancel: &CancellationToken) -> Result<StepGuest, Error> {
        let find = async {
            loop {
                let changed = self.changed.notified();
                tokio::pin!(changed);
                // From here on nothing is missed.
                changed.as_mut().enable();
                let live = self.state().live.clone();
                if let Some(boot) = live.filter(|boot| boot.name == name) {
                    return Ok(boot);
                }
                if let Some(ended) = self.ended() {
                    return Err(Error::Step(ended.why));
                }
                self.require(name)?;
                changed.await;
            }
        };
        let not_started = || Err(Error::refused("the address of a VM that was not started"));
        let found = cancel.run_until_cancelled(tokio::time::timeout(START_TIME, find)).await;
        let boot = found.ok_or(Error::Cancelled)?.unwrap_or_else(|_| not_started())?;
        booted(boot.result, cancel).await
    }

    /// What runs `command` of the runner in `guest`, which `boot` started. The one that clones the repository in a macOS
    /// guest needs a disk there.
    fn script(&self, command: &str, boot: &Boot, guest: StepGuest) -> String {
        let is_cloning = self.state().cloning.as_ref() == Some(&boot.name);
        if guest.system == StepSystem::MacOs && is_cloning && boot.has_build {
            clone_command(command)
        } else {
            step_command(command)
        }
    }

    /// Runs `script` in the guest whose end is `guest`.
    async fn run(
        &self,
        script: &str,
        guest: &CancellationToken,
        output: &dyn StepOutput,
        cancel: &CancellationToken,
    ) -> Result<i32, Error> {
        // A guest that is gone does not hang up, so the end of the step ends its commands too.
        let ends = guest.child_token();
        let run = self.parts.environment.exec(script, Some(output), COMMAND_TIME, &ends);
        tokio::pin!(run);
        let result = tokio::select! {
            result = &mut run => result,
            () = cancel.cancelled() => {
                ends.cancel();
                run.await
            }
        }?;
        if !result.succeeded()
            && let Ok(look) = self.parts.host.look().await
            && let Some(message) = self.parts.limit.full_message(look)
        {
            output.write(Stream::Stderr, message.as_bytes()).await;
        }
        Ok(result.exit_code)
    }
}

/// Waits for the end of a start.
async fn booted(mut result: watch::Receiver<Booted>, cancel: &CancellationToken) -> Result<StepGuest, Error> {
    let found = cancel.run_until_cancelled(result.wait_for(Option::is_some)).await;
    // Without an answer the task that starts it was dropped, which only the end of the process does.
    let answer = found.and_then(Result::ok).and_then(|answer| answer.clone());
    answer.map_or(Err(Error::Cancelled), |answer| answer.map_err(Error::Step))
}

#[async_trait]
impl Handler for FrontEnd {
    async fn perform(
        &self,
        request: Request,
        output: &dyn StepOutput,
        cancel: &CancellationToken,
    ) -> Result<i32, Error> {
        let inner = &self.0;
        if inner.stop.is_cancelled() {
            return Err(Error::Cancelled);
        }
        // The runner goes on with the step's folders once its calls have returned, so nothing may be deleted after that.
        if let Some(ended) = inner.ended() {
            ended.cleaned.cancelled().await;
        }
        let result = inner.answer(request, output, cancel).await;
        // The end of the guest shows as a lost connection or a cancelled start. This is why.
        match inner.ended() {
            Some(ended) => {
                ended.cleaned.cancelled().await;
                Err(Error::Step(ended.why))
            }
            None => result,
        }
    }
}
