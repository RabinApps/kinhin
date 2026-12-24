//! `OutsideRunnerCommand` with scripts in the place of the programs.

use std::fs;
use std::io::{self, Cursor, Read, Write};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_core::clock::SystemClock;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{BuildKind, InstanceNaming, StepPairings};
use kinhin_outside::Error;
use kinhin_outside::layout::Layout;
use kinhin_outside::linux::command::HelperProcess;
use kinhin_outside::linux::processes::begin_session;
use kinhin_outside::linux::volume::Mounts;
use rustix::process::{getpid, getsid};
use serde_json::{Value, json};
use tempfile::TempDir;
use tokio::sync::oneshot;

use super::helper::{BUBBLEWRAP, script};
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

/// The disk is mounted on the second value for as long as the first is there.
struct Marked(PathBuf, String);

impl Mounts for Marked {
    fn table(&self) -> io::Result<String> {
        let line = format!("1 2 0:1 / {} rw - fuse x rw\n", self.1);
        Ok(if self.0.exists() { line } else { String::new() })
    }

    fn left(&self, _volume: &str, _root: &str) -> io::Result<Option<u64>> {
        Ok(self.0.exists().then_some(1 << 40))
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
}

impl Bench {
    fn new() -> Self {
        let (folder, layout) = scratch();
        let bench = Self {
            folder,
            layout,
            errors: Errors::default(),
        };
        let mounted = bench.path("mounted").display().to_string();
        for (name, text) in [
            ("bwrap", BUBBLEWRAP.replace("@ROOT@", bench.layout.root())),
            ("socat", "#!/bin/sh\n".to_owned()),
            ("docker", "#!/bin/sh\n".to_owned()),
            ("mkfs.ext4", "#!/bin/sh\n".to_owned()),
            ("fuse2fs", format!("#!/bin/sh\n: > '{mounted}'\n")),
            ("fusermount3", format!("#!/bin/sh\nrm -f '{mounted}'\n")),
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
            "containerPath": self.path("docker"), "platform": "linux/amd64"
        });
        spec[name] = value;
        fs::write(self.layout.spec(), spec.to_string()).unwrap();
    }

    fn process(&self, arguments: &[&str]) -> HelperProcess {
        let folder = self.folder.path().to_owned();
        HelperProcess {
            arguments: arguments.iter().map(|&word| word.to_owned()).collect(),
            input: Box::new(Cursor::new(format!("runner-1\n{}\n", bundle()))),
            errors: Box::new(self.errors.clone()),
            cli: self.path("kinhin"),
            find: Arc::new(move |name| Some(folder.join(name)).filter(|path| path.exists())),
            mounts: Arc::new(Marked(self.path("mounted"), self.layout.volume())),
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

#[tokio::test]
async fn the_helper_runs_until_it_is_told_to_end() {
    let bench = Bench::new();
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
    assert!(!bench.path("mounted").exists());
    let log = fs::read_to_string(bench.layout.runner_log("runner-1")).unwrap();
    assert!(log.contains("bye") && !log.contains(SECRET), "{log}");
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
    assert_eq!((status, bench.path("mounted").exists()), (0, false), "{log}");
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
    let bench = Bench::new();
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
    bench.specify("cpu", json!(2));
    for name in ["socat", "bwrap"] {
        fs::remove_file(bench.path(name)).unwrap();
        let log = bench.logs(start()).await;
        assert!(log.contains(&format!("{name} is not installed on this host")), "{log}");
    }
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
    let name = "linux::command::a_helper_has_a_session_of_its_own";
    let mut again = Command::new(std::env::current_exe().unwrap());
    let done = again.args([name, "--exact"]).env(AGAIN, "1").output().unwrap();
    assert!(done.status.success(), "{}", String::from_utf8_lossy(&done.stdout));
}
