//! A Linux host or a Mac whose programs only pretend, on a real disk.

use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Arc, LazyLock, Mutex};

use async_trait::async_trait;
use kinhin_config::{Machine, MissedRuns, SandboxProfile, Task, TaskConcurrency, TaskIsolation};
use kinhin_core::clock::SystemClock;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::{Os, SystemOs};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{HostArch, HostOs, Secret, ShellResult};
use kinhin_features::sandbox::{HelperError, LaunchdKeeper, MacHelper, MacParts, SRT_VERSION, Sandbox};
use kinhin_features::tasks::{Attempt, Execution, Executor, SandboxExecutor, StartError};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::FaultyOs;
use tempfile::TempDir;
use tokio_util::sync::CancellationToken;

/// What the look from the inside says when all is well.
pub const HOLDS: &str = "kinhin: the sandbox holds\n";

/// The helper of a Mac, which only pretends.
#[derive(Default)]
pub struct Helper {
    pub is_missing: Mutex<bool>,
    /// The runs that it was asked to end, with how many programs had been started by then.
    pub ended: Mutex<Vec<(PathBuf, PathBuf, usize)>>,
    /// How many processes it finds the next time.
    pub finds: Mutex<usize>,
    runner: Arc<FakeRunner>,
}

impl Helper {
    fn answer<T>(&self, value: T) -> Result<T, HelperError> {
        let missing = HelperError::Unusable("not there".to_owned());
        if *self.is_missing.lock().unwrap() {
            Err(missing)
        } else {
            Ok(value)
        }
    }
}

#[async_trait]
impl MacHelper for Helper {
    async fn ping(&self) -> Result<String, HelperError> {
        self.answer("1.0".to_owned())
    }

    async fn end_run(&self, inside: &Path, outside: &Path) -> Result<usize, HelperError> {
        let started = self.runner.calls().len();
        self.ended
            .lock()
            .unwrap()
            .push((inside.to_owned(), outside.to_owned(), started));
        self.answer(std::mem::take(&mut *self.finds.lock().unwrap()))
    }
}

/// Making one takes longer than all the rest of a test.
pub fn redactor() -> Arc<LogRedactor> {
    static REDACTOR: LazyLock<Arc<LogRedactor>> = LazyLock::new(|| Arc::new(LogRedactor::new().unwrap()));
    Arc::clone(&REDACTOR)
}

pub struct Rig {
    pub folder: TempDir,
    pub os: Arc<FaultyOs>,
    pub runner: Arc<FakeRunner>,
    pub sandbox: Sandbox,
    pub helper: Arc<Helper>,
    /// The programs that are not installed.
    pub missing: Arc<Mutex<BTreeSet<&'static str>>>,
}

impl Rig {
    /// Everything is installed, and the sandbox holds.
    pub fn new() -> Self {
        let rig = Self::with(FakeRunner::new());
        rig.runner.on("--version", [Reply::says("tool v24.1.0 (abc)\n")]);
        rig.runner
            .on("-V", [Reply::says("socat by its authors\nsocat version 1.8.0.0 on\n")]);
        rig.runner.on("/proc/self/ns/ipc", [Reply::says(NAMESPACES)]);
        rig
    }

    /// With the sandbox holding, and then `replies` for what runs in it.
    pub fn running(replies: impl IntoIterator<Item = Reply>) -> Self {
        let rig = Self::new();
        rig.runner
            .on("--settings", [Reply::says(HOLDS)].into_iter().chain(replies));
        rig
    }

    /// A Mac on which an administrator has allowed runs as the user themselves.
    pub fn mac(replies: impl IntoIterator<Item = Reply>) -> Self {
        Self::mac_of("ann\nAnn Lee\nmac\n", replies)
    }

    /// The same, with what it says about the user.
    pub fn mac_of(user: &str, replies: impl IntoIterator<Item = Reply>) -> Self {
        let mut rig = Self::running(replies);
        rig.runner
            .on("DARWIN_USER_TEMP_DIR", [Reply::says("/var/folders/ab/T/\n")]);
        rig.runner.on(
            "/usr/bin/id -un && /usr/bin/id -F && /bin/hostname",
            [Reply::says(user)],
        );
        rig.os.report_owner(0);
        fs::write(rig.at("own-user"), "allow\n").unwrap();
        SystemOs.set_mode(&rig.at("own-user"), 0o600).unwrap();
        rig.sandbox.system = HostOs::MacOs;
        rig
    }

    pub fn with(runner: FakeRunner) -> Self {
        // Windows can name its folder for temporary files in a short form, which is not what the path leads to.
        let temporary = fs::canonicalize(std::env::temp_dir()).unwrap();
        let temporary = text(&temporary).trim_start_matches(r"\\?\").to_owned();
        let folder = TempDir::new_in(temporary).unwrap();
        let base = folder.path().to_owned();
        let package = base.join("npm/lib/srt");
        for (path, text) in [
            ("package.json", format!(r#"{{"version": "{SRT_VERSION}"}}"#)),
            ("dist/cli.js", String::new()),
            ("vendor/seccomp/x64/apply-seccomp", String::new()),
            ("vendor/seccomp/arm64/apply-seccomp", String::new()),
        ] {
            let path = package.join(path);
            fs::create_dir_all(path.parent().unwrap()).unwrap();
            fs::write(&path, text).unwrap();
            SystemOs.set_mode(&path, 0o755).unwrap();
        }
        for name in ["proc", "sockets", "home"] {
            fs::create_dir(base.join(name)).unwrap();
        }
        let (os, runner) = (Arc::new(FaultyOs::new()), Arc::new(runner));
        // Not root, also when these tests run as root, and on Windows, which does not tell.
        os.act_as(1_000);
        os.report_owner(1_000);
        let missing: Arc<Mutex<BTreeSet<&'static str>>> = Arc::default();
        let (away, srt, programs) = (Arc::clone(&missing), package.join("dist/cli.js"), base.join("programs"));
        let redactor = redactor();
        let options = LogOptions {
            echo: false,
            ..LogOptions::default()
        };
        let clock = Arc::new(SystemClock::new());
        let log = Log::new(options, Arc::clone(&redactor), clock, Box::new(std::io::sink())).0;
        let helper = Arc::new(Helper {
            runner: Arc::clone(&runner),
            ..Helper::default()
        });
        let mac = MacParts {
            helper: helper.clone(),
            kinhin: base.join("programs/kinhin"),
            launchd: LaunchdKeeper::new(runner.clone(), os.clone(), log.clone(), &base.join("home")),
            own_user_file: base.join("own-user"),
            exposed: Vec::new(),
        };
        let sandbox = Sandbox {
            commands: runner.clone(),
            os: os.clone(),
            system: HostOs::Linux,
            arch: HostArch::X86_64,
            locate: Arc::new(move |name| {
                let path = if name == "srt" {
                    srt.clone()
                } else {
                    programs.join(name)
                };
                (!away.lock().unwrap().contains(name)).then_some(path)
            }),
            home: base.join("home"),
            support: base.join("home/support"),
            work: base.join("home/support/work"),
            sockets: base.join("sockets"),
            processes: base.join("proc"),
            mac,
            environment: BTreeMap::from([("LANG".to_owned(), "C.UTF-8".to_owned())]),
            probe: Arc::new(Machine),
            redactor,
            log,
        };
        Self {
            folder,
            os,
            runner,
            sandbox,
            helper,
            missing,
        }
    }

    pub fn at(&self, path: &str) -> PathBuf {
        self.folder.path().join(path)
    }

    pub fn run_folder(&self) -> PathBuf {
        self.sandbox.work.join("r1")
    }

    pub fn read(&self, path: &str) -> String {
        fs::read_to_string(self.run_folder().join(path)).unwrap()
    }

    pub async fn start(&self, attempt: Attempt) -> Result<Box<dyn Execution>, StartError> {
        self.start_until(attempt, &CancellationToken::new()).await
    }

    pub async fn start_until(
        &self,
        attempt: Attempt,
        cancel: &CancellationToken,
    ) -> Result<Box<dyn Execution>, StartError> {
        SandboxExecutor(self.sandbox.clone()).start(attempt, cancel).await
    }

    /// Why a task does not run here. Nothing of it may have run, and nothing may be left.
    pub async fn refusal(&self, attempt: Attempt) -> String {
        let error = self.start(attempt).await.err().unwrap();
        self.assert_nothing_is_left();
        match error {
            StartError::Refused(problem) => problem.describe(),
            StartError::Cancelled | StartError::NotPossible(_) | StartError::Failed(_) => {
                panic!("another try would be made: {error}")
            }
        }
    }

    pub fn assert_nothing_is_left(&self) {
        assert!(!self.run_folder().exists());
        assert_eq!(fs::read_dir(self.at("sockets")).unwrap().count(), 0);
        let scripts = self.runner.calls().concat();
        assert!(!scripts.iter().any(|argument| argument.contains("run.sh")));
    }

    /// Lists a process with `arguments`.
    pub fn list_process(&self, id: &str, arguments: &[&str]) {
        fs::create_dir(self.at("proc").join(id)).unwrap();
        fs::write(self.at("proc").join(id).join("cmdline"), arguments.join("\0") + "\0").unwrap();
    }

    pub fn lines(&self) -> Vec<String> {
        let entries = self.sandbox.log.recent(100);
        entries.iter().map(|entry| entry.message.clone()).collect()
    }
}

pub const NAMESPACES: &str = "ipc:[1]\nmnt:[2]\nnet:[3]\npid:[4]\nuser:[5]\n";

pub fn says(exit_code: i32, stdout: &str, stderr: &str) -> Reply {
    Reply::Ends(ShellResult {
        exit_code,
        stdout: stdout.to_owned(),
        stderr: stderr.to_owned(),
    })
}

pub fn attempt(script: &str) -> Attempt {
    Attempt {
        task: Task {
            name: "nightly".to_owned(),
            run: script.to_owned(),
            schedule: None,
            runtime: None,
            image: None,
            isolation: TaskIsolation::Shared,
            profile: SandboxProfile::Generic,
            timeout: 60,
            retries: 0,
            concurrency: TaskConcurrency::Forbid,
            missed: MissedRuns::Skip,
            env: BTreeMap::new(),
            secrets: BTreeMap::new(),
            network: Vec::new(),
            artifacts: Vec::new(),
            allow_read: Vec::new(),
            inspect_tls: false,
            notify: true,
        },
        run: "r1".to_owned(),
        number: 2,
        environment: BTreeMap::new(),
        secrets: BTreeMap::new(),
        notes: tokio::sync::mpsc::unbounded_channel().0,
    }
}

pub fn secret(name: &str, value: &str) -> BTreeMap<String, Secret<String>> {
    BTreeMap::from([(name.to_owned(), Secret::new(value.to_owned()))])
}

/// `path` as a string for comparisons.
pub fn text(path: &Path) -> String {
    path.to_str().unwrap().to_owned()
}
