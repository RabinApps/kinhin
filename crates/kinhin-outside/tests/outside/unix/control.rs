//! `OutsideRunnerControlTests`, `OutsideRunnerSystemdTests` and `OutsideRunningTests` with a script in the place of the
//! helper.

use std::fs;
use std::io;
use std::os::unix::fs::PermissionsExt as _;
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_core::os::SystemOs;
use kinhin_domain::{InstanceId, InstanceNaming, Secret, ShellResult};
use kinhin_outside::Error;
use kinhin_outside::spec::Spec;
use kinhin_outside::unix::control::{OutsideRunners, Patience};
use kinhin_testkit::os::{Call, FaultyOs};
use serde_json::json;
use tempfile::TempDir;
use tokio_util::sync::CancellationToken;

use super::fakes::{Disk, Runs};
use super::odd_name;
use crate::{SECRET, bundle, instance, log, logged};

/// Reads its input, notes itself as the helper writes it, and does what the test says from there on.
const HELPER: &str = r#"#!/bin/sh
root="$2"
cat > "$root/input"
@START@
note() {
    printf '{"helper":{"pid":%s,"startSeconds":%s,"startMicroseconds":0}%s}' $$ "$start" "$1" > "$root/new"
    mv "$root/new" "$root/state.json"
}
echo "the helper says hello" >&2
@REST@
"#;
/// Its start, as this system counts it.
const START: &str = if cfg!(target_os = "linux") {
    "start=$(cut -d ' ' -f 22 \"/proc/$$/stat\")"
} else {
    "export LC_ALL=C TZ=UTC0; start=$(date -j -f '%a %b %d %T %Y' \"$(ps -o lstart= -p $$ | xargs)\" +%s)"
};
pub(super) const UP: &str = "note ',\"runnerSince\":700000000'; trap 'exit 0' TERM; while :; do sleep 0.02; done";

/// `systemd-run`, `systemctl` and nothing else.
#[derive(Default)]
struct Systemd {
    calls: Mutex<Vec<String>>,
    /// The programs that fail, or are not there.
    fails: Mutex<Vec<&'static str>>,
    is_missing: AtomicBool,
    /// Whether `systemd-run` says that it started a unit, and does not.
    is_idle: AtomicBool,
}

#[async_trait]
impl CommandRunner for Systemd {
    async fn stream(
        &self,
        command: &Command,
        _cancel: &CancellationToken,
        _on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let program = command.program.to_str().unwrap();
        self.calls
            .lock()
            .unwrap()
            .push(format!("{program} {}", command.arguments.join(" ")));
        if self.is_missing.load(Ordering::SeqCst) && program == "systemd-run" {
            return Err(CommandError::Cancelled);
        }
        let fails = self.fails.lock().unwrap().contains(&program);
        if program == "systemd-run" && !fails && !self.is_idle.load(Ordering::SeqCst) {
            let input = command
                .arguments
                .iter()
                .find_map(|word| word.strip_prefix("--property=StandardInput=file:"));
            let errors = command
                .arguments
                .iter()
                .find_map(|word| word.strip_prefix("--property=StandardError=append:"));
            let at = command.arguments.iter().position(|word| word == "--").unwrap();
            let mut unit = std::process::Command::new("/bin/sh");
            unit.args(["-c", "input=$1; shift; \"$@\" < \"$input\" &", "sh", input.unwrap()]);
            let errors = fs::File::options().append(true).open(errors.unwrap()).unwrap();
            unit.args(&command.arguments[at + 1..])
                .stdout(Stdio::null())
                .stderr(errors);
            unit.status().unwrap();
        }
        Ok(ShellResult {
            exit_code: i32::from(fails),
            stdout: String::new(),
            stderr: " no bus \n".to_owned(),
        })
    }
}

pub(super) struct Bench {
    folder: TempDir,
    systemd: Arc<Systemd>,
    pub(super) runners: OutsideRunners,
}

impl Bench {
    /// Whose helper does `rest`.
    pub(super) fn new(rest: &str) -> Self {
        let folder = tempfile::tempdir().unwrap();
        let cli = folder.path().join("kinhin");
        fs::write(&cli, HELPER.replace("@START@", START).replace("@REST@", rest)).unwrap();
        fs::set_permissions(&cli, fs::Permissions::from_mode(0o755)).unwrap();
        let systemd = Arc::new(Systemd::default());
        let (log, redactor) = log();
        let runners = OutsideRunners {
            base: folder.path().join("outside runners"),
            link_directory: folder.path().to_str().unwrap().to_owned(),
            naming: InstanceNaming::default(),
            cli: cli.to_str().unwrap().to_owned(),
            systemd_run: None,
            systemctl: PathBuf::from("systemctl"),
            environment: [("PATH".to_owned(), "/usr/bin:/bin".to_owned())].into(),
            disks: Arc::new(Disk::default()),
            reaper: Arc::new(Runs::default()),
            commands: systemd.clone(),
            os: Arc::new(SystemOs),
            log,
            redactor,
            patience: Patience {
                start: Duration::from_mins(1),
                settle: Duration::from_millis(50),
                ..Patience::default()
            },
        };
        let bench = Self {
            folder,
            systemd,
            runners,
        };
        bench.runners.prepare(&instance(), &spec()).unwrap();
        bench
    }

    pub(super) fn path(&self, name: &str) -> PathBuf {
        self.runners.base.join("kinhin-1-ab").join(name)
    }

    async fn start(&self) -> Result<(), Error> {
        let bundle = Secret::new(bundle());
        self.runners
            .start(&instance(), "runner-1", &bundle, &CancellationToken::new())
            .await
    }

    async fn fails(&self) -> String {
        let why = self.start().await.unwrap_err().to_string();
        assert!(!self.runners.is_running(&instance()), "{why}");
        assert!(!why.contains(SECRET), "{why}");
        why
    }
}

fn spec() -> Spec {
    serde_json::from_value(json!({
        "id": "kinhin-1-ab", "image": "ci", "cpu": 2, "memoryMB": 4096, "bootTimeout": 60, "program": "/p"
    }))
    .unwrap()
}

pub(super) fn other() -> InstanceId {
    InstanceNaming::default().instance_id("kinhin-2-cd").unwrap()
}

#[test]
fn an_instance_is_its_folder() {
    let bench = Bench::new(UP);
    let runners = &bench.runners;
    assert_eq!(runners.existing().unwrap(), [instance()]);
    assert!(runners.owns(&instance()) && !runners.owns(&other()));
    assert_eq!(runners.spec(&instance()), Some(spec()));
    assert_eq!(runners.spec(&other()), None);
    // Not every folder is one, and neither is a name that is no text.
    fs::create_dir(runners.base.join("other things")).unwrap();
    fs::create_dir(runners.base.join(odd_name())).unwrap();
    runners.prepare(&other(), &spec()).unwrap();
    assert_eq!(runners.existing().unwrap(), [instance(), other()]);

    let read = |name: &str| runners.runner_log(&instance(), name).unwrap();
    assert_eq!(read("runner-1"), None);
    assert_eq!(read(".."), None);
    fs::create_dir(bench.path("runner-1")).unwrap();
    fs::write(bench.path("runner-1/runner.log"), "new").unwrap();
    assert_eq!(read("runner-1").unwrap(), b"new");
    fs::write(bench.path("runner-1/runner.log.1"), "old ").unwrap();
    assert_eq!(read("runner-1").unwrap(), b"old new");
    fs::remove_file(bench.path("runner-1/runner.log")).unwrap();
    assert_eq!(read("runner-1").unwrap(), b"old ");
    fs::create_dir(bench.path("runner-1/runner.log")).unwrap();
    runners.runner_log(&instance(), "runner-1").unwrap_err();

    let nowhere = OutsideRunners {
        base: bench.folder.path().join("missing"),
        ..runners.clone()
    };
    assert_eq!(nowhere.existing().unwrap(), []);
    let file = OutsideRunners {
        base: bench.folder.path().join("kinhin"),
        ..runners.clone()
    };
    file.existing().unwrap_err();
    file.prepare(&instance(), &spec()).unwrap_err();
    let faulty = FaultyOs::new();
    faulty.fail(Call::Rename, 1, io::ErrorKind::StorageFull);
    let full = OutsideRunners {
        os: Arc::new(faulty),
        ..runners.clone()
    };
    full.prepare(&instance(), &spec()).unwrap_err();
}

#[tokio::test]
async fn a_helper_runs_until_it_is_stopped_and_is_found_again() {
    let bench = Bench::new(UP);
    fs::write(bench.path("stopped"), "").unwrap();
    bench.start().await.unwrap();
    assert!(!bench.path("stopped").exists());
    // Another process finds it by what is on disk, such as the daemon after a restart.
    let again = bench.runners.clone();
    assert!(again.is_running(&instance()));
    assert!(!again.is_running(&other()));
    assert_eq!(
        fs::read_to_string(bench.path("input")).unwrap(),
        format!("runner-1\n{}\n", bundle())
    );
    assert_eq!(
        fs::read_to_string(bench.path("helper.log")).unwrap(),
        "the helper says hello\n"
    );
    let why = bench.start().await.unwrap_err().to_string();
    assert!(why.ends_with("its helper runs already"), "{why}");

    again.stop(&instance()).await;
    assert!(!again.is_running(&instance()));
    assert!(bench.path("stopped").exists());
    // Repeated, and of one that never was.
    again.stop(&instance()).await;
    again.stop(&other()).await;
    again.remove_folder(&instance()).await.unwrap();
    assert!(!again.owns(&instance()));
    again.remove_folder(&instance()).await.unwrap();
    assert!(bench.systemd.calls.lock().unwrap().is_empty());
}

#[tokio::test]
async fn systemd_gives_the_helper_a_unit() {
    let mut bench = Bench::new(UP);
    bench.runners.systemd_run = Some(PathBuf::from("systemd-run"));
    bench.start().await.unwrap();
    assert!(!bench.path("start-input").exists());
    bench.runners.stop(&instance()).await;
    let calls = bench.systemd.calls.lock().unwrap().clone();
    assert_eq!(calls[0], "systemctl --user show-environment");
    assert!(
        calls[1].starts_with("systemd-run --user --collect ") && !calls[1].contains(SECRET),
        "{calls:?}"
    );
    assert_eq!(calls[2], "systemctl --user stop kinhin-outside-kinhin-1-ab.service");

    // One that starts nothing, answers no more, or never did.
    bench.systemd.is_idle.store(true, Ordering::SeqCst);
    let patience = std::mem::replace(&mut bench.runners.patience.start, Duration::from_millis(50));
    assert!(
        bench
            .fails()
            .await
            .contains("the helper's unit did not read its credential")
    );
    bench.runners.patience.start = patience;
    *bench.systemd.fails.lock().unwrap() = vec!["systemd-run"];
    let why = bench.fails().await;
    assert!(why.contains("systemd-run could not start the helper: no bus"), "{why}");
    bench.systemd.is_missing.store(true, Ordering::SeqCst);
    bench.fails().await;
    *bench.systemd.fails.lock().unwrap() = vec!["systemctl"];
    bench.start().await.unwrap();
    bench.runners.stop(&instance()).await;
}

#[tokio::test]
async fn a_name_that_names_no_unit_is_refused() {
    let mut bench = Bench::new(UP);
    bench.runners.systemd_run = Some(PathBuf::from("systemd-run"));
    let long = InstanceNaming::default()
        .instance_id(&format!("kinhin-{}", "a".repeat(235)))
        .unwrap();
    bench.runners.prepare(&long, &spec()).unwrap();
    let secret = Secret::new(bundle());
    let started = bench
        .runners
        .start(&long, "runner-1", &secret, &CancellationToken::new())
        .await;
    let why = started.unwrap_err().to_string();
    assert!(why.contains("its name names no systemd unit"), "{why}");
}

#[tokio::test]
async fn a_start_that_fails_says_why_and_leaves_nothing() {
    let ended = Bench::new("note ',\"runnerSince\":1,\"ended\":true'; exec sleep 0.2");
    let why = ended.fails().await;
    assert!(
        why.contains("Atlassian's runner ended at once.\nthe helper says hello"),
        "{why}"
    );
    // It runs, and has no runner.
    let mut idle = Bench::new("note ''; trap 'exit 0' TERM; while :; do sleep 0.02; done");
    idle.runners.patience.start = Duration::from_millis(300);
    let why = idle.fails().await;
    assert!(why.contains("the helper did not start Atlassian's runner."), "{why}");
    // The credential, whatever says it.
    let talks = Bench::new("tail -n 1 \"$root/input\" >&2; note ',\"ended\":true'; exec sleep 0.2");
    assert!(talks.fails().await.contains("[REDACTED]"));

    let bench = Bench::new(UP);
    let start = |id: InstanceId, name: &'static str, bundle: String| {
        let runners = bench.runners.clone();
        async move {
            let started = runners
                .start(&id, name, &Secret::new(bundle), &CancellationToken::new())
                .await;
            started.unwrap_err().to_string()
        }
    };
    start(other(), "runner-1", bundle()).await;
    assert!(
        start(instance(), "../x", bundle())
            .await
            .ends_with("the runner's name is unsafe")
    );
    assert!(
        start(instance(), "runner-1", "no".to_owned())
            .await
            .starts_with("kinhin refuses this: ")
    );
    // The names of its files are taken.
    fs::create_dir_all(bench.path("helper.log/x")).unwrap();
    bench.fails().await;
    let mut bench = Bench::new(UP);
    bench.runners.systemd_run = Some(PathBuf::from("systemd-run"));
    fs::create_dir_all(bench.path("start-input/x")).unwrap();
    bench.fails().await;
    // No variable can hold this.
    let mut bench = Bench::new(UP);
    bench.runners.environment.insert("PATH".to_owned(), "a\0b".to_owned());
    bench.fails().await;
}

#[tokio::test]
async fn whoever_no_longer_waits_leaves_nothing_running() {
    let bench = Bench::new("note ''; while :; do sleep 0.02; done");
    let cancel = CancellationToken::new();
    let secret = Secret::new(bundle());
    let id = instance();
    let (started, ()) = tokio::join!(bench.runners.start(&id, "runner-1", &secret, &cancel), async {
        while !bench.path("state.json").exists() {
            tokio::time::sleep(Duration::from_millis(5)).await;
        }
        cancel.cancel();
    });
    assert_eq!(started.unwrap_err().to_string(), "cancelled");
    assert!(!bench.runners.is_running(&instance()));
}

#[tokio::test]
async fn what_does_not_end_is_killed_and_said() {
    let mut bench = Bench::new("trap '' TERM; note ',\"runnerSince\":1'; while :; do sleep 0.02; done");
    bench.runners.patience.end = Duration::from_millis(50);
    bench.start().await.unwrap();
    // Also the disk stays, and the mark cannot be written.
    let faulty = FaultyOs::new();
    faulty.fail(Call::Rename, 1, io::ErrorKind::StorageFull);
    let (stays, left) = (Disk::default(), Runs::default());
    *stays.fails.lock().unwrap() = Some("remove");
    left.fails_from.store(1, Ordering::SeqCst);
    let runners = OutsideRunners {
        os: Arc::new(faulty),
        disks: Arc::new(stays),
        reaper: Arc::new(left),
        ..bench.runners.clone()
    };
    runners.stop(&instance()).await;
    assert!(!runners.is_running(&instance()));
    let said = logged(&runners.log);
    let starts = [
        "marking the runner as stopped failed: ",
        "the outside runner's helper did not end; killing it",
        "something of the runner is left: a process stays",
        "something of the runner is left: the disk does not remove",
    ];
    assert!(
        said.iter().zip(starts).all(|(said, start)| said.starts_with(start)) && said.len() == 4,
        "{said:?}"
    );
    // Its folder stays until its disk is gone.
    runners.remove_folder(&instance()).await.unwrap_err();
    assert!(Path::new(&bench.path("spec.json")).exists());
    let mut odd = bench.runners.clone();
    odd.link_directory = "/tmp".to_owned();
    let comma = OutsideRunners {
        base: bench.folder.path().join("a,b"),
        ..odd
    };
    comma.prepare(&instance(), &spec()).unwrap_err();
    comma.remove_folder(&instance()).await.unwrap_err();
}
