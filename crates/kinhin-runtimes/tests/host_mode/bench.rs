//! A runtime on a disk of its own, and the line its programs are on.

use std::collections::BTreeMap;
use std::env::{self, consts::EXE_SUFFIX};
use std::fs;
use std::io::{self, BufRead, BufReader, ErrorKind, Read};
use std::net::{TcpListener, TcpStream};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::{Duration, Instant};

use kinhin_bootstrap::{HostCommand, HostFile, HostRegistration, HostRunner};
use kinhin_core::clock::SystemClock;
use kinhin_core::command::{Reach, SystemRunner};
use kinhin_core::host::OS;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::Os;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{HostSandboxMode, InstanceId, InstanceNaming, RepoRoute, Runtime, RuntimeError, ShellResult};
use kinhin_runtimes::{Error, HostAgent, HostRuntime, HostSettings, Services};
use kinhin_testkit::os::FaultyOs;
use tokio_util::sync::CancellationToken;

/// Longer than anything here takes on a busy machine.
pub const PATIENCE: Duration = Duration::from_secs(30);

pub struct Bench {
    pub settings: HostSettings,
    pub files: Arc<FaultyOs>,
    pub log: Log,
    /// Where the programs connect to.
    pub address: String,
}

impl Bench {
    /// A bench at `disk` whose programs connect to `address`. The runner agent is installed.
    pub fn on(disk: &Path, address: String) -> Self {
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let clock = Arc::new(SystemClock::new());
        let (log, _writer) = Log::new(LogOptions::default(), redactor, clock, Box::new(io::sink()));
        let supervisor = env::current_exe().unwrap();
        let bench = Self {
            settings: HostSettings::new(disk.to_path_buf(), supervisor, HostSandboxMode::Unisolated),
            files: Arc::new(FaultyOs::new()),
            log,
            address,
        };
        bench.install("gitea-runner");
        bench
    }

    /// This program under another name, as which it does something else.
    pub fn install(&self, name: &str) -> PathBuf {
        let program = self.agents().join(format!("{name}{EXE_SUFFIX}"));
        fs::create_dir_all(program.parent().unwrap()).unwrap();
        let own = env::current_exe().unwrap();
        // The disk for short-lived files can be another one. macOS kills a program that starts just as its file gets another
        // name, such as the next test, and copies without using space.
        if !program.exists() && (cfg!(target_os = "macos") || fs::hard_link(&own, &program).is_err()) {
            fs::copy(own, &program).unwrap();
        }
        program
    }

    pub fn agents(&self) -> PathBuf {
        self.settings.support.join("host-runner")
    }

    /// GitHub's runner, as far as kinhin knows it. Returns its folder.
    pub fn install_github(&self) -> PathBuf {
        self.install("actions-runner/bin/Runner.Listener");
        let folder = self.agents().join("actions-runner");
        fs::write(folder.join("run.cmd"), "@\"%~dp0bin\\Runner.Listener.exe\" run\r\n").unwrap();
        let script = folder.join("run.sh");
        fs::write(&script, "#!/bin/sh\n\"${0%/*}/bin/Runner.Listener\" run\n").unwrap();
        self.files.set_mode(&script, 0o700).unwrap();
        folder
    }

    pub fn runtime(&self) -> HostRuntime {
        let services = Services {
            runner: Arc::new(SystemRunner::new(Reach::Group)),
            redactor: Arc::new(LogRedactor::new().unwrap()),
            log: self.log.clone(),
        };
        HostRuntime::new(
            self.settings.clone(),
            InstanceNaming::default(),
            self.files.clone(),
            services,
        )
    }

    pub fn folder(&self) -> PathBuf {
        self.settings.support.join("host-instances").join(id().as_str())
    }

    pub async fn provision(&self) -> Result<(), RuntimeError> {
        self.runtime()
            .provision(&id(), &route(), &CancellationToken::new())
            .await
    }

    pub async fn register(&self, registration: HostRegistration) -> Result<ShellResult, RuntimeError> {
        let (runtime, never) = (self.runtime(), CancellationToken::new());
        runtime
            .exec_registration(&id(), None, registration.to_text(), PATIENCE, &never)
            .await
    }

    /// Runners of an instance that is there now, one for each of `manners`.
    pub fn runners(&self, manners: &[&str]) -> HostRegistration {
        let runners = manners.iter().enumerate();
        let runners = runners.map(|(index, manner)| runner(index + 1, &["daemon", &self.address, manner]));
        HostRegistration {
            agent: HostAgent::Gitea,
            runners: runners.collect(),
        }
    }

    pub async fn start(&self, manners: &[&str]) -> ShellResult {
        self.provision().await.unwrap();
        self.register(self.runners(manners)).await.unwrap()
    }

    pub async fn teardown(&self) {
        self.runtime().teardown(&id()).await.unwrap();
        assert!(!self.folder().exists());
    }
}

/// Adds `words` to what registers the first runner of `registration`.
pub fn register_with(registration: &mut HostRegistration, words: &[&str]) {
    let register = registration.runners[0].register.as_mut().unwrap();
    register.arguments.extend(words.iter().map(|word| (*word).to_owned()));
}

/// A runner that registers without trouble.
pub fn runner(number: usize, run: &[&str]) -> HostRunner {
    let file = |name: &str, content: &str| HostFile {
        name: name.to_owned(),
        content: content.to_owned(),
    };
    let arguments = |command: &[&str]| {
        let words = ["-c", "config.yaml"].iter().chain(command);
        HostCommand {
            program: HostAgent::Gitea.program(OS).to_owned(),
            arguments: words.map(|word| (*word).to_owned()).collect(),
            environment: BTreeMap::new(),
        }
    };
    HostRunner {
        folder: format!("gitea-{number}"),
        folders: vec!["joblogs".to_owned()],
        config: Some(file("config.yaml", "log: {}\n")),
        token: Some(file(".kinhin-token", "TOKEN")),
        register: Some(arguments(&["register"])),
        refusal: None,
        run: arguments(run),
        input: None,
        settles: false,
        removal: None,
    }
}

pub fn id() -> InstanceId {
    InstanceNaming::default().instance_id("kinhin-1").unwrap()
}

pub fn route() -> RepoRoute {
    RepoRoute::new("acme/web", "", true, PATIENCE)
}

/// The error of the runtimes inside `error`.
pub fn provider(error: &RuntimeError) -> &Error {
    let RuntimeError::Provider(provider) = error else {
        panic!("not a provider's error: {error}");
    };
    provider.downcast_ref().unwrap()
}

/// Where the programs connect to.
pub struct Line(TcpListener);

impl Line {
    pub fn open() -> Self {
        let listener = TcpListener::bind(("127.0.0.1", 0)).unwrap();
        listener.set_nonblocking(true).unwrap();
        Self(listener)
    }

    pub fn address(&self) -> String {
        self.0.local_addr().unwrap().to_string()
    }

    /// Waits for as many programs as `names`, which it checks. A name can come more than once.
    pub fn expect(&self, names: &[&str]) -> Vec<TcpStream> {
        let mut programs: Vec<_> = names.iter().map(|_| self.next()).collect();
        programs.sort_by(|(one, _), (other, _)| one.cmp(other));
        assert_eq!(programs.iter().map(|(name, _)| name).collect::<Vec<_>>(), names);
        programs.into_iter().map(|(_, stream)| stream).collect()
    }

    fn next(&self) -> (String, TcpStream) {
        let limit = Instant::now() + PATIENCE;
        loop {
            if let Some(program) = self.waiting() {
                return program;
            }
            assert!(Instant::now() < limit, "no program connected");
            std::thread::sleep(Duration::from_millis(10));
        }
    }

    /// A program that has connected already, if there is one.
    pub fn waiting(&self) -> Option<(String, TcpStream)> {
        match self.0.accept() {
            Ok((stream, _)) => {
                stream.set_nonblocking(false).unwrap();
                let mut name = String::new();
                let read = BufReader::new(stream.try_clone().unwrap()).read_line(&mut name);
                // One that was ended before it said its name is not there any more.
                read.ok().map(|_| (name.trim().to_owned(), stream))
            }
            Err(error) => {
                assert_eq!(error.kind(), ErrorKind::WouldBlock);
                None
            }
        }
    }
}

/// Whether the program at the other end ends within `patience`.
pub fn ends(stream: &mut TcpStream, patience: Duration) -> bool {
    stream.set_read_timeout(Some(patience)).unwrap();
    match stream.read(&mut [0]) {
        Ok(count) => count == 0,
        Err(error) => !matches!(error.kind(), ErrorKind::WouldBlock | ErrorKind::TimedOut),
    }
}

pub fn all_ended(programs: Vec<TcpStream>) -> bool {
    // Their end was waited for already.
    programs
        .into_iter()
        .all(|mut program| ends(&mut program, Duration::from_secs(1)))
}

pub fn all_run(programs: &mut [TcpStream]) -> bool {
    programs
        .iter_mut()
        .all(|program| !ends(program, Duration::from_millis(50)))
}
