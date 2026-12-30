//! Runs a command as the binary does, with buffers for its output, and a daemon in memory.

use std::collections::BTreeMap;
use std::ffi::OsString;
use std::future::poll_fn;
use std::io::{self, BufRead, Write};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::task::Poll;

use async_trait::async_trait;
use kinhin_cli::{EndRequest, Executable, Process, ToolHost};
use kinhin_core::clock::{Clock, SystemClock};
use kinhin_core::credentials::SessionTokens;
use kinhin_core::paths::Platform;
use kinhin_core::redact::LogRedactor;
use kinhin_core::update::ReleaseSource;
use kinhin_daemon::{
    Client, Connect, Error, HostAgentSource, Launch, Launched, Launcher, Outcome as VmOutcome, RunnerFeeds, Stream,
};
use kinhin_domain::BuildKind;
use kinhin_testkit::command::FakeRunner;
use serde_json::{Value, json};
use tempfile::TempDir;
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader, DuplexStream, duplex, split};
use tokio::sync::mpsc::UnboundedReceiver;

/// A stream that keeps what is written to it.
#[derive(Clone, Default)]
pub struct Buffer(Arc<Mutex<Vec<u8>>>);

impl Buffer {
    pub fn text(&self) -> String {
        String::from_utf8(self.0.lock().unwrap().clone()).unwrap()
    }
}

impl Write for Buffer {
    fn write(&mut self, data: &[u8]) -> io::Result<usize> {
        self.0.lock().unwrap().extend_from_slice(data);
        Ok(data.len())
    }

    fn flush(&mut self) -> io::Result<()> {
        Ok(())
    }
}

/// What the daemon answers to a method: a payload or none, or why it refuses.
pub type Reply = Result<Option<Value>, &'static str>;

/// A daemon that gives the next of its answers for each method, and the last one again and again.
#[derive(Default)]
pub struct Script(
    Mutex<BTreeMap<&'static str, Vec<Reply>>>,
    Mutex<Vec<String>>,
    Mutex<Vec<Value>>,
);

impl Script {
    pub fn new(replies: &[(&'static str, Reply)]) -> Arc<Self> {
        let script = Self::default();
        for (method, reply) in replies {
            script.0.lock().unwrap().entry(method).or_default().push(reply.clone());
        }
        Arc::new(script)
    }

    /// The methods that were called, without `ping`.
    pub fn calls(&self) -> Vec<String> {
        let calls = self.1.lock().unwrap().clone();
        calls.into_iter().filter(|method| method != "ping").collect()
    }

    /// What the calls said that said something.
    pub fn requests(&self) -> Vec<Value> {
        self.2.lock().unwrap().clone()
    }

    fn answer(&self, request: &Value) -> Value {
        let method = request["method"].as_str().unwrap();
        let payload = request.get("payload").filter(|payload| !payload.is_null());
        let payload = payload.map(|payload| {
            let payload: kinhin_schema::Base64Json = serde_json::from_value(payload.clone()).unwrap();
            serde_json::from_slice(payload.document()).unwrap()
        });
        self.2.lock().unwrap().extend(payload);
        self.1.lock().unwrap().push(method.to_owned());
        let mut replies = self.0.lock().unwrap();
        let replies = replies.get_mut(method);
        let reply = replies.map_or(Ok(None), |replies| match &replies[..] {
            [last] => last.clone(),
            _ => replies.remove(0),
        });
        match reply {
            Ok(None) => json!({"id": 1, "ok": true}),
            Ok(Some(payload)) => {
                let document = kinhin_schema::Base64Json::from_document(serde_json::to_vec(&payload).unwrap());
                json!({"id": 1, "ok": true, "payload": document})
            }
            Err(why) => json!({"id": 1, "ok": false, "error": why}),
        }
    }
}

struct Wire(Option<Arc<Script>>);

#[async_trait]
impl Connect for Wire {
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        let script = self.0.clone().ok_or_else(|| Error::ConnectionFailed {
            path: PathBuf::from("daemon.sock"),
            source: None,
        })?;
        let (ours, theirs) = duplex(1024 * 1024);
        tokio::spawn(serve(theirs, script));
        Ok(Box::new(ours))
    }
}

async fn serve(connection: DuplexStream, script: Arc<Script>) {
    let (read, mut write) = split(connection);
    let request = BufReader::new(read).lines().next_line().await.unwrap().unwrap();
    let answer = script.answer(&serde_json::from_str(&request).unwrap());
    write.write_all(format!("{answer}\n").as_bytes()).await.unwrap();
}

/// What a command left behind.
#[derive(Debug, PartialEq, Eq)]
pub struct Outcome {
    pub code: u8,
    pub stdout: String,
    pub stderr: String,
}

impl Outcome {
    pub fn json(&self) -> Value {
        assert_eq!(self.stderr, "");
        serde_json::from_str(&self.stdout).unwrap()
    }
}

/// Starts VMs of Tart that never end by themselves.
struct FakeVms;

impl Launcher for FakeVms {
    fn launch(&self, _launch: Launch) -> io::Result<Box<dyn Launched>> {
        Ok(Box::new(RunningVm))
    }
}

struct RunningVm;

impl Launched for RunningVm {
    fn outcome(&mut self) -> Option<VmOutcome> {
        None
    }
}

/// Shows what is typed again when it goes.
struct Shown(Arc<AtomicBool>);

impl Drop for Shown {
    fn drop(&mut self) {
        self.0.store(false, Ordering::SeqCst);
    }
}

/// The folder of one user.
pub struct World {
    pub folder: TempDir,
    pub environment: BTreeMap<OsString, OsString>,
    pub daemon: Option<Arc<Script>>,
    pub clock: Arc<dyn Clock>,
    pub redactor: fn() -> Result<LogRedactor, regex::Error>,
    pub listen: fn() -> io::Result<EndRequest>,
    /// Requests to end a command that puts something back. Each `()` is one.
    pub interrupts: Arc<Mutex<Option<UnboundedReceiver<()>>>>,
    pub is_deaf: bool,
    pub platform: Platform,
    /// What the commands save while the environment is the store. The next one finds it.
    pub session: SessionTokens,
    pub build: BuildKind,
    pub executable: Executable,
    pub runner: Arc<FakeRunner>,
    /// Who runs the command: 0 for root. The disk of root is `folder/root`.
    #[cfg(unix)]
    pub user: u32,
    #[cfg(unix)]
    pub disk: Arc<kinhin_testkit::tree::FakeTree>,
    pub agent_source: HostAgentSource,
    pub releases: ReleaseSource,
    /// The programs that are there, by default none.
    pub tools: ToolHost,
    pub log: Buffer,
    /// What the user types.
    pub answers: String,
    /// Standard input in the place of `answers`, for one command.
    pub stdin: Mutex<Option<Box<dyn BufRead + Send>>>,
    pub is_interactive: bool,
    /// Whether the output goes to a terminal.
    pub shows_in_terminal: bool,
    /// Whether the terminal hides what the user types now. `None` when it cannot.
    pub is_hidden: Option<Arc<AtomicBool>>,
}

impl World {
    pub fn new() -> Self {
        let folder = tempfile::tempdir().unwrap();
        let mut world = Self {
            environment: BTreeMap::new(),
            daemon: None,
            clock: Arc::new(SystemClock::new()),
            redactor: LogRedactor::new,
            // The process is asked to end at once.
            listen: || Ok(Box::pin(async {})),
            interrupts: Arc::default(),
            is_deaf: false,
            platform: Platform::CURRENT,
            session: SessionTokens::default(),
            build: BuildKind::CURRENT,
            executable: Arc::new(|| Ok("/usr/local/bin/kinhin".into())),
            runner: Arc::new(FakeRunner::new()),
            #[cfg(unix)]
            user: 501,
            #[cfg(unix)]
            disk: Arc::new(kinhin_testkit::tree::FakeTree::new(
                &folder.path().join("root"),
                Some((0, 0)),
            )),
            agent_source: HostAgentSource::default(),
            // Nobody is there.
            releases: ReleaseSource::new("http://127.0.0.1:1", "a key"),
            tools: ToolHost {
                facts: kinhin_core::host::facts(),
                os: Arc::new(kinhin_core::os::SystemOs),
                find: Arc::new(|_| None),
                root: folder.path().join("root"),
                is_root: false,
                in_terminal: Arc::new(|line| Err(format!("nobody expects {line:?}"))),
            },
            log: Buffer::default(),
            answers: String::new(),
            stdin: Mutex::default(),
            is_interactive: false,
            shows_in_terminal: false,
            is_hidden: Some(Arc::default()),
            folder,
        };
        let support = world.support().into_os_string();
        world.environment.insert("KINHIN_SUPPORT_DIR".into(), support);
        world.set("KINHIN_TOKEN_STORE", "env");
        world
    }

    pub fn with_daemon(daemon: &Arc<Script>) -> Self {
        Self {
            daemon: Some(daemon.clone()),
            ..Self::new()
        }
    }

    pub fn set(&mut self, name: &str, value: &str) {
        self.environment.insert(name.into(), value.into());
    }

    pub fn support(&self) -> PathBuf {
        self.folder.path().join("support")
    }

    pub fn write(&self, name: &str, text: &str) {
        let file = self.support().join(name);
        std::fs::create_dir_all(file.parent().unwrap()).unwrap();
        std::fs::write(file, text).unwrap();
    }

    /// Runs `kinhin` with these arguments.
    pub async fn run(&self, arguments: &[&str]) -> Outcome {
        self.outcome(arguments, kinhin_cli::run).await
    }

    /// Runs what looks after a runner outside its containers, with these arguments after its name.
    #[cfg(unix)]
    pub async fn help_outside_runner(&self, arguments: &[&str]) -> Outcome {
        let arguments: Vec<_> = arguments.iter().map(|word| (*word).to_owned()).collect();
        let help = |process| kinhin_cli::help_outside_runner(process, arguments);
        self.outcome(&[], help).await
    }

    async fn outcome<F: Future<Output = u8>>(&self, arguments: &[&str], run: impl FnOnce(Process) -> F) -> Outcome {
        let (stdout, stderr) = (Buffer::default(), Buffer::default());
        let code = Box::pin(run(self.process(arguments, &stdout, &stderr))).await;
        Outcome {
            code,
            stdout: stdout.text(),
            stderr: stderr.text(),
        }
    }

    fn process(&self, arguments: &[&str], stdout: &Buffer, stderr: &Buffer) -> Process {
        let daemon = self.daemon.clone();
        let stdin = self.stdin.lock().unwrap().take();
        let (interrupts, is_deaf) = (self.interrupts.clone(), self.is_deaf);
        Process {
            arguments: ["kinhin"].iter().chain(arguments).map(OsString::from).collect(),
            environment: self.environment.clone(),
            home: self.folder.path().join("home"),
            working_directory: self.folder.path().to_owned(),
            temporary_directory: self.folder.path().to_owned(),
            stdin: stdin.unwrap_or_else(|| Box::new(io::Cursor::new(self.answers.clone()))),
            is_interactive: self.is_interactive,
            stdout: Box::new(stdout.clone()),
            shows_in_terminal: self.shows_in_terminal,
            stderr: Box::new(stderr.clone()),
            log: Box::new(self.log.clone()),
            clock: self.clock.clone(),
            redactor: self.redactor,
            listen: self.listen,
            listen_in_terminal: Box::new(move || {
                if is_deaf {
                    return Err(io::ErrorKind::Unsupported.into());
                }
                let mut interrupts = interrupts.lock().unwrap().take();
                Ok(Box::pin(poll_fn(move |context| match &mut interrupts {
                    Some(interrupts) => interrupts.poll_recv(context).map(Option::unwrap),
                    None => Poll::Pending,
                })))
            }),
            hide_input: {
                let is_hidden = self.is_hidden.clone();
                Box::new(move || {
                    let is_hidden = is_hidden.clone()?;
                    is_hidden.store(true, Ordering::SeqCst);
                    Some(Box::new(Shown(is_hidden)))
                })
            },
            platform: self.platform,
            session: self.session.clone(),
            build: self.build,
            executable: self.executable.clone(),
            runner: self.runner.clone(),
            launcher: Arc::new(FakeVms),
            #[cfg(unix)]
            root: kinhin_features::sandbox::RootHost {
                tree: self.disk.clone(),
                effective_user: self.user,
            },
            #[cfg(unix)]
            exec: |line| io::Error::other(format!("became {}", line.join(" "))),
            connect: Box::new(move |_| Client::over(Arc::new(Wire(daemon.clone())))),
            agent_source: self.agent_source.clone(),
            releases: self.releases.clone(),
            tools: self.tools.clone(),
            // Nobody is there, so the versions that kinhin knows are taken.
            runner_feeds: RunnerFeeds {
                github: "http://127.0.0.1:1".to_owned(),
                gitea: "http://127.0.0.1:1".to_owned(),
                gitlab: "http://127.0.0.1:1".to_owned(),
            },
        }
    }
}

/// What says that the daemon is installed on Windows.
pub fn task(world: &World) -> PathBuf {
    world.support().join("daemon-service.json")
}

/// A user whom Windows knows, and a kinhin with all its programs.
pub fn give_task_scheduler(world: &mut World) {
    let who = kinhin_testkit::command::Reply::says("\"pc\\me\",\"S-1-5-21-1\"\r\n");
    world.runner.on("/user", [who]);
    let folder = world.folder.path().join("program");
    std::fs::create_dir_all(&folder).unwrap();
    std::fs::write(folder.join("kinhin-background.exe"), "").unwrap();
    world.executable = Arc::new(move || Ok(folder.join("kinhin.exe")));
}
