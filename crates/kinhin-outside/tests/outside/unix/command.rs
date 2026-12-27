//! `OutsideRunnerCommand` with scripts in the place of the programs, and what this system really brings to it.

use std::fs;
use std::io::{self, Cursor, Read, Write};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_core::clock::SystemClock;
use kinhin_core::os::SystemOs;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{BuildKind, HostOs, InstanceNaming, StepPairings};
use kinhin_outside::Error;
use kinhin_outside::layout::Layout;
use kinhin_outside::mac::cage::MacCage;
use kinhin_outside::unix::cage::Keeping;
use kinhin_outside::unix::command::HelperProcess;
use kinhin_outside::unix::processes::begin_session;
use rustix::process::{getpid, getsid};
use serde_json::{Value, json};
use tempfile::TempDir;
use tokio::sync::oneshot;

use super::fakes::{self, Disk, Runs};
use super::helper::script;
use super::scratch;
use crate::{SECRET, bundle};

/// Set for the process that begins a session.
const AGAIN: &str = "KINHIN_TEST_SESSION";

#[derive(Clone, Default)]
struct Errors(Arc<Mutex<Vec<u8>>>);

impl Write for Errors {
    fn write(&mut self, bytes: &[u8]) -> io::Result<usize> {
        self.0.lock().unwrap().write(bytes)
    }

    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

struct NoInput;

impl Read for NoInput {
    fn read(&mut self, _bytes: &mut [u8]) -> io::Result<usize> {
        Err(io::ErrorKind::BrokenPipe.into())
    }
}

struct Bench {
    folder: TempDir,
    layout: Layout,
    errors: Errors,
    disk: Arc<Disk>,
    os: HostOs,
}

impl Bench {
    fn new() -> Self {
        let (folder, layout) = scratch();
        let bench = Self {
            folder,
            layout,
            errors: Errors::default(),
            disk: Arc::default(),
            os: HostOs::Linux,
        };
        for (name, text) in [
            ("launcher", fakes::launcher(&bench.layout)),
            ("tool", "#!/bin/sh\necho '[]'\n".to_owned()),
            ("kinhin", String::new()),
        ] {
            script(&bench.path(name), &text);
        }
        fs::create_dir(bench.path("program")).unwrap();
        bench.specify("containerRuntime", json!("runsc"));
        bench
    }

    fn path(&self, name: &str) -> PathBuf {
        self.folder.path().join(name)
    }

    /// Writes the spec of a good start, but with `value` for `name`.
    fn specify(&self, name: &str, value: Value) {
        let mut spec = json!({
            "id": "kinhin-1-ab", "image": "img", "cpu": 2, "memoryMB": 4096, "diskGB": 1, "reserveDiskGB": 0,
            "bootTimeout": 60, "program": self.path("program"), "environment": "docker",
            "containerPath": self.path("tool"), "tartPath": self.path("tool"), "tartHome": self.path("home"),
            "platform": "linux/amd64"
        });
        spec[name] = value;
        fs::create_dir_all(self.path("home")).unwrap();
        fs::write(self.layout.spec(), spec.to_string()).unwrap();
    }

    fn process(&self, arguments: &[&str]) -> HelperProcess {
        let cage = MacCage {
            launcher: self.path("launcher").to_str().unwrap().to_owned(),
            user: "me".to_owned(),
            os: Arc::new(SystemOs),
        };
        let keeping = Keeping {
            cage: Arc::new(cage),
            reaper: Arc::new(Runs::default()),
            disks: self.disk.clone(),
        };
        HelperProcess {
            arguments: arguments.iter().map(|&word| word.to_owned()).collect(),
            input: Box::new(Cursor::new(format!("runner-1\n{}\n", bundle()))),
            errors: Box::new(self.errors.clone()),
            cli: self.path("kinhin"),
            find: Arc::new(|_| None),
            keeping: Box::new(|_, _| Ok(keeping)),
            os: self.os,
            user: "me".to_owned(),
            path: None,
            home: self.folder.path().to_owned(),
            temporary_directory: self.folder.path().to_owned(),
            link_directory: Ok(self.folder.path().to_str().unwrap().to_owned()),
            naming: InstanceNaming::default(),
            pairings: StepPairings::served(BuildKind::Debug, |_| Some("1".to_owned())),
            redactor: Arc::new(LogRedactor::new().unwrap()),
            clock: Arc::new(SystemClock::new()),
        }
    }

    /// What `process`, which fails, said to standard error.
    async fn says(&self, process: HelperProcess) -> String {
        assert_eq!(process.run(std::future::pending()).await, 1);
        String::from_utf8(self.errors.0.lock().unwrap().split_off(0)).unwrap()
    }

    /// What a helper that fails left in its log. Standard error has nothing.
    async fn logs(&self, process: HelperProcess) -> String {
        assert_eq!(self.says(process).await, "");
        let log = fs::read_to_string(self.layout.helper_log()).unwrap();
        fs::remove_file(self.layout.helper_log()).unwrap();
        log
    }
}

/// Has a helper on `os` whose steps run in `environment` run until it is told to end.
async fn runs_until_the_end(os: HostOs, environment: &str) {
    let mut bench = Bench::new();
    bench.specify("environment", json!(environment));
    bench.os = os;
    let (ask, asked) = oneshot::channel::<()>();
    let process = bench.process(&[bench.layout.root()]);
    let running = tokio::spawn(process.run(async { drop(asked.await) }));
    let ready = format!("{}/ready", bench.layout.root());
    while !Path::new(&ready).exists() {
        assert!(
            !running.is_finished(),
            "{:?}",
            fs::read_to_string(bench.layout.helper_log())
        );
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    ask.send(()).unwrap();
    assert_eq!(running.await.unwrap(), 0);
    assert!(!bench.disk.is_mounted());
    let log = fs::read_to_string(bench.layout.runner_log("runner-1")).unwrap();
    assert!(log.contains("bye") && !log.contains(SECRET), "{log}");
}

#[tokio::test]
async fn the_helper_runs_until_it_is_told_to_end() {
    for (os, environment) in [
        (HostOs::Linux, "docker"),
        (HostOs::MacOs, "tart-vm"),
        (HostOs::MacOs, "apple-container"),
    ] {
        runs_until_the_end(os, environment).await;
    }
}

#[tokio::test]
async fn a_runner_that_ends_is_said_in_the_log_of_the_helper() {
    let bench = Bench::new();
    let process = bench.process(&[bench.layout.root()]);
    let running = tokio::spawn(process.run(std::future::pending()));
    // One that ends before the helper has found its first process would be a start that failed.
    let is_up = || fs::read_to_string(bench.layout.state()).is_ok_and(|state| state.contains("runnerSince"));
    while !is_up() && !running.is_finished() {
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    fs::write(format!("{}/finish", bench.layout.root()), "").unwrap();
    let status = running.await.unwrap();
    let log = fs::read_to_string(bench.layout.helper_log()).unwrap();
    assert_eq!((status, bench.disk.is_mounted()), (0, false), "{log}");
}

#[tokio::test]
async fn a_start_that_is_no_instances_is_told_to_whoever_started_it() {
    let bench = Bench::new();
    let by_hand = "kinhin refuses this: a start by hand";
    let why = bench.says(bench.process(&[])).await;
    assert!(why.contains(by_hand), "{why}");
    let why = bench.says(bench.process(&["/missing"])).await;
    assert!(why.contains("No such file or directory"), "{why}");
    let why = bench
        .says(bench.process(&[bench.folder.path().to_str().unwrap()]))
        .await;
    assert!(why.contains("a folder that is no instance's: "), "{why}");
    let refused = HelperProcess {
        link_directory: Err(Error::Step("no place for links".to_owned())),
        ..bench.process(&[bench.layout.root()])
    };
    let why = bench.says(refused).await;
    assert!(why.contains("no place for links"), "{why}");
}

#[tokio::test]
async fn a_helper_that_cannot_start_says_why_in_its_log() {
    let mut bench = Bench::new();
    let start = || bench.process(&[bench.layout.root()]);
    let no_input = HelperProcess {
        input: Box::new(NoInput),
        ..start()
    };
    assert!(bench.logs(no_input).await.contains("broken pipe"));
    let nothing = HelperProcess {
        input: Box::new(io::empty()),
        ..start()
    };
    bench.logs(nothing).await;
    // Another guest or another kernel would be a weaker one.
    for (name, value, why) in [
        ("environment", json!("apple-container"), "such a guest on a Linux host"),
        ("containerRuntime", json!("kata"), "the kernel that its steps ask for"),
        ("platform", json!("linux/riscv64"), "the platform of its steps"),
    ] {
        bench.specify(name, value);
        let log = bench.logs(start()).await;
        assert!(
            log.contains(&format!("this version of kinhin does not know {why}")),
            "{log}"
        );
    }
    bench.os = HostOs::MacOs;
    // A Mac runs no Docker of its own: all containers would share one VM.
    for (name, value, why) in [
        ("environment", json!("docker"), "such a guest on a Mac"),
        ("environment", json!("apple-container"), "the platform of its steps"),
    ] {
        bench.specify(name, value);
        if why.contains("platform") {
            let spec = fs::read_to_string(bench.layout.spec()).unwrap();
            fs::write(bench.layout.spec(), spec.replace("linux/amd64", "darwin")).unwrap();
        }
        let log = bench.logs(bench.process(&[bench.layout.root()])).await;
        assert!(
            log.contains(&format!("this version of kinhin does not know {why}")),
            "{log}"
        );
    }
    bench.os = HostOs::Linux;
    bench.specify("cpu", json!(2));
    let start = || bench.process(&[bench.layout.root()]);
    let lacks = HelperProcess {
        keeping: Box::new(|_, id| Err(Error::Step(format!("{id}: socat is not installed")))),
        ..start()
    };
    assert!(bench.logs(lacks).await.contains("socat is not installed"));
    fs::remove_file(bench.layout.spec()).unwrap();
    bench.logs(start()).await;
}

/// Runs itself again: only a process that nothing else runs in may leave its session.
#[test]
fn a_helper_has_a_session_of_its_own() {
    if std::env::var_os(AGAIN).is_some() {
        begin_session();
        assert_eq!(getsid(None).unwrap(), getpid());
        return;
    }
    let name = "unix::command::a_helper_has_a_session_of_its_own";
    let mut again = Command::new(std::env::current_exe().unwrap());
    let done = again.args([name, "--exact"]).env(AGAIN, "1").output().unwrap();
    assert!(done.status.success(), "{}", String::from_utf8_lossy(&done.stdout));
}
