//! One host: a folder, a `docker`, a Gitea and the daemons that run there.

use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::{ExitStatus, Output, Stdio};
use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

use kinhin_daemon::Client;
use rustix::process::{Pid, Signal, kill_process};
use serde_json::{Value, json};
use tempfile::TempDir;
use tokio::process::{Child, Command};
use tokio::time::{sleep, timeout};
use wiremock::matchers::any;
use wiremock::{Mock, MockServer, Request, ResponseTemplate};

/// Instances of these tests only: never the prefix of a fleet.
const PREFIX: &str = "e2etest-";
const LIMIT: Duration = Duration::from_mins(1);
const DOCKER: &str = include_str!("docker.sh");

/// What the Gitea says. It lists the runners that the `docker` registered.
struct Gitea {
    folder: PathBuf,
    /// How many jobs wait.
    waiting: AtomicUsize,
}

impl Gitea {
    fn answer(&self, request: &Request) -> ResponseTemplate {
        let query = request.url.query().unwrap_or_default();
        let path = request.url.path();
        if request
            .headers
            .get("authorization")
            .is_none_or(|value| value != "token the-token")
        {
            return ResponseTemplate::new(401);
        }
        let body = match path.strip_prefix("/api/v1/repos/acme/api/actions") {
            None if path == "/api/v1/version" => json!({"version": "1.26.0"}),
            Some("/runners/registration-token") => json!({"token": "a-registration-token"}),
            Some("/runners") => self.runners(),
            Some("/jobs") if query.contains("status=queued") => self.queue(),
            Some("/jobs") => json!({"jobs": [], "total_count": 0}),
            Some("/tasks") => json!({"workflow_runs": [], "total_count": 0}),
            Some(runner) if request.method.as_str() == "DELETE" => {
                self.delete(runner.rsplit('/').next().unwrap_or_default());
                return ResponseTemplate::new(204);
            }
            _ => return ResponseTemplate::new(404),
        };
        ResponseTemplate::new(200).set_body_json(body)
    }

    fn names(&self) -> Vec<String> {
        names(&self.folder.join("runners"))
    }

    fn runners(&self) -> Value {
        let runners = self.names().into_iter().map(|name| {
            let busy = self.folder.join(format!("busy-{name}")).exists();
            json!({"id": id_of(&name), "name": name, "status": "online", "busy": busy})
        });
        let runners: Vec<_> = runners.collect();
        json!({"total_count": runners.len(), "runners": runners})
    }

    fn delete(&self, id: &str) {
        let runner = self.names().into_iter().find(|name| id_of(name).to_string() == id);
        fs::remove_file(self.folder.join("runners").join(runner.unwrap())).unwrap();
    }

    fn queue(&self) -> Value {
        let jobs = (0..self.waiting.load(Ordering::SeqCst)).map(
            |job| json!({"id": job + 1, "name": format!("job {job}"), "status": "queued", "labels": ["kinhin-docker"]}),
        );
        let jobs: Vec<_> = jobs.collect();
        json!({"total_count": jobs.len(), "jobs": jobs})
    }
}

/// A number that stays the same for a name.
fn id_of(name: &str) -> u32 {
    let add = |id: u32, byte| id.wrapping_mul(31).wrapping_add(u32::from(byte)) & 0x7fff_ffff;
    name.bytes().fold(7, add)
}

fn names(folder: &Path) -> Vec<String> {
    let entries = fs::read_dir(folder).unwrap();
    let names = entries.map(|entry| entry.unwrap().file_name().into_string().unwrap());
    names.collect()
}

pub struct TestHost {
    folder: TempDir,
    gitea: Arc<Gitea>,
    _server: MockServer,
}

impl TestHost {
    /// A host whose config asks for one Docker runner at a time.
    pub async fn new() -> Self {
        // A socket's path has to be short.
        let folder = tempfile::Builder::new().prefix("kh-").tempdir_in("/tmp").unwrap();
        for name in ["bin", "docker/containers", "docker/runners", "support", "home"] {
            fs::create_dir_all(folder.path().join(name)).unwrap();
        }
        let docker = folder.path().join("bin/docker");
        fs::write(&docker, DOCKER).unwrap();
        fs::set_permissions(&docker, fs::Permissions::from_mode(0o755)).unwrap();
        let gitea = Arc::new(Gitea {
            folder: folder.path().join("docker"),
            waiting: AtomicUsize::new(0),
        });
        let server = MockServer::start().await;
        let answers = gitea.clone();
        let answer = move |request: &Request| answers.answer(request);
        Mock::given(any()).respond_with(answer).mount(&server).await;
        let config = format!(
            "accounts: [{{name: main, forge: gitea, scope: acme/api, instance: '{}', allow_insecure_http: true}}]
docker: {{image: runner, cpus: 1, memory_gb: 1}}
image_updates: {{mode: off}}
runtimes: {{default: docker, tart: {{enabled: false}}}}
reserve: {{cpu: 0, memory_gb: 0, disk_gb: 0}}
isolation: shared
max_runners: 1
poll_interval: 10
",
            server.uri()
        );
        let host = Self {
            folder,
            gitea,
            _server: server,
        };
        host.configure(&config);
        host
    }

    fn config_file(&self) -> PathBuf {
        self.folder.path().join("support/config.yaml")
    }

    pub fn configure(&self, text: &str) {
        fs::write(self.config_file(), text).unwrap();
    }

    pub fn config(&self) -> String {
        fs::read_to_string(self.config_file()).unwrap()
    }

    pub fn queue(&self, jobs: usize) {
        self.gitea.waiting.store(jobs, Ordering::SeqCst);
    }

    pub fn containers(&self) -> Vec<String> {
        names(&self.folder.path().join("docker/containers"))
    }

    pub fn runners(&self) -> Vec<String> {
        self.gitea.names()
    }

    /// The runner takes the job that waits.
    pub fn take_job(&self, runner: &str) {
        fs::write(self.gitea.folder.join(format!("busy-{runner}")), "").unwrap();
        self.queue(0);
    }

    /// Its job ends, and the server forgets the runner, as it does with one for a single job.
    pub fn finish_job(&self, runner: &str) {
        fs::remove_file(self.gitea.folder.join("runners").join(runner)).unwrap();
    }

    fn command(&self, arguments: &[&str]) -> Command {
        let path = self.folder.path();
        let mut command = Command::new(env!("CARGO_BIN_EXE_kinhin"));
        // The rest of the environment stays: the coverage tool passes the name of its file there.
        for (name, _) in std::env::vars_os() {
            let name = name.to_string_lossy();
            if name.starts_with("KINHIN_") || name.to_lowercase().ends_with("_proxy") {
                command.env_remove(name.as_ref());
            }
        }
        command
            .args(arguments)
            .env("HOME", path.join("home"))
            .env("KINHIN_DOCKER_PATH", path.join("bin/docker"))
            .env("KINHIN_SUPPORT_DIR", path.join("support"))
            .env("KINHIN_INSTANCE_PREFIX", PREFIX)
            .env("KINHIN_TOKEN_STORE", "env")
            .env("KINHIN_FAKE_DOCKER", path.join("docker"))
            .stdin(Stdio::null())
            .kill_on_drop(true);
        command
    }

    /// Runs a command to its end.
    pub async fn run(&self, arguments: &[&str]) -> Output {
        timeout(LIMIT, self.command(arguments).output()).await.unwrap().unwrap()
    }

    /// The exit code of a command.
    pub async fn code(&self, arguments: &[&str]) -> i32 {
        self.run(arguments).await.status.code().unwrap()
    }

    /// Starts a command that runs until it is told to end, with a token or without.
    pub fn spawn(&self, command: &str, has_token: bool) -> Running {
        let mut command = self.command(&[command]);
        if has_token {
            command.env("KINHIN_TOKEN_MAIN", "the-token");
        }
        let child = command.stdout(Stdio::piped()).stderr(Stdio::null()).spawn();
        Running(child.unwrap())
    }

    /// Starts a daemon and waits until it answers.
    pub async fn daemon(&self, has_token: bool) -> Running {
        let daemon = self.spawn("daemon", has_token);
        let answers = async || self.code(&["status", "-q"]).await == 0;
        self.until("the daemon answers", answers).await;
        daemon
    }

    /// A client of the daemon's socket.
    pub fn client(&self) -> Client {
        Client::new(self.folder.path().join("support/daemon.sock"))
    }

    /// Makes the `docker` misbehave in the way that `docker.sh` calls `name`, or no longer.
    pub fn misbehave(&self, name: &str, does: bool) {
        let file = self.folder.path().join("docker").join(name);
        if does {
            fs::write(file, "").unwrap();
        } else {
            fs::remove_file(file).unwrap();
        }
    }

    /// The `fleet` of `status --json`.
    pub async fn fleet(&self) -> Value {
        let output = self.run(&["status", "--json"]).await;
        let mut document: Value = serde_json::from_slice(&output.stdout).unwrap();
        document["fleet"].take()
    }

    /// Asks again and again: there is no event for what another process does.
    pub async fn until(&self, what: &str, is_so: impl AsyncFn() -> bool) {
        let wait = async {
            while !is_so().await {
                sleep(Duration::from_millis(100)).await;
            }
        };
        if timeout(LIMIT, wait).await.is_err() {
            let log = self.folder.path().join("support/logs/kinhin.log");
            let log = fs::read_to_string(log).unwrap_or_default();
            panic!("never: {what}\n{log}");
        }
    }
}

/// A process that runs until it is told to end.
pub struct Running(Child);

impl Running {
    /// Sends `signal`, and returns how the process ended and what it had printed.
    pub async fn end(self, signal: Signal) -> (ExitStatus, String) {
        let id = i32::try_from(self.0.id().unwrap()).unwrap();
        kill_process(Pid::from_raw(id).unwrap(), signal).unwrap();
        let output = timeout(LIMIT, self.0.wait_with_output()).await.unwrap().unwrap();
        (output.status, String::from_utf8(output.stdout).unwrap())
    }
}
