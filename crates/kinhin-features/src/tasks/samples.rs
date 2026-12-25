//! What the tests of tasks share.

use std::collections::{BTreeMap, VecDeque};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime};
use std::{fs, io};

use async_trait::async_trait;
use kinhin_config::{CronExpression, MissedRuns, SandboxProfile, Task, TaskConcurrency, TaskIsolation, TaskSchedule};
use kinhin_core::clock::{Clock, SystemClock};
use kinhin_core::command::OnText;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{Secret, Timestamp};
use kinhin_testkit::os::FaultyOs;
use tempfile::TempDir;
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use super::{Attempt, Execution, Executor, LostError, Note, StartError, TaskRunner, TaskSecrets, TaskStore};

/// Noon on the day of the tests.
pub(super) const NOON: &str = "2026-06-10T12:00:00Z";

pub(super) fn date(text: &str) -> Timestamp {
    Timestamp::parse_iso8601(text).unwrap()
}

/// A task that only runs on request, with what the config says by default.
pub(super) fn task(name: &str) -> Task {
    Task {
        name: name.to_owned(),
        run: "make report".to_owned(),
        schedule: None,
        runtime: None,
        image: None,
        isolation: TaskIsolation::None,
        profile: SandboxProfile::Generic,
        timeout: 3_600,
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
    }
}

/// One that runs at each full hour.
pub(super) fn hourly(name: &str) -> Task {
    Task {
        schedule: Some(TaskSchedule::Cron {
            expression: CronExpression::parse("0 * * * *").unwrap(),
            time_zone: "UTC".to_owned(),
            is_zone_written: true,
        }),
        ..task(name)
    }
}

pub(crate) fn redactor() -> Arc<LogRedactor> {
    Arc::new(LogRedactor::new().unwrap())
}

/// A log that is only kept in memory.
pub(crate) fn log(redactor: &Arc<LogRedactor>) -> Log {
    let options = LogOptions {
        echo: false,
        ..LogOptions::default()
    };
    let clock = Arc::new(SystemClock::new());
    Log::new(options, Arc::clone(redactor), clock, Box::new(io::sink())).0
}

/// The lines that were logged.
pub(crate) fn lines(log: &Log) -> Vec<String> {
    log.recent(100).iter().map(|entry| entry.message.clone()).collect()
}

/// Goes with the time of tokio, which a test stops. A test can set the date.
pub(crate) struct TestClock {
    start: Instant,
    /// The date when `start` was.
    date: Mutex<SystemTime>,
}

impl TestClock {
    pub(crate) fn noon() -> Arc<Self> {
        let clock = Self {
            start: Instant::now(),
            date: Mutex::new(SystemTime::UNIX_EPOCH),
        };
        clock.set(NOON);
        Arc::new(clock)
    }

    /// Sets the date and time, as a user or the network does.
    pub(super) fn set(&self, text: &str) {
        let seconds = Duration::from_secs_f64(date(text).unix_seconds());
        *self.date.lock().unwrap() = SystemTime::UNIX_EPOCH + seconds - self.elapsed();
    }
}

impl Clock for TestClock {
    fn wall(&self) -> SystemTime {
        *self.date.lock().unwrap() + self.elapsed()
    }

    fn awake(&self) -> Duration {
        self.elapsed()
    }

    fn elapsed(&self) -> Duration {
        self.start.elapsed()
    }
}

/// What one try does.
#[derive(Clone, Default)]
pub(super) struct Script {
    /// It does not start.
    pub(super) refusal: Option<StartError>,
    /// What it tells before it starts.
    pub(super) tells: Vec<Note>,
    /// What it tells at the very moment it starts or is refused.
    pub(super) tells_last: Option<Note>,
    pub(super) prints: Vec<String>,
    /// It goes on until it is stopped.
    pub(super) holds: bool,
    pub(super) code: i32,
    /// Nobody knows how it ended.
    pub(super) lost: Option<String>,
    /// The files it leaves, or why they cannot be read.
    pub(super) files: Option<Result<Vec<String>, String>>,
    /// What cannot be removed.
    pub(super) leftover: Option<String>,
}

/// Runs nothing, but answers as if.
#[derive(Default)]
pub(super) struct FakeExecutor {
    scripts: Mutex<VecDeque<Script>>,
    pub(super) attempts: Mutex<Vec<Attempt>>,
    pub(super) destroyed: Arc<Mutex<usize>>,
    pub(super) sweeps: Mutex<usize>,
}

impl FakeExecutor {
    /// The tries go like this in turn, and the last script counts for all that follow.
    pub(super) fn new(scripts: impl IntoIterator<Item = Script>) -> Arc<Self> {
        Arc::new(Self {
            scripts: Mutex::new(scripts.into_iter().collect()),
            ..Self::default()
        })
    }

    fn next(&self) -> Script {
        let mut scripts = self.scripts.lock().unwrap();
        let script = scripts.pop_front().unwrap_or_default();
        if scripts.is_empty() {
            scripts.push_back(script.clone());
        }
        script
    }
}

#[async_trait]
impl Executor for FakeExecutor {
    async fn start(&self, attempt: Attempt, _: &CancellationToken) -> Result<Box<dyn Execution>, StartError> {
        self.attempts.lock().unwrap().push(attempt.clone());
        let script = self.next();
        for note in script.tells.clone() {
            attempt.tell(note);
            sleep(Duration::from_secs(1)).await;
        }
        if let Some(note) = script.tells_last.clone() {
            attempt.tell(note);
        }
        match script.refusal.clone() {
            Some(error) => Err(error),
            None => Ok(Box::new(FakeExecution {
                script,
                destroyed: Arc::clone(&self.destroyed),
            })),
        }
    }

    async fn sweep(&self) {
        *self.sweeps.lock().unwrap() += 1;
    }
}

struct FakeExecution {
    script: Script,
    destroyed: Arc<Mutex<usize>>,
}

#[async_trait]
impl Execution for FakeExecution {
    async fn run(&self, cancel: &CancellationToken, on_text: &mut OnText<'_>) -> Result<i32, LostError> {
        for text in &self.script.prints {
            assert_ne!(text, "PANIC");
            on_text(text);
            tokio::time::sleep(Duration::from_millis(600)).await;
        }
        if self.script.holds {
            cancel.cancelled().await;
            return Err(LostError::Cancelled);
        }
        self.script
            .lost
            .clone()
            .map_or(Ok(self.script.code), |why| Err(LostError::Lost(why)))
    }

    async fn collect(&self, _: &[String], destination: &Path) -> Result<Vec<String>, String> {
        let files = self.script.files.clone().unwrap_or(Ok(Vec::new()))?;
        fs::create_dir_all(destination).unwrap();
        for file in &files {
            fs::write(destination.join(file), file).unwrap();
        }
        Ok(files)
    }

    async fn destroy(&self) -> Result<(), String> {
        *self.destroyed.lock().unwrap() += 1;
        self.script.leftover.clone().map_or(Ok(()), Err)
    }
}

/// Values by the name they are stored under.
pub(super) struct FakeSecrets(pub(super) BTreeMap<String, Result<String, String>>);

impl TaskSecrets for FakeSecrets {
    fn read(&self, item: &str) -> Result<Option<Secret<String>>, String> {
        self.0
            .get(item)
            .cloned()
            .transpose()
            .map(|value| value.map(Secret::new))
    }
}

/// A runner with a folder of its own.
pub(super) struct Bench {
    folder: TempDir,
    pub(super) os: Arc<FaultyOs>,
    pub(super) clock: Arc<TestClock>,
    pub(super) executor: Arc<FakeExecutor>,
    pub(super) runner: TaskRunner,
}

impl Bench {
    pub(super) fn new(scripts: impl IntoIterator<Item = Script>) -> Self {
        Self::with_secrets(scripts, &[])
    }

    pub(super) fn with_secrets(
        scripts: impl IntoIterator<Item = Script>,
        secrets: &[(&str, Result<&str, &str>)],
    ) -> Self {
        let folder = TempDir::new().unwrap();
        let (os, clock, redactor) = (Arc::new(FaultyOs::new()), TestClock::noon(), redactor());
        let log = log(&redactor);
        let executor = FakeExecutor::new(scripts);
        let owned = |value: Result<&str, &str>| value.map(ToOwned::to_owned).map_err(ToOwned::to_owned);
        let secrets = secrets.iter().map(|(item, value)| ((*item).to_owned(), owned(*value)));
        let runner = TaskRunner {
            executor: executor.clone(),
            secrets: Arc::new(FakeSecrets(secrets.collect())),
            store: TaskStore::new(folder.path().join("tasks"), os.clone(), clock.clone(), log.clone()),
            os: os.clone(),
            clock: clock.clone(),
            redactor,
            log,
        };
        Self {
            folder,
            os,
            clock,
            executor,
            runner,
        }
    }

    /// The folder of the store.
    pub(super) fn root(&self) -> PathBuf {
        self.folder.path().join("tasks")
    }
}
