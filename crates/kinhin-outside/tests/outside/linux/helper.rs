//! `OutsideRunnerHelperTests`: the whole helper with a script in the place of bubblewrap, and a disk that is a folder.

use std::fs;
use std::net::{IpAddr, SocketAddr};
use std::os::unix::fs::PermissionsExt as _;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use std::{io, iter};

use async_trait::async_trait;
use kinhin_core::clock::SystemClock;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_core::log::Log;
use kinhin_core::os::SystemOs;
use kinhin_domain::{BuildKind, Secret, ShellResult, StepEnvironmentKind, StepPairings, StepSystem};
use kinhin_outside::Error;
use kinhin_outside::layout::Layout;
use kinhin_outside::linux::helper::{Helper, Services, Times, read_spec};
use kinhin_outside::linux::processes::is_alive;
use kinhin_outside::linux::sockets::relay_command;
use kinhin_outside::linux::volume::{Mounts, VolumeTools};
use kinhin_outside::spec::{Spec, State};
use kinhin_outside::step::{Admit, StepEnvironment, StepGuest, StepMount, StepOutput};
use kinhin_outside::tunnel::{Connection, Network};
use serde_json::json;
use tempfile::TempDir;
use tokio::io::{AsyncReadExt as _, AsyncWriteExt as _};
use tokio::net::UnixStream;
use tokio::task::JoinHandle;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::scratch;
use crate::{SECRET, bundle, log, logged};

/// Its first child is the sandbox and plays Java: it reads its secret, prints it, and waits for its end or for `finish`.
/// With `over` it logs the end of a step and goes on, as the real one does.
pub(super) const BUBBLEWRAP: &str = r#"#!/bin/sh
root='@ROOT@'
sh -c '
    trap "echo bye; exit 0" TERM
    IFS= read -r secret < "$1/control/arguments"
    printf "read %s\nand no end" "$secret"
    : > "$1/ready"
    while [ ! -e "$1/finish" ]; do
        if [ -e "$1/over" ]; then
            rm "$1/over" "$1/ready"
            printf "\\n[2026-12-24 21:28:34,844] Finished executing step. StepId{stepUuid={2}}\\n"
        fi
        sleep 0.02
    done
    exit 3
' sh "$root" &
wait $!
"#;

/// The commands for the disk and what they do. Nothing is mounted.
#[derive(Default)]
struct Disk {
    is_mounted: AtomicBool,
    fails: Mutex<Option<&'static str>>,
}

#[async_trait]
impl CommandRunner for Disk {
    async fn stream(
        &self,
        command: &Command,
        _cancel: &CancellationToken,
        _on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let program = command.program.to_str().unwrap();
        let fails = *self.fails.lock().unwrap() == Some(program);
        if !fails && program == "fuse2fs" {
            self.is_mounted.store(true, Ordering::SeqCst);
        }
        if !fails && program == "fusermount" {
            self.is_mounted.store(false, Ordering::SeqCst);
        }
        Ok(ShellResult {
            exit_code: i32::from(fails),
            ..ShellResult::default()
        })
    }
}

/// The disk of the instance whose folder of the disk is the second value.
struct Table(Arc<Disk>, String);

impl Mounts for Table {
    fn table(&self) -> io::Result<String> {
        let is_mounted = self.0.is_mounted.load(Ordering::SeqCst);
        Ok(if is_mounted {
            format!("1 2 0:1 / {} rw - fuse x rw\n", self.1)
        } else {
            String::new()
        })
    }

    fn left(&self, _volume: &str, _root: &str) -> io::Result<Option<u64>> {
        Ok(self.0.is_mounted.load(Ordering::SeqCst).then_some(1 << 40))
    }
}

struct NoNetwork;

#[async_trait]
impl Network for NoNetwork {
    async fn resolve(&self, _host: &str) -> io::Result<Vec<IpAddr>> {
        Ok(Vec::new())
    }

    async fn dial(&self, _address: SocketAddr) -> io::Result<Box<dyn Connection>> {
        Err(io::ErrorKind::HostUnreachable.into())
    }
}

/// Counts how often it is deleted.
#[derive(Default)]
struct Steps {
    ends: Mutex<u32>,
    stays: AtomicBool,
}

#[async_trait]
impl StepEnvironment for Steps {
    fn kind(&self) -> StepEnvironmentKind {
        StepEnvironmentKind::Docker
    }

    async fn prepare(&self, _cancel: &CancellationToken) -> Result<(), Error> {
        Ok(())
    }

    async fn start(
        &self,
        mounts: &[StepMount],
        admit: &Admit<'_>,
        _cancel: &CancellationToken,
    ) -> Result<StepGuest, Error> {
        assert!(mounts.iter().all(|mount| Path::new(&mount.host_path).is_dir()));
        admit(StepSystem::Linux)?;
        Ok(StepGuest {
            address: [192, 0, 2, 1].into(),
            system: StepSystem::Linux,
        })
    }

    async fn exec(
        &self,
        _script: &str,
        _output: Option<&dyn StepOutput>,
        _timeout: Duration,
        _cancel: &CancellationToken,
    ) -> Result<ShellResult, Error> {
        Ok(ShellResult::default())
    }

    async fn destroy(&self) -> Result<(), Error> {
        *self.ends.lock().unwrap() += 1;
        if self.stays.load(Ordering::SeqCst) {
            return Err(Error::Step("the guest stays".to_owned()));
        }
        Ok(())
    }
}

struct Bench {
    folder: TempDir,
    layout: Layout,
    disk: Arc<Disk>,
    steps: Arc<Steps>,
    log: Log,
    bubblewrap: String,
    socat: String,
    cli: PathBuf,
    program: PathBuf,
    times: Times,
}

pub(super) fn script(path: &Path, text: &str) -> String {
    fs::write(path, text).unwrap();
    fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
    path.to_str().unwrap().to_owned()
}

impl Bench {
    fn new() -> Self {
        let (folder, layout) = scratch();
        let bubblewrap = script(
            &folder.path().join("bwrap"),
            &BUBBLEWRAP.replace("@ROOT@", layout.root()),
        );
        let (cli, program) = (folder.path().join("cli"), folder.path().join("program"));
        script(&cli, "");
        fs::create_dir(&program).unwrap();
        Self {
            log: log().0,
            folder,
            layout,
            disk: Arc::default(),
            steps: Arc::default(),
            bubblewrap,
            // Any program will do: only the real bubblewrap would bind it.
            socat: "/bin/sh".to_owned(),
            cli,
            program,
            times: Times::default(),
        }
    }

    fn helper(&mut self, input: &str) -> Result<Helper, Error> {
        let (log, redactor) = log();
        self.log = log.clone();
        let services = Services {
            cli: self.cli.clone(),
            bubblewrap: self.bubblewrap.clone(),
            socat: self.socat.clone(),
            volume: VolumeTools {
                make: PathBuf::from("mkfs"),
                mount: PathBuf::from("fuse2fs"),
                unmount: PathBuf::from("fusermount"),
            },
            commands: self.disk.clone(),
            mounts: Arc::new(Table(self.disk.clone(), self.layout.volume())),
            network: Arc::new(NoNetwork),
            os: Arc::new(SystemOs),
            clock: Arc::new(SystemClock::new()),
            log,
            redactor,
            pairings: StepPairings::served(BuildKind::Debug, |_| Some("1".to_owned())),
            environment: self.steps.clone(),
            times: self.times,
        };
        let spec = json!({
            "id": "kinhin-1-ab", "image": "img", "cpu": 2, "memoryMB": 4096, "diskGB": 1, "reserveDiskGB": 0,
            "bootTimeout": 60, "program": self.program, "environment": "docker"
        });
        fs::write(self.layout.spec(), spec.to_string()).unwrap();
        let spec: Spec = read_spec(&self.layout).unwrap();
        Helper::new(self.layout.clone(), spec, &Secret::new(input.to_owned()), services)
    }

    fn spawn(&mut self) -> (JoinHandle<Result<(), Error>>, CancellationToken) {
        let helper = self.helper(&format!("runner-1\n{}\n", bundle())).unwrap();
        let asked = CancellationToken::new();
        let task = tokio::spawn({
            let asked = asked.clone();
            async move { helper.run(&asked).await }
        });
        (task, asked)
    }

    async fn fails(&mut self) -> String {
        let (task, _asked) = self.spawn();
        let why = task.await.unwrap().unwrap_err().to_string();
        assert!(!self.disk.is_mounted.load(Ordering::SeqCst), "{why}");
        why
    }

    fn state(&self) -> Option<State> {
        let text = fs::read(self.layout.state()).ok()?;
        serde_json::from_slice(&text).ok()
    }

    async fn until(&self, is_so: impl Fn(&Self) -> bool) {
        while !is_so(self) {
            sleep(Duration::from_millis(10)).await;
        }
    }

    async fn until_up(&self) {
        let ready = format!("{}/ready", self.layout.root());
        self.until(|bench| bench.state().is_some_and(|state| state.runner_since.is_some()))
            .await;
        self.until(|_| Path::new(&ready).exists()).await;
    }

    fn runner_log(&self) -> String {
        fs::read_to_string(self.layout.runner_log("runner-1")).unwrap()
    }
}

#[tokio::test]
async fn a_runner_runs_until_it_is_told_to_end() {
    let mut bench = Bench::new();
    bench.times.renew = Duration::from_millis(20);
    let (task, asked) = bench.spawn();
    bench.until_up().await;
    // Its shims have an answer, and a whole step runs.
    let (socket, link) = (bench.layout.broker_socket(), bench.layout.linked_work());
    let shim = |line: String| {
        let words: Vec<_> = iter::once(socket.clone())
            .chain(line.split(' ').map(str::to_owned))
            .collect();
        async move { relay_command(&words).await }
    };
    assert_eq!(shim("tart list --source local -q".to_owned()).await, 0);
    assert_eq!(shim("tart clone image vm".to_owned()).await, 0);
    let build = format!("{link}/{}/build", crate::RUNNER);
    assert_eq!(
        shim(format!("tart run vm --no-audio --no-graphics --dir=build:{build}")).await,
        0
    );
    assert_eq!(shim("tart ip vm --wait 1".to_owned()).await, 0);
    assert_eq!(shim("tart delete vm".to_owned()).await, 0);
    // The next step would find the same folder, and is refused.
    assert_eq!(shim("tart clone image other".to_owned()).await, 1);
    // Its way to the internet is the relay.
    let mut relay = UnixStream::connect(bench.layout.relay_socket()).await.unwrap();
    relay.write_all(b"CONNECT a.test:443 HTTP/1.1\r\n\r\n").await.unwrap();
    let mut answer = String::new();
    relay.read_to_string(&mut answer).await.unwrap();
    assert!(answer.starts_with("HTTP/1.1 502 "), "{answer}");
    // Neither takes any number of connections.
    let mut last = String::new();
    for (path, limit, answer) in [(&socket, 32, ""), (&bench.layout.relay_socket(), 64, "HTTP/1.1 503 ")] {
        let mut held = Vec::new();
        for _ in 0..limit {
            held.push(UnixStream::connect(path).await.unwrap());
        }
        let mut refused = UnixStream::connect(path).await.unwrap();
        last.clear();
        refused.read_to_string(&mut last).await.unwrap();
        assert!(last.starts_with(answer), "{last}");
    }
    // Somebody cleans up the folder of the links.
    fs::remove_file(bench.layout.link()).unwrap();
    bench.until(|bench| Path::new(bench.layout.link()).exists()).await;
    fs::remove_file(bench.layout.link()).unwrap();
    fs::create_dir(bench.layout.link()).unwrap_or_default();
    bench
        .until(|bench| {
            logged(&bench.log).iter().any(|line| line.contains("folder link"))
                || Path::new(bench.layout.link()).is_symlink()
        })
        .await;

    // Only one helper has the instance.
    let (second, _) = bench.spawn_again();
    second.await.unwrap().unwrap_err();
    asked.cancel();
    task.await.unwrap().unwrap();
    assert!(!bench.disk.is_mounted.load(Ordering::SeqCst));
    assert!(!Path::new(&bench.layout.image()).exists());
    let state = bench.state().unwrap();
    assert!(state.runner_since.is_some());
    assert_eq!(state.ended, None);
    // It was asked politely, and what it printed is masked.
    let said = bench.runner_log();
    assert!(
        said.starts_with("read ") && said.contains("and no end") && said.contains("bye"),
        "{said}"
    );
    assert!(!said.contains(SECRET) && said.contains("[REDACTED]"), "{said}");
    assert!(!Path::new(&bench.layout.secret_arguments()).exists());
}

impl Bench {
    /// Another helper of the same instance, which leaves the log of the first one alone.
    fn spawn_again(&mut self) -> (JoinHandle<Result<(), Error>>, CancellationToken) {
        let log = self.log.clone();
        let spawned = self.spawn();
        self.log = log;
        spawned
    }
}

#[tokio::test]
async fn a_runner_that_ends_by_itself_takes_its_step_with_it() {
    let mut bench = Bench::new();
    let (task, _asked) = bench.spawn();
    bench.until_up().await;
    fs::write(format!("{}/finish", bench.layout.root()), "").unwrap();
    task.await.unwrap().unwrap();
    assert_eq!(bench.state().unwrap().ended, Some(true));
    assert_eq!(*bench.steps.ends.lock().unwrap(), 1);
    let said = logged(&bench.log);
    assert_eq!(
        said,
        [
            "started Atlassian's runner 'runner-1' outside the VM",
            "Atlassian's runner ended by itself (exit 3)"
        ]
    );
}

/// The runner of a step, its sandbox, its disk and its guest are gone before those of the next one are made.
#[tokio::test]
async fn each_step_gets_a_runner_and_a_disk_of_its_own() {
    let mut bench = Bench::new();
    let (task, asked) = bench.spawn();
    let mut earlier: Vec<Vec<u8>> = Vec::new();
    for step in 1..=3 {
        bench.until_up().await;
        // Noted a little later.
        let sandbox = || fs::read(bench.layout.sandbox_process()).ok();
        let new = |note: Vec<u8>| (!earlier.contains(&note)).then_some(note);
        bench.until(|_| sandbox().and_then(new).is_some()).await;
        earlier.extend(sandbox());
        let words = ["tart", "clone", "image", "vm"].map(str::to_owned);
        let words: Vec<_> = iter::once(bench.layout.broker_socket()).chain(words).collect();
        assert_eq!(relay_command(&words).await, 0, "{step}");
        // What the runner and a step can write to.
        let runner = format!("{}/{}", bench.layout.work(), crate::RUNNER);
        for folder in [format!("{runner}/build"), runner, bench.layout.temporary()] {
            let left = Path::new(&folder).join("left");
            assert!(!left.exists(), "{step}: {folder}");
            fs::write(left, "").unwrap();
        }
        if step < 3 {
            fs::write(format!("{}/over", bench.layout.root()), "").unwrap();
            bench.until(|_| sandbox_is_gone(earlier.last().unwrap())).await;
        }
    }
    asked.cancel();
    task.await.unwrap().unwrap();
    assert_eq!(*bench.steps.ends.lock().unwrap(), 5);
    let said = logged(&bench.log);
    let count = |text: &str| said.iter().filter(|line| line.contains(text)).count();
    assert_eq!((count("started Atlassian's runner"), count("a step is over")), (3, 2));
    // The fleet reads there what the runners did.
    assert_eq!(bench.runner_log().matches("Finished executing step.").count(), 2);
}

fn sandbox_is_gone(noted: &[u8]) -> bool {
    !is_alive(&serde_json::from_slice(noted).unwrap())
}

#[tokio::test]
async fn no_step_starts_while_something_of_the_last_one_is_left() {
    let mut bench = Bench::new();
    let (task, _asked) = bench.spawn();
    bench.until_up().await;
    bench.steps.stays.store(true, Ordering::SeqCst);
    fs::write(format!("{}/over", bench.layout.root()), "").unwrap();
    assert_eq!(task.await.unwrap().unwrap_err().to_string(), "the guest stays");

    let mut bench = Bench::new();
    let (task, _asked) = bench.spawn();
    bench.until_up().await;
    *bench.disk.fails.lock().unwrap() = Some("fusermount");
    fs::write(format!("{}/over", bench.layout.root()), "").unwrap();
    let why = task.await.unwrap().unwrap_err().to_string();
    assert!(why.ends_with("its disk could not be unmounted"), "{why}");
    let started = logged(&bench.log);
    let started = started.iter().filter(|line| line.starts_with("started "));
    assert_eq!(started.count(), 1);
}

#[tokio::test]
async fn an_instance_that_was_stopped_starts_nothing() {
    let mut bench = Bench::new();
    fs::write(bench.layout.stopped(), "").unwrap();
    let (task, _asked) = bench.spawn();
    task.await.unwrap().unwrap();
    assert!(!Path::new(&bench.layout.volume()).exists());
}

#[tokio::test]
async fn a_start_that_fails_leaves_nothing() {
    let mut bench = Bench::new();
    bench.program = PathBuf::from("/missing");
    assert!(bench.fails().await.ends_with("the Bitbucket runner is missing"));

    let mut bench = Bench::new();
    *bench.disk.fails.lock().unwrap() = Some("mkfs");
    assert!(bench.fails().await.contains("making the runner's disk failed"));

    let mut bench = Bench::new();
    bench.cli = PathBuf::from("/missing");
    bench.fails().await;
    let mut bench = Bench::new();
    bench.socat = "/missing".to_owned();
    assert!(bench.fails().await.contains("without socat"));
    let mut bench = Bench::new();
    bench.bubblewrap = "/missing".to_owned();
    bench.fails().await;

    // The name of a log is taken, that of the state, and the way to a socket is too long.
    let mut bench = Bench::new();
    fs::create_dir_all(bench.layout.runner_log("runner-1")).unwrap();
    bench.fails().await;
    let mut bench = Bench::new();
    fs::create_dir(bench.layout.state()).unwrap();
    bench.fails().await;
    let mut bench = Bench::new();
    let long = bench.folder.path().join("l".repeat(100));
    fs::create_dir(&long).unwrap();
    bench.layout = Layout::new(crate::instance(), bench.layout.root(), long.to_str().unwrap()).unwrap();
    bench.fails().await;

    // bubblewrap makes no sandbox, and does not care to be told to end.
    let mut bench = Bench::new();
    script(
        Path::new(&bench.bubblewrap),
        "#!/bin/sh\ntrap '' TERM\necho 'bwrap: no namespace' >&2\nwhile :; do read -r line < /dev/zero; done\n",
    );
    bench.times.sandbox = Duration::from_millis(300);
    let why = bench.fails().await;
    assert!(
        why.contains("did not start the runner's sandbox: 'bwrap: no namespace'. An ordinary user needs"),
        "{why}"
    );

    // It made one, but that cannot be noted. The script starts nothing before that one, which would be taken for it.
    let mut bench = Bench::new();
    let (taken, starts) = (bench.layout.sandbox_process(), bench.folder.path().join("starts"));
    let text = format!(
        "#!/bin/sh\n: > '{}'\nwhile ! [ -d '{taken}' ]; do :; done\n(while :; do sleep 0.02; done) &\nwait\n",
        starts.display()
    );
    script(Path::new(&bench.bubblewrap), &text);
    let (task, _asked) = bench.spawn();
    bench.until(|_| starts.exists()).await;
    fs::create_dir(taken).unwrap();
    let why = task.await.unwrap().unwrap_err().to_string();
    assert!(!why.contains("did not start"), "{why}");
}

#[tokio::test]
async fn a_runner_that_does_not_ask_for_its_secret_ends() {
    let mut bench = Bench::new();
    script(
        Path::new(&bench.bubblewrap),
        "#!/bin/sh\n(while :; do sleep 0.02; done) &\nwait\n",
    );
    bench.times.secret = Duration::from_millis(50);
    let (task, _asked) = bench.spawn();
    task.await.unwrap().unwrap();
    let said = logged(&bench.log);
    assert!(
        said.contains(&"Java did not ask for its arguments".to_owned()),
        "{said:?}"
    );
    assert_eq!(bench.state().unwrap().ended, Some(true));
}

#[tokio::test]
async fn a_disk_that_stays_is_said() {
    let mut bench = Bench::new();
    let (task, asked) = bench.spawn();
    bench.until_up().await;
    *bench.disk.fails.lock().unwrap() = Some("fusermount");
    asked.cancel();
    task.await.unwrap().unwrap();
    let said = logged(&bench.log);
    assert!(
        said.last().unwrap().starts_with("removing the runner's disk failed: "),
        "{said:?}"
    );
}

#[tokio::test]
async fn only_a_name_and_a_credential_start_it() {
    let mut bench = Bench::new();
    let bundle = bundle();
    for input in [
        "",
        "runner-1",
        "../x\nb",
        &format!("runner-1\n{bundle}\nmore"),
        "runner-1\nno credential",
    ] {
        let refused = bench.helper(input).err().unwrap().to_string();
        assert!(refused.starts_with("kinhin refuses this: "), "{refused}");
        assert!(!refused.contains(SECRET));
    }
    fs::remove_file(bench.layout.spec()).unwrap();
    read_spec(&bench.layout).unwrap_err();
    fs::write(bench.layout.spec(), "{").unwrap();
    read_spec(&bench.layout).unwrap_err();
}
