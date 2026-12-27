//! `OutsideRunnerHelperTests`: the whole helper with a script in the place of the sandbox, and a disk that is a folder.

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
use kinhin_core::log::Log;
use kinhin_core::os::SystemOs;
use kinhin_domain::{BuildKind, Secret, ShellResult, StepEnvironmentKind, StepPairings, StepSystem};
use kinhin_outside::Error;
use kinhin_outside::layout::Layout;
use kinhin_outside::mac::cage::MacCage;
use kinhin_outside::spec::{Spec, State};
use kinhin_outside::step::{Admit, StepEnvironment, StepGuest, StepMount, StepOutput};
use kinhin_outside::tunnel::{Connection, Network};
use kinhin_outside::unix::cage::{Cage, Keeping, Reaper};
use kinhin_outside::unix::helper::{Helper, Services, Times, read_spec};
use kinhin_outside::unix::sockets::relay_command;
use serde_json::json;
use tempfile::TempDir;
use tokio::io::{AsyncReadExt as _, AsyncWriteExt as _};
use tokio::net::{TcpStream, UnixStream};
use tokio::task::JoinHandle;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::fakes::{self, Disk, Nested, Runs};
use super::scratch;
use crate::{SECRET, bundle, log, logged};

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

pub(crate) struct Bench {
    pub(crate) folder: TempDir,
    pub(crate) layout: Layout,
    pub(crate) cage: Arc<dyn Cage>,
    pub(crate) reaper: Arc<dyn Reaper>,
    runs: Arc<Runs>,
    disk: Arc<Disk>,
    steps: Arc<Steps>,
    pub(crate) log: Log,
    /// Runs in the place of the sandbox.
    pub(crate) launcher: String,
    cli: PathBuf,
    program: PathBuf,
    pub(crate) times: Times,
}

pub(crate) fn script(path: &Path, text: &str) -> String {
    fs::write(path, text).unwrap();
    fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
    path.to_str().unwrap().to_owned()
}

impl Bench {
    /// As a Mac does it, with a script for its launcher.
    pub(crate) fn new() -> Self {
        let (folder, layout) = scratch();
        let launcher = script(&folder.path().join("launcher"), &fakes::launcher(&layout));
        let (cli, program) = (folder.path().join("cli"), folder.path().join("program"));
        script(&cli, "");
        fs::create_dir(&program).unwrap();
        let runs = Arc::<Runs>::default();
        let cage = MacCage {
            launcher: launcher.clone(),
            user: "me".to_owned(),
            os: Arc::new(SystemOs),
        };
        Self {
            log: log().0,
            folder,
            layout,
            cage: Arc::new(cage),
            reaper: runs.clone(),
            runs,
            disk: Arc::default(),
            steps: Arc::default(),
            launcher,
            cli,
            program,
            times: Times::default(),
        }
    }

    /// Whose sandbox is a child of the launcher.
    fn nested(is_lost: bool) -> Self {
        let mut bench = Self::new();
        script(Path::new(&bench.launcher), &fakes::wrapper(&bench.layout));
        let program = bench.launcher.clone();
        bench.cage = Arc::new(Nested { program, is_lost });
        bench
    }

    fn helper(&mut self, input: &str) -> Result<Helper, Error> {
        let (log, redactor) = log();
        self.log = log.clone();
        let services = Services {
            cli: self.cli.clone(),
            keeping: Keeping {
                cage: self.cage.clone(),
                reaper: self.reaper.clone(),
                disks: self.disk.clone(),
            },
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

    /// The port of the relay, which the runner's profile has.
    fn relay_port(&self) -> u16 {
        let profile = fs::read_to_string(self.layout.profile()).unwrap();
        let (_, port) = profile.split_once(r#"(remote tcp "*:"#).unwrap();
        port.split_once('"').unwrap().0.parse().unwrap()
    }

    pub(crate) fn spawn(&mut self) -> (JoinHandle<Result<(), Error>>, CancellationToken) {
        let helper = self.helper(&format!("runner-1\n{}\n", bundle())).unwrap();
        let asked = CancellationToken::new();
        let task = tokio::spawn({
            let asked = asked.clone();
            async move { helper.run(&asked).await }
        });
        (task, asked)
    }

    pub(crate) async fn fails(&mut self) -> String {
        let (task, _asked) = self.spawn();
        let why = task.await.unwrap().unwrap_err().to_string();
        assert!(!self.disk.is_mounted(), "{why}");
        why
    }

    pub(crate) fn state(&self) -> Option<State> {
        let text = fs::read(self.layout.state()).ok()?;
        serde_json::from_slice(&text).ok()
    }

    pub(crate) async fn until(&self, is_so: impl Fn(&Self) -> bool) {
        while !is_so(self) {
            sleep(Duration::from_millis(10)).await;
        }
    }

    pub(crate) async fn until_up(&self) {
        let ready = format!("{}/ready", self.layout.root());
        self.until(|bench| bench.state().is_some_and(|state| state.runner_since.is_some()))
            .await;
        self.until(|_| Path::new(&ready).exists()).await;
    }

    pub(crate) fn runner_log(&self) -> String {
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
    let way_out = ("127.0.0.1", bench.relay_port());
    let mut relay = TcpStream::connect(way_out).await.unwrap();
    relay.write_all(b"CONNECT a.test:443 HTTP/1.1\r\n\r\n").await.unwrap();
    let mut answer = String::new();
    relay.read_to_string(&mut answer).await.unwrap();
    assert!(answer.starts_with("HTTP/1.1 502 "), "{answer}");
    // Neither takes any number of connections.
    let mut last = String::new();
    let mut held = Vec::new();
    for _ in 0..32 {
        held.push(UnixStream::connect(&socket).await.unwrap());
    }
    let mut refused = UnixStream::connect(&socket).await.unwrap();
    refused.read_to_string(&mut last).await.unwrap();
    let mut held = Vec::new();
    for _ in 0..64 {
        held.push(TcpStream::connect(way_out).await.unwrap());
    }
    let mut refused = TcpStream::connect(way_out).await.unwrap();
    last.clear();
    refused.read_to_string(&mut last).await.unwrap();
    assert!(last.starts_with("HTTP/1.1 503 "), "{last}");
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
    assert!(!bench.disk.is_mounted());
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
    for step in 1..=3 {
        let started = |bench: &Bench| {
            let said = logged(&bench.log);
            said.iter()
                .filter(|line| line.contains("started Atlassian's runner"))
                .count()
        };
        bench.until(|bench| started(bench) == step).await;
        bench.until_up().await;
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
        }
    }
    asked.cancel();
    task.await.unwrap().unwrap();
    assert_eq!(*bench.steps.ends.lock().unwrap(), 5);
    // Before each runner and after it.
    assert_eq!(bench.runs.ends.load(Ordering::SeqCst), 6);
    let said = logged(&bench.log);
    let count = |text: &str| said.iter().filter(|line| line.contains(text)).count();
    assert_eq!((count("started Atlassian's runner"), count("a step is over")), (3, 2));
    // The fleet reads there what the runners did.
    assert_eq!(bench.runner_log().matches("Finished executing step.").count(), 2);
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
    bench.runs.fails_from.store(2, Ordering::SeqCst);
    fs::write(format!("{}/over", bench.layout.root()), "").unwrap();
    assert_eq!(task.await.unwrap().unwrap_err().to_string(), "a process stays");
    // Its guest is deleted all the same.
    assert_eq!(*bench.steps.ends.lock().unwrap(), 1);

    let mut bench = Bench::new();
    let (task, _asked) = bench.spawn();
    bench.until_up().await;
    *bench.disk.fails.lock().unwrap() = Some("remove");
    fs::write(format!("{}/over", bench.layout.root()), "").unwrap();
    let why = task.await.unwrap().unwrap_err().to_string();
    assert!(why.ends_with("the disk does not remove"), "{why}");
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
    *bench.disk.fails.lock().unwrap() = Some("create");
    assert_eq!(bench.fails().await, "the disk does not create");
    // Something of a helper that was killed is left.
    let mut bench = Bench::new();
    bench.runs.fails_from.store(1, Ordering::SeqCst);
    assert_eq!(bench.fails().await, "a process stays");

    let mut bench = Bench::new();
    bench.cli = PathBuf::from("/missing");
    bench.fails().await;
    let mut bench = Bench::new();
    fs::remove_file(&bench.launcher).unwrap();
    bench.fails().await;
    let mut bench = Bench::new();
    fs::create_dir(bench.layout.inside_marker()).unwrap();
    bench.fails().await;
    let mut bench = Bench::new();
    fs::create_dir(bench.layout.profile()).unwrap();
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

    // Nobody could end its sandbox.
    let mut bench = Bench::nested(true);
    script(Path::new(&bench.launcher), "#!/bin/sh\nexec sleep 1000\n");
    assert_eq!(bench.fails().await, "nobody could end it");
}

/// `OutsideRunnerProcess` on Linux, where the sandbox is a child of what was started.
#[tokio::test]
async fn a_sandbox_that_is_a_child_is_told_to_end() {
    let mut bench = Bench::nested(false);
    let (task, asked) = bench.spawn();
    bench.until_up().await;
    asked.cancel();
    task.await.unwrap().unwrap();
    assert!(bench.runner_log().contains("bye"), "{}", bench.runner_log());
}

/// Neither Java nor a script that it started. It tells Bitbucket for as long as it may.
#[tokio::test]
async fn a_runner_that_does_not_listen_is_killed() {
    let killed = async |mut bench: Bench| {
        let root = bench.layout.root();
        let loops = format!("trap '' TERM; while [ -d '{root}' ]; do sleep 0.02; done");
        let text = format!(
            "#!/bin/sh\nread -r secret < '{root}/control/arguments'\n({loops}) &\n: > '{root}/ready'\n{loops}\n"
        );
        script(Path::new(&bench.launcher), &text);
        let (task, asked) = bench.spawn();
        bench.until_up().await;
        asked.cancel();
        task.await.unwrap().unwrap();
    };
    tokio::join!(killed(Bench::new()), killed(Bench::nested(false)));
}

#[tokio::test]
async fn a_runner_that_does_not_ask_for_its_secret_ends() {
    let mut bench = Bench::new();
    script(Path::new(&bench.launcher), "#!/bin/sh\nsleep 1000 &\nwait\n");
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
    *bench.disk.fails.lock().unwrap() = Some("remove");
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
