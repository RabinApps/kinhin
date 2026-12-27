//! Creating, starting and ending the helper of an instance, from any process: the state is on disk.
//! `OutsideRunner+Control.swift`, `OutsideRunner+Systemd.swift` and `LiveOutsideRunners`.

use std::collections::BTreeMap;
use std::fs::{self, File};
use std::io;
use std::os::unix::fs::OpenOptionsExt as _;
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::{Command, CommandRunner};
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{InstanceId, InstanceNaming, Secret, ShellResult};
use rustix::process::Signal;
use tokio::io::AsyncWriteExt as _;
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use super::helper::read_spec;
use super::host::blocking;
use super::{fifo, links};
use crate::Error;
use crate::credential::Credential;
use crate::layout::Layout;
use crate::linux::volume::{Mounts, Volume, VolumeTools};
use crate::linux::{empty::empty_in_place, processes};
use crate::spec::{Spec, State};
use crate::systemd::{HELPER_ARGUMENT, run_arguments, unit_name};
use crate::text::is_safe_name;

const LOOK_PAUSE: Duration = Duration::from_millis(20);
/// How long a killed process may take to be gone.
const KILL_TIME: Duration = Duration::from_secs(5);
const SYSTEMCTL_TIME: Duration = Duration::from_mins(2);
/// The most of each log that a reason shows.
const EXCERPT: usize = 600;
/// Starts the helper as nobody's child, with this process's standard input as its own: the shell ends at once.
const DETACH: &str = "exec 3<&0; \"$@\" <&3 3<&- &";

/// How long a helper may take.
#[derive(Clone, Copy, Debug)]
pub struct Patience {
    /// Until the helper has the runner started.
    pub start: Duration,
    /// How long the runner has to live then, before it counts as started.
    pub settle: Duration,
    /// How long a helper may take to end by itself. Its runner tells Bitbucket meanwhile, and its disk is unmounted.
    pub end: Duration,
}

impl Default for Patience {
    fn default() -> Self {
        Self {
            start: Duration::from_mins(1),
            settle: Duration::from_secs(5),
            end: Duration::from_secs(20),
        }
    }
}

/// The outside runners of this user.
#[derive(Clone)]
pub struct OutsideRunners {
    /// The folder with one folder for each instance. It exists exactly as long as that.
    pub base: PathBuf,
    /// Where the links to those are.
    pub link_directory: String,
    /// Tells an instance's folder from another one.
    pub naming: InstanceNaming,
    /// The `kinhin` that is the helper.
    pub cli: String,
    /// `systemd-run`, where the user's systemd is to start the helper; `None` starts it as nobody's child.
    pub systemd_run: Option<PathBuf>,
    /// `systemctl`.
    pub systemctl: PathBuf,
    /// The variables that the helper gets.
    pub environment: BTreeMap<String, String>,
    /// The programs of the disks.
    pub volume: VolumeTools,
    /// What is mounted.
    pub mounts: Arc<dyn Mounts>,
    /// Runs programs to their end.
    pub commands: Arc<dyn CommandRunner>,
    /// The files.
    pub os: Arc<dyn Os>,
    /// The log.
    pub log: Log,
    /// Masks the credentials.
    pub redactor: Arc<LogRedactor>,
    /// How long a helper may take.
    pub patience: Patience,
}

impl OutsideRunners {
    fn folder(&self, id: &InstanceId) -> PathBuf {
        self.base.join(id.as_str())
    }

    /// The files of `id`, an instance that is there.
    ///
    /// # Errors
    /// It is not there, or its path cannot be given to the tools.
    pub fn layout(&self, id: &InstanceId) -> Result<Layout, Error> {
        let root = fs::canonicalize(self.folder(id)).map_err(Error::from);
        root.and_then(|root| Layout::new(id.clone(), &root.to_string_lossy(), &self.link_directory))
    }

    /// Makes the folder of the instance that `spec` describes, and writes that there. Safe to repeat.
    ///
    /// # Errors
    /// The folder cannot be made.
    pub fn prepare(&self, id: &InstanceId, spec: &Spec) -> Result<(), Error> {
        let made = create_private_directory(self.os.as_ref(), &self.folder(id)).map_err(Error::from);
        // Text and numbers always become JSON.
        let text = serde_json::to_vec(spec).unwrap_or_default();
        made.and_then(|()| self.layout(id)).and_then(|layout| {
            write_private_file(self.os.as_ref(), &text, Path::new(&layout.spec())).map_err(Error::from)
        })
    }

    /// The instances that there are.
    ///
    /// # Errors
    /// That cannot be told. Nobody may take a running one for gone then.
    pub fn existing(&self) -> io::Result<Vec<InstanceId>> {
        let entries = match fs::read_dir(&self.base) {
            Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(Vec::new()),
            entries => entries,
        };
        let names = entries.and_then(Iterator::collect::<io::Result<Vec<_>>>);
        let id = |name: &str| self.naming.existing_instance_id(name).ok();
        names.map(|entries| {
            let names = entries.iter().map(fs::DirEntry::file_name);
            let mut found: Vec<_> = names.filter_map(|name| name.to_str().and_then(id)).collect();
            found.sort();
            found
        })
    }

    /// Whether `id` is an instance of these.
    #[must_use]
    pub fn owns(&self, id: &InstanceId) -> bool {
        self.folder(id).is_dir()
    }

    /// What the helper of `id` was started with; `None` when that cannot be read.
    #[must_use]
    pub fn spec(&self, id: &InstanceId) -> Option<Spec> {
        self.layout(id).and_then(|layout| read_spec(&layout)).ok()
    }

    /// Whether the runner of `id` runs.
    #[must_use]
    pub fn is_running(&self, id: &InstanceId) -> bool {
        let state = self.layout(id).ok().and_then(|layout| state(&layout));
        state.is_some_and(|state| state.ended != Some(true) && processes::is_alive(&state.helper))
    }

    /// The log of the runner called `name`, oldest line first, with the file that was rotated away; `None` when it has
    /// none yet. Blocks.
    ///
    /// # Errors
    /// It cannot be read.
    pub fn runner_log(&self, id: &InstanceId, name: &str) -> io::Result<Option<Vec<u8>>> {
        if !is_safe_name(name) {
            return Ok(None);
        }
        let file = self.folder(id).join(name).join("runner.log");
        // The older one first: a rotation in between repeats lines and loses none.
        let older = read_if_there(&file.with_extension("log.1"));
        older.and_then(|older| {
            read_if_there(&file).map(|newest| match (older, newest) {
                (None, None) => None,
                (older, newest) => Some([older.unwrap_or_default(), newest.unwrap_or_default()].concat()),
            })
        })
    }

    /// Starts the helper of `id` with the credential `bundle` for the runner called `name`, and returns once that runner
    /// is up.
    ///
    /// # Errors
    /// Nothing of it runs then.
    pub async fn start(
        &self,
        id: &InstanceId,
        name: &str,
        bundle: &Secret<String>,
        cancel: &CancellationToken,
    ) -> Result<(), Error> {
        let layout = self.layout(id)?;
        self.redactor.register_registration_secret(bundle.expose());
        let credential = Credential::parse(bundle.expose())?;
        self.redactor.register_registration_secret(credential.secret.expose());
        if !is_safe_name(name) {
            return Err(Error::unavailable(id.as_str(), "the runner's name is unsafe"));
        }
        if state(&layout).is_some_and(|state| processes::is_alive(&state.helper)) {
            return Err(Error::unavailable(id.as_str(), "its helper runs already"));
        }
        let log = layout.runner_log(name);
        for old in [layout.stopped(), layout.state(), log.clone(), format!("{log}.1")] {
            // What cannot be removed shows as a start that fails.
            let _ = fs::remove_file(old);
        }
        let input = Secret::new(format!("{name}\n{}\n", bundle.expose()));
        let up = async {
            self.launch(&layout, &input).await?;
            self.wait_until_up(&layout).await
        };
        let why = match cancel.run_until_cancelled(up).await {
            Some(Ok(())) => return Ok(()),
            Some(Err(error)) => {
                let logs = [layout.helper_log(), log].map(|path| self.log_end(&path)).concat();
                Error::unavailable(id.as_str(), format!("{error}{logs}"))
            }
            None => Error::Cancelled,
        };
        self.stop(id).await;
        Err(why)
    }

    /// The end of a log, for a reason.
    fn log_end(&self, path: &str) -> String {
        let text = fs::read(path).unwrap_or_default();
        let end = self.redactor.tail(&String::from_utf8_lossy(&text), EXCERPT);
        if end.is_empty() { end } else { format!("\n{end}") }
    }

    async fn launch(&self, layout: &Layout, input: &Secret<String>) -> Result<(), Error> {
        // Emptied here: the unit only appends to it.
        let mut options = File::options();
        options.write(true).create(true).truncate(true).mode(0o600);
        let log = options.open(layout.helper_log())?;
        match &self.systemd_run {
            Some(program) if self.has_user_systemd().await => self.launch_unit(layout, input, program).await,
            _ => self.launch_detached(layout, input, log).await,
        }
    }

    /// Whether a systemd of this user's answers. Without a login of the user's there may be none.
    async fn has_user_systemd(&self) -> bool {
        self.systemctl(["show-environment"])
            .await
            .is_some_and(|result| result.succeeded())
    }

    async fn systemctl<const N: usize>(&self, words: [&str; N]) -> Option<ShellResult> {
        let command = Command {
            timeout: SYSTEMCTL_TIME,
            ..Command::new(&self.systemctl, ["--user"].into_iter().chain(words))
        };
        self.commands.run(&command, &CancellationToken::new()).await.ok()
    }

    async fn launch_unit(&self, layout: &Layout, input: &Secret<String>, program: &Path) -> Result<(), Error> {
        let id = layout.instance();
        let unit = unit_name(id).ok_or_else(|| Error::unavailable(id.as_str(), "its name names no systemd unit"))?;
        let path = layout.start_input();
        fifo::make(&path)?;
        let arguments = run_arguments(&unit, layout, &self.cli, &self.environment);
        let command = Command::new(program, arguments);
        let cancel = CancellationToken::new();
        // It may return before or after the unit opens its standard input.
        let start = async {
            let done = self
                .commands
                .run(&command, &cancel)
                .await
                .map_err(|error| Error::Step(error.to_string()));
            done.and_then(|result| {
                let said = result.stderr.trim().to_owned();
                let why = || Error::Step(format!("systemd-run could not start the helper: {said}"));
                if result.succeeded() { Ok(()) } else { Err(why()) }
            })
        };
        let feed = async {
            let fed = fifo::feed(&path, input, self.patience.start).await;
            fed.map_err(|_| Error::Step("the helper's unit did not read its credential".to_owned()))
        };
        let both = tokio::try_join!(start, feed);
        // `feed` does that too, unless the start failed first.
        let _ = fs::remove_file(path);
        both.map(|((), ())| ())
    }

    /// Starts the helper as nobody's child, so that it neither ends with this process nor stays a zombie of it.
    async fn launch_detached(&self, layout: &Layout, input: &Secret<String>, log: File) -> Result<(), Error> {
        let mut command = tokio::process::Command::new("/bin/sh");
        command.args(["-c", DETACH, "sh", &self.cli, HELPER_ARGUMENT, layout.root()]);
        command.env_clear().envs(&self.environment).current_dir(layout.root());
        command.stdin(Stdio::piped()).stdout(Stdio::null()).stderr(log);
        let started = command.spawn().and_then(|mut shell| {
            let pipe = shell.stdin.take().ok_or(io::Error::from(io::ErrorKind::BrokenPipe));
            pipe.map(|pipe| (shell, pipe))
        });
        let (mut shell, mut pipe) = started?;
        // Smaller than a pipe holds, so this waits for nobody. A helper that ended shows as one.
        let _ = pipe.write_all(input.expose().as_bytes()).await;
        drop(pipe);
        shell.wait().await.map(|_| ()).map_err(Error::from)
    }

    async fn wait_until_up(&self, layout: &Layout) -> Result<(), Error> {
        let deadline = Instant::now() + self.patience.start;
        let mut up = None;
        loop {
            let state = state(layout);
            let has_ended = |state: &State| state.ended == Some(true) || !processes::is_alive(&state.helper);
            if state.as_ref().is_some_and(has_ended) {
                return Err(Error::Step("Atlassian's runner ended at once.".to_owned()));
            }
            if state.is_some_and(|state| state.runner_since.is_some()) {
                let since = *up.get_or_insert_with(Instant::now);
                if since.elapsed() >= self.patience.settle {
                    return Ok(());
                }
            } else if Instant::now() >= deadline {
                return Err(Error::Step("the helper did not start Atlassian's runner.".to_owned()));
            }
            sleep(LOOK_PAUSE).await;
        }
    }

    /// Ends the runner, its scripts and its helper, and deletes the disk. Nothing of the instance runs or starts a step
    /// afterwards. The container of its step and its folder are the caller's to delete.
    pub async fn stop(&self, id: &InstanceId) {
        // Without a folder there is no instance, and a helper does not outlive it.
        let Ok(layout) = self.layout(id) else { return };
        // Before the state is read: a helper that has not written it yet finds this and ends.
        if let Err(error) = write_private_file(self.os.as_ref(), &[], Path::new(&layout.stopped())) {
            self.log
                .warn(id.as_str(), &format!("marking the runner as stopped failed: {error}"));
        }
        if let Some(helper) = state(&layout).map(|state| state.helper) {
            processes::send(&helper, Signal::TERM);
            if !processes::ends_within(&helper, self.patience.end).await {
                self.log
                    .warn(id.as_str(), "the outside runner's helper did not end; killing it");
                processes::send(&helper, Signal::KILL);
                processes::ends_within(&helper, KILL_TIME).await;
            }
            processes::end_session(&helper).await;
        }
        if let Some(unit) = unit_name(id).filter(|_| self.systemd_run.is_some()) {
            // "Not loaded" is the usual answer: the unit ends with its helper.
            let _ = self.systemctl(["stop", &unit]).await;
        }
        let sandbox = processes::end_sandbox(&layout).await;
        links::remove(&layout);
        // The helper's own work, unless it was killed.
        let disk = self.volume_of(layout).remove().await;
        for error in [sandbox.err(), disk.err()].into_iter().flatten() {
            self.log
                .warn(id.as_str(), &format!("something of the runner is left: {error}"));
        }
    }

    fn volume_of(&self, layout: Layout) -> Volume {
        Volume {
            layout,
            tools: self.volume.clone(),
            runner: Arc::clone(&self.commands),
            mounts: Arc::clone(&self.mounts),
        }
    }

    /// Deletes the folder of `id`, once its disk is no longer mounted in there.
    ///
    /// # Errors
    /// The instance is still there, so its removal is repeated.
    pub async fn remove_folder(&self, id: &InstanceId) -> Result<(), Error> {
        if !self.owns(id) {
            return Ok(());
        }
        let layout = self.layout(id)?;
        let root = layout.root().to_owned();
        self.volume_of(layout).remove().await?;
        blocking(move || {
            let emptied = empty_in_place(&root).and_then(|()| fs::remove_dir(&root));
            emptied.map_err(Error::from)
        })
        .await
    }
}

/// What the helper says about itself; `None` when none is known, which one half written means too.
fn state(layout: &Layout) -> Option<State> {
    let text = fs::read(layout.state()).ok()?;
    serde_json::from_slice(&text).ok()
}

fn read_if_there(path: &Path) -> io::Result<Option<Vec<u8>>> {
    match fs::read(path) {
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(None),
        read => read.map(Some),
    }
}
