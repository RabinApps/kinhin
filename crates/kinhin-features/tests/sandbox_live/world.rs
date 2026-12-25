//! A made-up home with decoys, and the sandbox for it.

use std::collections::BTreeMap;
use std::ffi::OsString;
use std::fs;
use std::io::{BufRead, BufReader};
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::Arc;

use kinhin_config::{MissedRuns, SandboxProfile, Task, TaskConcurrency, TaskIsolation, TaskRuntime};
use kinhin_core::clock::SystemClock;
use kinhin_core::command::{Reach, SystemRunner};
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::{Os, SystemOs};
use kinhin_core::redact::LogRedactor;
use kinhin_core::{executable, host};
use kinhin_domain::Secret;
use kinhin_features::sandbox::{HelperProcess, LaunchdKeeper, MacParts, OWN_USER_FILE, Sandbox};
use kinhin_features::tasks::{Attempt, Execution, Executor, SandboxExecutor, StartError};
use tempfile::TempDir;
use tokio_util::sync::CancellationToken;

pub struct World {
    folder: TempDir,
    pub sandbox: Sandbox,
}

/// A program of the user that goes on until the test ends.
pub struct Background(Child);

impl Drop for Background {
    fn drop(&mut self) {
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}

impl World {
    pub async fn new() -> Self {
        // Short: the path of a socket holds about 100 characters.
        let folder = tempfile::Builder::new().prefix("kh-").tempdir_in("/tmp").unwrap();
        let base = folder.path();
        for (path, text) in [
            ("home/.ssh/id_ed25519", "DECOY-SSH"),
            ("home/.aws/credentials", "DECOY-UNLISTED"),
            ("home/support/config.yaml", "DECOY-SUPPORT"),
            ("home/support/work/sibling/secrets/TOKEN", "DECOY-SIBLING"),
            ("elsewhere", "DECOY-TMP"),
        ] {
            fs::create_dir_all(base.join(path).parent().unwrap()).unwrap();
            fs::write(base.join(path), text).unwrap();
        }
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let options = LogOptions {
            echo: false,
            ..LogOptions::default()
        };
        let clock = Arc::new(SystemClock::new());
        let log = Log::new(options, Arc::clone(&redactor), clock, Box::new(std::io::sink())).0;
        let path = std::env::var_os("PATH");
        let (commands, os) = (Arc::new(SystemRunner::new(Reach::Group)), Arc::new(SystemOs));
        // Linux does not look at them.
        let kinhin = PathBuf::from(std::env::var_os("KINHIN_SANDBOX_PROGRAM").unwrap_or_default());
        let mac = MacParts {
            helper: Arc::new(HelperProcess::beside(&kinhin, commands.clone())),
            kinhin,
            launchd: LaunchdKeeper::new(commands.clone(), os.clone(), log.clone(), &base.join("home")),
            own_user_file: OWN_USER_FILE.into(),
            exposed: Vec::new(),
        };
        let sandbox = Sandbox {
            commands,
            os,
            mac,
            system: host::OS,
            arch: host::ARCH,
            locate: Arc::new(move |name| find(name, path.as_ref())),
            home: base.join("home"),
            support: base.join("home/support"),
            work: base.join("home/support/work"),
            sockets: PathBuf::from("/tmp"),
            processes: PathBuf::from("/proc"),
            environment: BTreeMap::from([("LANG".to_owned(), "C.UTF-8".to_owned())]),
            probe: Arc::new(kinhin_config::Machine),
            redactor,
            log,
        };
        let status = sandbox.status().await;
        assert!(
            status.is_usable(),
            "the sandbox cannot be tried here: {:#?}",
            status.checks
        );
        Self { folder, sandbox }
    }

    pub fn path(&self, path: &str) -> PathBuf {
        self.folder.path().join(path)
    }

    /// The path as text for a script. It has no character that a shell reads.
    pub fn at(&self, path: &str) -> String {
        self.path(path).to_str().unwrap().to_owned()
    }

    pub fn run_folder(&self, run: &str) -> PathBuf {
        self.sandbox.work.join(run)
    }

    pub async fn start(&self, attempt: Attempt) -> Result<Box<dyn Execution>, StartError> {
        let executor = SandboxExecutor(self.sandbox.clone());
        executor.start(attempt, &CancellationToken::new()).await
    }

    /// What `script` prints as a task. It has to come to its end.
    pub async fn attack_with(&self, script: &str, change: impl FnOnce(&mut Attempt)) -> String {
        let mut attempt = attempt("attacker", &format!("echo ATTACK-RAN\n{script}\nexit 0"));
        change(&mut attempt);
        let execution = self.start(attempt).await.unwrap();
        let (code, text) = finish(&*execution, &CancellationToken::new()).await;
        execution.destroy().await.unwrap();
        assert!(!self.run_folder("attacker").exists());
        assert_eq!(code, Ok(0), "{text}");
        assert!(text.contains("ATTACK-RAN"), "{text}");
        text
    }

    pub async fn attack(&self, script: &str) -> String {
        self.attack_with(script, |_| {}).await
    }

    /// What `script` prints outside of the sandbox.
    pub fn outside(&self, script: &str) -> String {
        let mut command = Command::new("/bin/bash");
        let output = command.arg("-c").arg(script).current_dir(self.folder.path()).output();
        let output = output.unwrap();
        format!(
            "{}{}",
            String::from_utf8_lossy(&output.stdout),
            String::from_utf8_lossy(&output.stderr)
        )
    }

    /// Starts a program of the user, and waits until it says that it is ready.
    pub fn background(&self, script: &str) -> Background {
        let mut command = Command::new("/bin/bash");
        command.arg("-c").arg(script).current_dir(self.folder.path());
        let mut child = command.stdout(Stdio::piped()).spawn().unwrap();
        let lines = BufReader::new(child.stdout.take().unwrap()).lines();
        let is_ready = lines.map_while(Result::ok).any(|line| line == "ready");
        let background = Background(child);
        assert!(is_ready, "it never got ready: {script}");
        background
    }
}

/// `srt` and the rest, first where the script put them.
fn find(name: &str, path: Option<&OsString>) -> Option<PathBuf> {
    let given = std::env::var_os("KINHIN_SANDBOX_TOOLS").map(|folder| Path::new(&folder).join(name));
    let given = given.filter(|program| SystemOs.check_executable(program).is_ok());
    given.or_else(|| executable::find(&SystemOs, name, None, path.map(OsString::as_os_str), &[]))
}

pub fn attempt(run: &str, script: &str) -> Attempt {
    Attempt {
        task: Task {
            name: run.to_owned(),
            run: script.to_owned(),
            schedule: None,
            runtime: Some(TaskRuntime::Sandboxed),
            image: None,
            isolation: TaskIsolation::Shared,
            profile: SandboxProfile::Generic,
            timeout: 600,
            retries: 0,
            concurrency: TaskConcurrency::Forbid,
            missed: MissedRuns::Skip,
            env: BTreeMap::new(),
            secrets: BTreeMap::new(),
            network: Vec::new(),
            artifacts: Vec::new(),
            allow_read: Vec::new(),
            inspect_tls: false,
            notify: false,
        },
        run: run.to_owned(),
        number: 1,
        environment: BTreeMap::new(),
        secrets: BTreeMap::new(),
        notes: tokio::sync::mpsc::unbounded_channel().0,
    }
}

pub fn secret(name: &str, value: &str) -> BTreeMap<String, Secret<String>> {
    BTreeMap::from([(name.to_owned(), Secret::new(value.to_owned()))])
}

/// Runs it to its end, and returns that with all that it printed.
pub async fn finish(execution: &dyn Execution, cancel: &CancellationToken) -> (Result<i32, String>, String) {
    finish_with(execution, cancel, &mut |_| {}).await
}

/// The same, with all that was printed so far given to `watch` each time.
pub async fn finish_with(
    execution: &dyn Execution,
    cancel: &CancellationToken,
    watch: &mut (dyn FnMut(&str) + Send),
) -> (Result<i32, String>, String) {
    let mut text = String::new();
    let mut keep = |piece: &str| {
        text.push_str(piece);
        watch(&text);
    };
    let ended = execution.run(cancel, &mut keep).await;
    (ended.map_err(|error| error.to_string()), text)
}

/// Whether a process has `marker` in its arguments.
pub fn is_alive(marker: &str) -> bool {
    let found = Command::new("pgrep").args(["-f", marker]).output().unwrap();
    found.status.success()
}

/// A name that nothing else has.
pub fn unique(name: &str) -> String {
    let mut random = [0; 4];
    SystemOs.random(&mut random).unwrap();
    format!("kinhin-{name}-{:08x}", u32::from_be_bytes(random))
}
