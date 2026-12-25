//! Starting `tart run`, which carries a VM for as long as it runs, and hearing of its end. `Tart+Launch.swift`.
//!
//! The process belongs to nobody: when kinhin ends, it goes on. What it says goes into a file, because a pipe to a kinhin that is
//! gone would end it at its next word.

use std::collections::BTreeMap;
use std::ffi::OsString;
use std::fs::File;
use std::io;
use std::path::PathBuf;
use std::process::{Child, Command, ExitStatus, Stdio};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use kinhin_core::command::CommandError;
use kinhin_core::os::{OpenHow, Os};
use kinhin_core::private_file::{PRIVATE_FILE_MODE, create_private_directory};
use kinhin_core::runtime_guard::check_start;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{InstanceId, RuntimeError};
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use super::TART_HOME;
use crate::host_mode::own_variables;
use crate::{Error, Services};

/// Softnet picks a range of addresses at random and does not look whether another network of the Mac has it, such as one
/// of Apple container. Then macOS refuses it within a second, and another start means another range.
const ATTEMPTS: u32 = 6;
const REFUSED: &str = "failed to create vmnet network";
/// What `tart run` says when a Mac runs as many VMs with macOS as Apple allows, and what that means.
const TOO_MANY: &str = "exceeds the system limit";
const ONLY_TWO: &str = "macOS runs two macOS VMs at a time at most, and those that kinhin did not start count too";
/// How long a start is watched for that. A VM takes longer than this to boot.
const WATCHED: Duration = Duration::from_secs(3);
const LOOK: Duration = Duration::from_millis(50);
/// How much of what `tart run` said is read, and how many characters of its end are told.
const READ: u64 = 1024 * 1024;
const TOLD: usize = 700;

/// A program to start.
pub struct Launch {
    /// The program.
    pub program: PathBuf,
    /// Its arguments.
    pub arguments: Vec<String>,
    /// Its `PATH`.
    pub path: OsString,
    /// Its `TART_HOME`, when that is not the one of kinhin.
    pub home: Option<PathBuf>,
    /// What takes its standard error.
    pub errors: File,
}

/// How a program ended.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Outcome {
    /// Whether it succeeded.
    pub is_success: bool,
    /// In words, such as `exit status: 1`.
    pub how: String,
}

impl From<io::Result<ExitStatus>> for Outcome {
    fn from(result: io::Result<ExitStatus>) -> Self {
        let is_success = result.as_ref().is_ok_and(ExitStatus::success);
        let how = result.map_or_else(|error| error.to_string(), |status| status.to_string());
        Self { is_success, how }
    }
}

/// Starts programs that live on when kinhin ends. A trait so that tests need no VM.
pub trait Launcher: Send + Sync {
    /// Starts it, and does not wait for it.
    ///
    /// # Errors
    /// When it does not start.
    fn launch(&self, launch: Launch) -> io::Result<Box<dyn Launched>>;
}

/// A program that was started.
pub trait Launched: Send {
    /// How it ended; `None` while it runs.
    fn outcome(&mut self) -> Option<Outcome>;
}

/// Starts them on this machine.
#[derive(Clone, Copy, Debug)]
pub struct SystemLauncher;

impl Launcher for SystemLauncher {
    fn launch(&self, launch: Launch) -> io::Result<Box<dyn Launched>> {
        check_start(&launch.program, &launch.arguments);
        let own: Vec<_> = own_variables().collect();
        command(launch, &own)
            .spawn()
            .map(|child| -> Box<dyn Launched> { Box::new(child) })
    }
}

/// The program, without the variables `own` of kinhin: tokens can be in there, and it lives long.
fn command(launch: Launch, own: &[OsString]) -> Command {
    let mut command = Command::new(&launch.program);
    command.args(&launch.arguments);
    for name in own {
        command.env_remove(name);
    }
    command.env("PATH", &launch.path);
    command.envs(launch.home.map(|home| (TART_HOME, home)));
    command.stdin(Stdio::null()).stdout(Stdio::null()).stderr(launch.errors);
    // Out of reach of what ends kinhin's own group: a Ctrl-C in its terminal, or launchd.
    #[cfg(unix)]
    std::os::unix::process::CommandExt::process_group(&mut command, 0);
    command
}

impl Launched for Child {
    fn outcome(&mut self) -> Option<Outcome> {
        self.try_wait().transpose().map(Outcome::from)
    }
}

/// A `tart run` of this process.
struct Run {
    program: Box<dyn Launched>,
    /// How it ended, once that was logged. It is kept for who waits for the VM.
    noted: Option<Outcome>,
    /// The VM is gone. The process is kept until it has ended: one that nobody asks for its end stays as a zombie.
    is_removed: bool,
}

/// The VMs this process started. Those of an earlier one run too, but their end is only seen in `tart list`.
pub(super) struct Runs {
    launcher: Arc<dyn Launcher>,
    /// What each `tart run` said.
    folder: PathBuf,
    /// Each until its VM is removed. Held only to add, look and remove.
    started: Mutex<BTreeMap<InstanceId, Run>>,
}

/// What to start for one VM.
pub(super) struct Order {
    pub(super) program: PathBuf,
    pub(super) arguments: Vec<String>,
    pub(super) path: OsString,
    pub(super) home: Option<PathBuf>,
    /// Softnet is between the VM and the network.
    pub(super) has_softnet: bool,
}

impl Runs {
    pub(super) fn new(launcher: Arc<dyn Launcher>, folder: PathBuf) -> Self {
        Self {
            launcher,
            folder,
            started: Mutex::new(BTreeMap::new()),
        }
    }

    /// Starts the VM. Behind Softnet it is watched for a moment, and started again when macOS refuses its network.
    pub(super) async fn start(
        &self,
        files: &dyn Os,
        id: &InstanceId,
        order: &Order,
        services: &Services,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        for attempt in 1..=ATTEMPTS {
            if cancel.is_cancelled() {
                return Err(RuntimeError::Cancelled);
            }
            let mut run = self.launch(files, id, order)?;
            let watched = if order.has_softnet {
                watch(&mut *run, cancel).await
            } else {
                Ok(None)
            };
            let Ok(Some(outcome)) = watched else {
                self.keep(id, run);
                return watched.map(drop);
            };
            // It is all there: the file has what a process wrote as soon as it wrote it.
            let said = self.said(files, id);
            if outcome.is_success {
                self.keep(id, run);
                return Ok(());
            }
            if !said.contains(REFUSED) {
                return Err(failed(id, describe(&outcome, &said, services)));
            }
            let text = format!("macOS refused the VM's network ({attempt}/{ATTEMPTS})");
            services.log.info(id.as_str(), &text);
        }
        let detail = format!(
            "macOS refused {ATTEMPTS} networks for the VM. Other VM or container networks may hold the addresses: \
             `container network list` shows those of Apple container"
        );
        Err(failed(id, detail))
    }

    fn keep(&self, id: &InstanceId, program: Box<dyn Launched>) {
        let run = Run {
            program,
            noted: None,
            is_removed: false,
        };
        self.started().insert(id.clone(), run);
    }

    fn launch(&self, files: &dyn Os, id: &InstanceId, order: &Order) -> Result<Box<dyn Launched>, RuntimeError> {
        let started = self.open_log(files, id).and_then(|errors| {
            let launch = Launch {
                program: order.program.clone(),
                arguments: order.arguments.clone(),
                path: order.path.clone(),
                home: order.home.clone(),
                errors,
            };
            Ok(self.launcher.launch(launch)?)
        });
        started.map_err(|error| {
            let source = io::Error::other(error.to_string());
            let program = order.program.clone();
            Error::Command(CommandError::Launch { program, source }).into()
        })
    }

    /// The file for what the next `tart run` of the VM says, without what the last one said.
    fn open_log(&self, files: &dyn Os, id: &InstanceId) -> Result<File, kinhin_core::Error> {
        create_private_directory(files, &self.folder)?;
        let mode = PRIVATE_FILE_MODE;
        let file = files.open(&self.log(id), OpenHow::OpenOrCreate { mode })?;
        files.truncate(&file, 0)?;
        Ok(file)
    }

    /// How the `tart run` of the VM ended, if this process started it and it has. [`Runs::note_ended`] still tells it.
    pub(super) fn ended(&self, files: &dyn Os, id: &InstanceId, services: &Services) -> Option<RuntimeError> {
        let outcome = self.started().get_mut(id).and_then(|run| {
            let noted = run.noted.clone();
            noted.or_else(|| run.program.outcome())
        })?;
        Some(failed(id, describe(&outcome, &self.said(files, id), services)))
    }

    /// Whether this process started the VM and looks after it.
    pub(super) fn has(&self, id: &InstanceId) -> bool {
        self.started().contains_key(id)
    }

    /// Forgets the `tart run` that has ended, of a VM that another one carries.
    pub(super) fn disown(&self, id: &InstanceId) {
        self.started().remove(id);
    }

    /// Logs which VMs have ended since the last time, and whether there are any.
    pub(super) fn note_ended(&self, files: &dyn Os, services: &Services) -> bool {
        let mut ended = Vec::new();
        self.started().retain(|id, run| {
            if run.noted.is_none() {
                run.noted = run.program.outcome();
                ended.extend(run.noted.clone().map(|outcome| (id.clone(), outcome)));
            }
            !run.is_removed || run.noted.is_none()
        });
        for (id, outcome) in &ended {
            if outcome.is_success {
                services.log.info(id.as_str(), "tart run exited");
            } else {
                let text = format!("tart run ended: {}", describe(outcome, &self.said(files, id), services));
                services.log.warn(id.as_str(), &text);
            }
        }
        !ended.is_empty()
    }

    /// Removes what the VM left here, once it is gone.
    pub(super) fn forget(&self, files: &dyn Os, id: &InstanceId) -> io::Result<()> {
        if let Some(run) = self.started().get_mut(id) {
            run.is_removed = true;
        }
        match files.remove_file(&self.log(id)) {
            Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(()),
            result => result,
        }
    }

    fn log(&self, id: &InstanceId) -> PathBuf {
        self.folder.join(format!("{id}.log"))
    }

    /// Nothing when it cannot be read: that must not hide how the process ended.
    fn said(&self, files: &dyn Os, id: &InstanceId) -> String {
        let bytes = read_bounded(files, &self.log(id), READ).unwrap_or_default();
        String::from_utf8_lossy(&bytes).trim().to_owned()
    }

    fn started(&self) -> MutexGuard<'_, BTreeMap<InstanceId, Run>> {
        self.started.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

/// How `run` ended in the moment after its start; `None` when it goes on.
async fn watch(run: &mut dyn Launched, cancel: &CancellationToken) -> Result<Option<Outcome>, RuntimeError> {
    let until = Instant::now() + WATCHED;
    while Instant::now() < until {
        if let Some(outcome) = run.outcome() {
            return Ok(Some(outcome));
        }
        tokio::select! {
            () = cancel.cancelled() => return Err(RuntimeError::Cancelled),
            () = sleep(LOOK) => {}
        }
    }
    Ok(None)
}

fn describe(outcome: &Outcome, said: &str, services: &Services) -> String {
    if said.is_empty() {
        return outcome.how.clone();
    }
    let told = format!("{}: {}", outcome.how, services.redactor.tail(said, TOLD));
    if said.contains(TOO_MANY) {
        return format!("{told} ({ONLY_TWO})");
    }
    told
}

fn failed(id: &InstanceId, detail: String) -> RuntimeError {
    let what = format!("tart run {id}");
    Error::CommandFailed { what, detail }.into()
}

#[cfg(test)]
mod tests {
    use std::env;

    use super::*;

    /// The program that every system has: this test itself.
    fn launch(arguments: &[&str], errors: File) -> Launch {
        Launch {
            program: env::current_exe().unwrap(),
            arguments: arguments.iter().map(|argument| (*argument).to_owned()).collect(),
            path: env::var_os("PATH").unwrap(),
            home: Some("/big/tart".into()),
            errors,
        }
    }

    async fn end(arguments: &[&str]) -> (Outcome, String) {
        let folder = tempfile::tempdir().unwrap();
        let log = folder.path().join("log");
        let mut run = SystemLauncher
            .launch(launch(arguments, File::create(&log).unwrap()))
            .unwrap();
        let outcome = loop {
            if let Some(outcome) = run.outcome() {
                break outcome;
            }
            sleep(LOOK).await;
        };
        (outcome, std::fs::read_to_string(log).unwrap())
    }

    #[tokio::test]
    async fn a_program_is_started_and_its_end_seen() {
        let (outcome, _) = end(&["no-test-has-this-name"]).await;
        assert!(outcome.is_success, "{outcome:?}");
        let (outcome, said) = end(&["--no-such-option"]).await;
        assert!(!outcome.is_success, "{outcome:?}");
        assert!(said.contains("no-such-option"), "{said}");
    }

    #[test]
    fn it_does_not_get_the_variables_of_kinhin() {
        let errors = File::create(tempfile::tempdir().unwrap().path().join("log")).unwrap();
        let command = command(launch(&[], errors), &["KINHIN_X".into()]);
        let withheld = command.get_envs().find(|(_, value)| value.is_none());
        assert_eq!(withheld.unwrap().0, "KINHIN_X");
        let home = command.get_envs().find(|(name, _)| *name == TART_HOME);
        assert_eq!(home.unwrap().1.unwrap(), "/big/tart");
    }

    #[test]
    fn a_program_that_is_not_there_is_an_error() {
        let folder = tempfile::tempdir().unwrap();
        let errors = File::create(folder.path().join("log")).unwrap();
        let missing = Launch {
            program: folder.path().join("nothing-here"),
            ..launch(&[], errors)
        };
        let error = SystemLauncher.launch(missing).map(drop).unwrap_err();
        assert_eq!(error.kind(), io::ErrorKind::NotFound);
    }

    #[test]
    fn an_end_that_nobody_can_learn_is_a_failure() {
        let outcome = Outcome::from(Err(io::Error::other("no such child")));
        let expected = Outcome {
            is_success: false,
            how: "no such child".to_owned(),
        };
        assert_eq!(outcome, expected);
    }
}
