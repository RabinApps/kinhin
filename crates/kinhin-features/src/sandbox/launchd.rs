//! Puts the `launchd` of the login session back as it was after a run that kept its connection to it: the profile `xcode` as
//! the user themselves, because `xcodebuild` opens no project without one. `SandboxLaunchdKeeper.swift`.
//!
//! `launchd` asks no sandbox before it disables, enables or removes a job, so such a run can do all three, and a job that is
//! disabled stays so. Which jobs are disabled and which are loaded is noted before the run. After it what changed is enabled
//! or disabled again, and what is gone and has a file in a folder of `LaunchAgents` is loaded again.
//!
//! It undoes and does not prevent. What the run read, a job that it started, and a removed job without such a file stay as the
//! run left them, and so does everything when kinhin dies before the run ends. What the user or another program changed in the
//! same time is put back too, because nobody can tell the two apart.

use std::collections::{BTreeMap, BTreeSet};
use std::ffi::OsStr;
use std::io::Cursor;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;

use kinhin_core::command::{Command, CommandRunner};
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::state_file::read_bounded;
use tokio::task::spawn_blocking;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

/// What goes to the log.
const COMPONENT: &str = "sandbox";
/// `launchctl` answers at once.
const ANSWER: Duration = Duration::from_secs(30);
/// How often a job is loaded again: `launchd` can still be taking it down.
const LOADS: u32 = 3;
/// How long it waits in between.
const PAUSE: Duration = Duration::from_millis(300);
/// The file of a job is no larger.
const JOB: u64 = 1024 * 1024;

/// The jobs of the login session.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
struct Snapshot {
    /// Those that `launchctl print-disabled` lists, and whether they are.
    disabled: BTreeMap<String, bool>,
    /// The names of those that are loaded.
    loaded: BTreeSet<String>,
}

#[derive(Debug, PartialEq, Eq)]
enum Change {
    Enable(String),
    Disable(String),
    /// It was loaded before, and is not now.
    Load(String),
}

/// The runs that go on, and the session as it was before the first of them. With one note for each the second would note what
/// the first had changed, and put that back at its end.
#[derive(Default)]
struct Kept {
    runs: usize,
    before: Snapshot,
}

/// Looks after the login session of this user while runs can change it.
#[derive(Clone)]
pub struct LaunchdKeeper {
    commands: Arc<dyn CommandRunner>,
    os: Arc<dyn Os>,
    log: Log,
    /// Where the file of a job that is gone is looked for.
    folders: Vec<PathBuf>,
    /// Only jobs whose name starts like this are put back. All of them, but for a test on a real Mac.
    prefix: String,
    /// A small lock: nobody waits for anything while it is held.
    kept: Arc<Mutex<Option<Kept>>>,
}

impl LaunchdKeeper {
    /// The one for a user whose home is `home`.
    #[must_use]
    pub fn new(commands: Arc<dyn CommandRunner>, os: Arc<dyn Os>, log: Log, home: &Path) -> Self {
        let system = ["/Library/LaunchAgents", "/System/Library/LaunchAgents"];
        let folders = [home.join("Library/LaunchAgents")].into_iter();
        Self {
            commands,
            os,
            log,
            folders: folders.chain(system.map(PathBuf::from)).collect(),
            prefix: String::new(),
            kept: Arc::default(),
        }
    }

    /// The same one, which only cares for jobs whose name starts with `prefix`.
    #[must_use]
    pub fn only(self, prefix: &str) -> Self {
        Self {
            prefix: prefix.to_owned(),
            ..self
        }
    }

    /// Notes the session before a run, unless a run that goes on already did. `false` when `launchd` does not answer: then
    /// nothing is put back after this run.
    pub async fn begin(&self) -> bool {
        if self
            .with_kept(|kept| kept.as_mut().map(|kept| kept.runs += 1))
            .is_some()
        {
            return true;
        }
        let Some(before) = self.snapshot().await else {
            let text = "launchd did not answer before the run, so what the run changes in it will not be put back";
            self.log.warn(COMPONENT, text);
            return false;
        };
        // Another run may have noted the session meanwhile. The earlier note stands.
        self.with_kept(|kept| kept.get_or_insert(Kept { runs: 0, before }).runs += 1);
        true
    }

    /// Puts the session back as it was before the first of the runs that go on, and forgets that after the last one. Only for
    /// a run whose [`begin`](Self::begin) said `true`.
    pub async fn end(&self) {
        let before = self.with_kept(|kept| kept.as_ref().map(|kept| kept.before.clone()));
        let Some(before) = before else {
            return;
        };
        self.restore(&before).await;
        self.with_kept(|kept| {
            let left = kept.take().map(|kept| Kept {
                runs: kept.runs.saturating_sub(1),
                ..kept
            });
            *kept = left.filter(|kept| kept.runs > 0);
        });
    }

    fn with_kept<T>(&self, change: impl FnOnce(&mut Option<Kept>) -> T) -> T {
        change(&mut self.kept.lock().unwrap_or_else(PoisonError::into_inner))
    }

    fn domain(&self) -> String {
        format!("gui/{}", self.os.effective_user())
    }

    /// The session now. `None` where `launchd` does not answer, as without a login session over SSH.
    async fn snapshot(&self) -> Option<Snapshot> {
        let domain = self.domain();
        let disabled = self.ask(&["print-disabled", &domain]).await?;
        let printed = self.ask(&["print", &domain]).await?;
        Some(Snapshot {
            disabled: parse_disabled(&disabled),
            loaded: parse_services(&printed),
        })
    }

    async fn restore(&self, before: &Snapshot) {
        let Some(after) = self.snapshot().await else {
            let text = "launchd did not answer after the run, so its jobs were not checked";
            self.log.warn(COMPONENT, text);
            return;
        };
        let domain = self.domain();
        for change in changes(before, &after) {
            let (Change::Enable(label) | Change::Disable(label) | Change::Load(label)) = &change;
            if !label.starts_with(&self.prefix) {
                continue;
            }
            let job = format!("{domain}/{label}");
            match &change {
                Change::Enable(_) => self.undo(&["enable", &job], "disabled", label, 1).await,
                Change::Disable(_) => self.undo(&["disable", &job], "enabled", label, 1).await,
                Change::Load(_) => {
                    // Apps come and go, and their jobs with them. Only one with a file is to be loaded again.
                    if let Some(file) = self.file_of(label).await {
                        self.undo(&["bootstrap", &domain, &file], "removed", label, LOADS).await;
                    }
                }
            }
        }
    }

    /// Each step goes to the log: the run, or something beside it, touched the session of the user.
    async fn undo(&self, arguments: &[&str], done: &str, label: &str, tries: u32) {
        let what = format!("a job was {done} during a sandboxed run: {label}");
        let how = arguments.first().copied().unwrap_or_default();
        for number in 1..=tries {
            if self.ask(arguments).await.is_some() {
                self.log.warn(COMPONENT, &format!("{what}; put back (launchctl {how})"));
                return;
            }
            if number < tries {
                sleep(PAUSE).await;
            }
        }
        let text = format!("{what}; launchctl {how} could not put it back");
        self.log.warn(COMPONENT, &text);
    }

    /// What `launchctl` says, or `None` when it failed.
    async fn ask(&self, arguments: &[&str]) -> Option<String> {
        let mut command = Command::new("/bin/launchctl", arguments.iter().copied());
        command.timeout = ANSWER;
        let result = self.commands.run(&command, &CancellationToken::new()).await;
        result
            .ok()
            .filter(|result| result.exit_code == 0)
            .map(|result| result.stdout)
    }

    /// The file in a folder of `LaunchAgents` whose job is `label`.
    async fn file_of(&self, label: &str) -> Option<String> {
        let (os, folders, label) = (Arc::clone(&self.os), self.folders.clone(), label.to_owned());
        let looking = spawn_blocking(move || {
            let files = folders.iter().flat_map(|folder| {
                // A folder that is not there holds no job.
                let mut names = os.read_dir(folder).unwrap_or_default();
                names.sort();
                names.into_iter().map(|name| folder.join(name))
            });
            let mut files = files.filter(|file| file.extension() == Some(OsStr::new("plist")));
            files.find(|file| label_in(&*os, file).as_ref() == Some(&label))
        });
        let found = looking.await.ok().flatten()?;
        found.to_str().map(str::to_owned)
    }
}

/// The name of the job in `file`. A file that is no list of properties has none.
fn label_in(os: &dyn Os, file: &Path) -> Option<String> {
    let bytes = read_bounded(os, file, JOB).unwrap_or_default();
    let job = plist::Value::from_reader(Cursor::new(bytes)).ok()?;
    let label = job.as_dictionary().and_then(|job| job.get("Label"));
    label.and_then(plist::Value::as_string).map(str::to_owned)
}

/// The lines `"name" => disabled`. Older systems say `true` and `false`.
fn parse_disabled(answer: &str) -> BTreeMap<String, bool> {
    let line = |line: &str| {
        let (name, state) = line.trim().trim_start_matches('"').split_once("\" => ")?;
        let is_disabled = match state {
            "disabled" | "true" => true,
            "enabled" | "false" => false,
            _ => return None,
        };
        Some((name.to_owned(), is_disabled))
    };
    answer.lines().filter_map(line).collect()
}

/// The last word of each line in the block `services = { … }`.
fn parse_services(answer: &str) -> BTreeSet<String> {
    let lines = answer.lines().map(str::trim);
    let services = lines.skip_while(|line| *line != "services = {").skip(1);
    let names = services.take_while(|line| *line != "}");
    let names = names.filter_map(|line| line.split_whitespace().last());
    names.map(str::to_owned).collect()
}

/// What to undo, in this order: a job that is disabled cannot be loaded.
fn changes(before: &Snapshot, after: &Snapshot) -> Vec<Change> {
    let switched = after.disabled.iter().filter_map(|(label, is_disabled)| {
        let was_disabled = before.disabled.get(label).copied().unwrap_or_default();
        match (was_disabled, is_disabled) {
            (false, true) => Some(Change::Enable(label.clone())),
            (true, false) => Some(Change::Disable(label.clone())),
            _ => None,
        }
    });
    let gone = before.loaded.difference(&after.loaded);
    switched.chain(gone.cloned().map(Change::Load)).collect()
}

#[cfg(test)]
mod tests {
    use std::fs;

    use kinhin_core::clock::SystemClock;
    use kinhin_core::log::LogOptions;
    use kinhin_core::redact::LogRedactor;
    use kinhin_testkit::command::{FakeRunner, Reply};
    use kinhin_testkit::os::FaultyOs;
    use tempfile::TempDir;

    use super::*;

    struct Session {
        home: TempDir,
        runner: Arc<FakeRunner>,
        keeper: LaunchdKeeper,
    }

    impl Session {
        /// What `launchctl` lists, before and after the run.
        fn new(disabled: [&str; 2], services: [&str; 2]) -> Self {
            let (home, runner) = (TempDir::new().unwrap(), Arc::new(FakeRunner::new()));
            runner.on("print-disabled", disabled.map(Reply::says));
            let block = |names: &str| {
                let lines: String = names.split(' ').flat_map(|name| ["\t\t 0 - \t", name, "\n"]).collect();
                format!("gui/501 = {{\n\tservices = {{\n{lines}\t}}\n\tother = {{\n\t\tx\n\t}}\n}}\n")
            };
            runner.on("print", services.map(|names| Reply::says(block(names))));
            let options = LogOptions {
                echo: false,
                ..LogOptions::default()
            };
            let redactor = Arc::new(LogRedactor::new().unwrap());
            let clock = Arc::new(SystemClock::new());
            let log = Log::new(options, redactor, clock, Box::new(std::io::sink())).0;
            let os = Arc::new(FaultyOs::new());
            os.act_as(501);
            let mut keeper = LaunchdKeeper::new(runner.clone(), os, log, home.path());
            // Never those of a real Mac.
            keeper.folders.truncate(1);
            Self { home, runner, keeper }
        }

        /// The calls that change something.
        fn changes(&self) -> Vec<String> {
            let calls = self.runner.calls().into_iter().map(|call| call[1..].join(" "));
            calls.filter(|call| !call.starts_with("print")).collect()
        }

        fn lines(&self) -> String {
            let entries = self.keeper.log.recent(100);
            entries
                .iter()
                .flat_map(|entry| [entry.message.as_str(), "\n"])
                .collect()
        }

        fn add_file(&self, name: &str, content: &str) -> String {
            let folder = self.home.path().join("Library/LaunchAgents");
            fs::create_dir_all(&folder).unwrap();
            fs::write(folder.join(name), content).unwrap();
            folder.join(name).to_str().unwrap().to_owned()
        }
    }

    fn job(label: &str) -> String {
        format!("<plist version=\"1.0\"><dict><key>Label</key><string>{label}</string></dict></plist>")
    }

    #[tokio::test(start_paused = true)]
    async fn what_a_run_changed_is_put_back() {
        let before = "disabled services = {\n\t\"a\" => enabled\n\t\"b\" => true\n\t\"c\" => what\n}\n";
        let after = "\t\"a\" => disabled\n\t\"b\" => false\n\t\"n\" => disabled\n\t\"o\" => enabled\n";
        let session = Session::new([before, after], ["a gone lost", "a new"]);
        session.add_file("0.plist", "no list");
        session.add_file("1.plist", "<plist version=\"1.0\"><dict/></plist>");
        session.add_file("gone.txt", &job("gone"));
        let file = session.add_file("2.plist", &job("gone"));
        // It is still being taken down.
        session.runner.on("bootstrap", [Reply::fails(5, ""), Reply::says("")]);
        assert!(session.keeper.begin().await);
        session.keeper.end().await;
        let load = format!("bootstrap gui/501 {file}");
        let expected = [
            "enable gui/501/a",
            "disable gui/501/b",
            "enable gui/501/n",
            &load,
            &load,
        ];
        assert_eq!(session.changes(), expected);
        let lines = session.lines();
        assert!(lines.contains("a job was removed during a sandboxed run: gone; put back (launchctl bootstrap)"));
        assert!(session.keeper.kept.lock().unwrap().is_none());
    }

    #[tokio::test(start_paused = true)]
    async fn what_cannot_be_put_back_is_told() {
        let session = Session::new(["", "\"a\" => disabled"], ["gone", ""]);
        session.add_file("gone.plist", &job("gone"));
        for word in ["enable", "bootstrap"] {
            session.runner.on(word, [Reply::fails(1, "")]);
        }
        assert!(session.keeper.begin().await);
        session.keeper.end().await;
        assert_eq!(session.changes().len(), 4);
        let lines = session.lines();
        for how in ["enable", "bootstrap"] {
            assert!(
                lines.contains(&format!("launchctl {how} could not put it back")),
                "{lines}"
            );
        }
    }

    #[tokio::test]
    async fn runs_at_the_same_time_share_the_first_note() {
        let session = Session::new(["\"a\" => enabled", "\"a\" => disabled"], ["x", "x"]);
        let other = session.keeper.clone();
        assert!(session.keeper.begin().await && other.begin().await);
        session.keeper.end().await;
        assert_eq!(session.keeper.kept.lock().unwrap().as_ref().unwrap().runs, 1);
        other.end().await;
        assert_eq!(session.changes(), ["enable gui/501/a"; 2]);
        assert!(session.keeper.kept.lock().unwrap().is_none());
    }

    #[tokio::test]
    async fn only_the_jobs_of_a_test_are_touched_in_one() {
        let session = Session::new(["", "\"mine.a\" => disabled\n\"other\" => disabled"], ["other.b", ""]);
        let keeper = session.keeper.clone().only("mine.");
        assert!(keeper.begin().await);
        keeper.end().await;
        assert_eq!(session.changes(), ["enable gui/501/mine.a"]);
    }

    #[tokio::test]
    async fn without_an_answer_nothing_is_put_back() {
        for (word, replies, expected) in [
            ("print-disabled", vec![Reply::fails(113, "")], "before"),
            ("print", vec![Reply::fails(113, "")], "before"),
            ("print", vec![Reply::says(""), Reply::Missing], "after"),
        ] {
            let session = Session::new(["", "\"a\" => disabled"], ["", ""]);
            let runner = Arc::new(FakeRunner::new());
            runner.on(word, replies);
            let keeper = LaunchdKeeper {
                commands: runner.clone(),
                ..session.keeper.clone()
            };
            assert_eq!(keeper.begin().await, expected == "after");
            keeper.end().await;
            assert!(
                session.lines().contains(&format!("did not answer {expected} the run")),
                "{word}"
            );
            assert!(runner.calls().iter().all(|call| call[1].starts_with("print")));
        }
    }
}
