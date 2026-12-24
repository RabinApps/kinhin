//! What a command gets from the process it runs in, as values, so that tests can run commands without one.

use std::collections::BTreeMap;
use std::env;
use std::ffi::OsString;
use std::future::Future;
use std::io::{self, Write};
use std::path::PathBuf;
use std::pin::Pin;
use std::sync::Arc;

use kinhin_core::clock::{Clock, SystemClock};
use kinhin_core::credentials;
use kinhin_core::host::boot_id;
use kinhin_core::log::{Log, LogOptions, LogWriter};
use kinhin_core::os::{Os, SystemOs};
use kinhin_core::paths::{Paths, Platform, Surroundings};
use kinhin_core::redact::LogRedactor;
use kinhin_daemon::{Client, EndRequests, ThisMachine, Timings, Workshop, socket_path};
use kinhin_domain::{BuildKind, InstanceNaming};

use crate::failure::{Failure, NEEDS_ATTENTION};
use crate::output::Output;

/// Is done when the process is asked to end.
pub type EndRequest = Pin<Box<dyn Future<Output = ()> + Send>>;

/// The process a command runs in.
pub struct Process {
    /// The command line, with the name of the program first.
    pub arguments: Vec<OsString>,
    /// The environment.
    pub environment: BTreeMap<OsString, OsString>,
    /// The user's home folder.
    pub home: PathBuf,
    /// The current folder.
    pub working_directory: PathBuf,
    /// Where short-lived files go.
    pub temporary_directory: PathBuf,
    /// Standard output.
    pub stdout: Box<dyn Write + Send>,
    /// Standard error.
    pub stderr: Box<dyn Write + Send>,
    /// Standard error once more, for the log.
    pub log: Box<dyn Write + Send>,
    /// The date.
    pub clock: Arc<dyn Clock>,
    /// Compiles what masks credentials.
    pub redactor: fn() -> Result<LogRedactor, regex::Error>,
    /// Starts to listen for requests to end the process, which then no longer kill it.
    pub listen: fn() -> io::Result<EndRequest>,
    /// Reaches the daemon whose socket is at a path.
    pub connect: Box<dyn Fn(PathBuf) -> Client + Send + Sync>,
}

impl Process {
    /// This process.
    #[must_use]
    pub fn current() -> Self {
        Self {
            arguments: env::args_os().collect(),
            environment: env::vars_os().collect(),
            home: env::home_dir().unwrap_or_default(),
            // Only a relative `KINHIN_SUPPORT_DIR` needs it.
            working_directory: env::current_dir().unwrap_or_default(),
            temporary_directory: env::temp_dir(),
            stdout: Box::new(io::stdout()),
            stderr: Box::new(io::stderr()),
            log: Box::new(io::stderr()),
            clock: Arc::new(SystemClock::new()),
            redactor: LogRedactor::new,
            listen,
            connect: Box::new(Client::new),
        }
    }

    pub(crate) fn split(self) -> (Machine, Output) {
        let machine = Machine {
            arguments: self.arguments,
            environment: self.environment,
            home: self.home,
            working_directory: self.working_directory,
            temporary_directory: self.temporary_directory,
            log: self.log,
            clock: self.clock,
            redactor: self.redactor,
            listen: self.listen,
            connect: self.connect,
        };
        (machine, Output::new(self.stdout, self.stderr))
    }
}

fn listen() -> io::Result<EndRequest> {
    EndRequests::listen().map(|mut requests| -> EndRequest { Box::pin(async move { requests.next().await }) })
}

/// A [`Process`] without its output.
pub(crate) struct Machine {
    pub(crate) arguments: Vec<OsString>,
    environment: BTreeMap<OsString, OsString>,
    home: PathBuf,
    working_directory: PathBuf,
    temporary_directory: PathBuf,
    log: Box<dyn Write + Send>,
    pub(crate) clock: Arc<dyn Clock>,
    redactor: fn() -> Result<LogRedactor, regex::Error>,
    listen: fn() -> io::Result<EndRequest>,
    connect: Box<dyn Fn(PathBuf) -> Client + Send + Sync>,
}

impl Machine {
    fn variable(&self, name: &str) -> Option<OsString> {
        self.environment.get(&OsString::from(name)).cloned()
    }

    pub(crate) fn paths(&self) -> Paths {
        let surroundings = Surroundings {
            home: self.home.clone(),
            working_directory: self.working_directory.clone(),
            support_directory: self.variable("KINHIN_SUPPORT_DIR"),
            xdg_data_home: self.variable("XDG_DATA_HOME"),
            local_app_data: self.variable("LOCALAPPDATA"),
        };
        Paths::new(Platform::CURRENT, &surroundings)
    }

    pub(crate) fn client(&self) -> Client {
        (self.connect)(socket_path(&self.paths()))
    }

    /// What masks credentials. The patterns are part of the program, so this only fails when one was written wrong.
    pub(crate) fn redactor(&self) -> Result<LogRedactor, Failure> {
        (self.redactor)().map_err(|error| Failure::new(format!("cannot mask credentials: {error}"), NEEDS_ATTENTION))
    }

    /// Listens for requests to end the process.
    pub(crate) fn listen(&self) -> Result<EndRequest, Failure> {
        (self.listen)().map_err(|error| Failure::new(format!("cannot listen for signals: {error}"), NEEDS_ATTENTION))
    }

    /// Everything an engine is made of on this machine, and the writer of its log.
    pub(crate) fn workshop(self) -> Result<(Workshop, LogWriter), Failure> {
        let paths = self.paths();
        let prefix = self.variable("KINHIN_INSTANCE_PREFIX");
        let prefix = prefix.map(|prefix| prefix.to_string_lossy().into_owned());
        let naming = InstanceNaming::resolve(prefix.as_deref(), BuildKind::CURRENT)
            .map_err(|error| Failure::new(error.to_string(), NEEDS_ATTENTION))?;
        let redactor = Arc::new(self.redactor()?);
        let os: Arc<dyn Os> = Arc::new(SystemOs);
        let options = LogOptions {
            naming: naming.clone(),
            ..LogOptions::default()
        };
        let path = self.variable("PATH");
        let docker = own_docker(self.variable("KINHIN_DOCKER_PATH"), BuildKind::CURRENT);
        let (log, writer) = Log::new(options, Arc::clone(&redactor), Arc::clone(&self.clock), self.log);
        let machine = ThisMachine {
            support: paths.support().to_owned(),
            home: self.home.clone(),
            path,
            docker,
            temporary_directory: self.temporary_directory,
            os: Arc::clone(&os),
            clock: Arc::clone(&self.clock),
            log: log.clone(),
            redactor: Arc::clone(&redactor),
            naming: naming.clone(),
        };
        let credentials = credentials::Settings {
            os: Arc::clone(&os),
            log: log.clone(),
            redactor: Arc::clone(&redactor),
            platform: Platform::CURRENT,
            support: paths.support().to_owned(),
            environment: self.environment.into_iter().collect(),
        };
        let workshop = Workshop {
            paths,
            home: self.home,
            os,
            clock: self.clock,
            log,
            redactor,
            naming,
            credentials,
            outside: Arc::new(machine),
            boot_id: boot_id(),
            timings: Timings::default(),
        };
        Ok((workshop, writer))
    }
}

/// The `docker` that a test brings along. Release builds ignore it: whoever can set a variable must not choose what the
/// daemon runs.
fn own_docker(path: Option<OsString>, build: BuildKind) -> Option<PathBuf> {
    path.filter(|_| build == BuildKind::Debug).map(PathBuf::from)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_a_debug_build_takes_a_docker_from_the_environment() {
        let path = || Some(OsString::from("/tmp/docker"));
        assert_eq!(own_docker(path(), BuildKind::Debug), Some(PathBuf::from("/tmp/docker")));
        assert_eq!(own_docker(path(), BuildKind::Release), None);
        assert_eq!(own_docker(None, BuildKind::Debug), None);
    }
}
