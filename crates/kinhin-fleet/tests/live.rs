//! Real jobs: a real Gitea, a real Docker and the engine between them. It only runs when asked to, with a Gitea that has
//! a repository for it, and an image with `/opt/gitea-runner/gitea-runner` in it (docs/plans/rust-flutter/research/
//! R11-spike makes both):
//!
//! ```text
//! KINHIN_LIVE_GITEA=http://172.17.0.1:3000 KINHIN_LIVE_REPO=bench/demo KINHIN_LIVE_TOKEN_FILE=token \
//!     KINHIN_LIVE_IMAGE=baseline-runner cargo test -p kinhin-fleet --test live -- --ignored --nocapture
//! ```
//!
//! It commits its workflows to that repository. The runners are `shared`: a `strict` one cannot reach a Gitea on this
//! machine.
#![cfg(test)]
#![cfg(unix)]

use std::collections::BTreeSet;
use std::path::Path;
use std::process::Command;
use std::sync::Arc;
use std::time::{Duration, Instant};
use std::{env, io};

use kinhin_config::{Facts, Machine, load};
use kinhin_core::clock::SystemClock;
use kinhin_core::command::{Reach, SystemRunner};
use kinhin_core::host::{self, HostResources, free_disk_gb};
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::SystemOs;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{AccountName, BuildKind, InstanceNaming, LinuxPlatform, Secret, VmPhase};
use kinhin_fleet::{Engine, FleetStatus, GiteaConnector, Parts, RunStamp, Settings, Timings, TokenSource};
use kinhin_forges::SystemPacer;
use kinhin_runtimes::{DockerRuntime, DockerSettings, Host, system_interfaces};
use serde_json::{Value, json};
use tokio::time::sleep;

/// Containers of this test only: never the prefix of a fleet.
const PREFIX: &str = "rfleet-";
const LIMIT: Duration = Duration::from_mins(3);

fn variable(name: &str) -> String {
    env::var(name).unwrap_or_else(|_| panic!("{name} is not set"))
}

fn run(program: &str, arguments: &[&str]) -> String {
    let output = Command::new(program).args(arguments).output().unwrap();
    assert!(
        output.status.success(),
        "{program}: {}",
        String::from_utf8_lossy(&output.stderr)
    );
    String::from_utf8(output.stdout).unwrap()
}

/// The containers of this test, running or not.
fn containers() -> Vec<String> {
    let filter = format!("name=^{PREFIX}");
    let names = run("docker", &["ps", "-a", "--filter", &filter, "--format", "{{.Names}}"]);
    names.lines().map(str::to_owned).collect()
}

struct Token(String);

impl TokenSource for Token {
    fn token(&self, _account: &AccountName) -> Result<Option<Secret<String>>, kinhin_core::Error> {
        Ok(Some(Secret::new(self.0.clone())))
    }
}

/// The Gitea, asked past the engine.
struct Gitea {
    repository: String,
    token: String,
}

/// A finished job: its name, its result and its runner.
type Job = (String, String, String);

impl Gitea {
    fn ask(&self, method: &str, path: &str, body: &Value) -> Value {
        let url = format!("{}/actions/{path}", self.repository);
        self.send(method, &url, body)
    }

    fn send(&self, method: &str, url: &str, body: &Value) -> Value {
        let authorization = format!("Authorization: token {}", self.token);
        let (json, body) = ("Content-Type: application/json", body.to_string());
        let answer = run(
            "curl",
            &[
                "--silent",
                "--show-error",
                "--fail-with-body",
                "--noproxy",
                "*",
                "--request",
                method,
                "--header",
                json,
                "--header",
                &authorization,
                "--data-raw",
                &body,
                url,
            ],
        );
        serde_json::from_str(&answer).unwrap_or(Value::Null)
    }

    /// Writes the workflow `name` with these jobs, each a name and what it runs.
    fn commit(&self, name: &str, jobs: &[(&str, &str)]) {
        let jobs = jobs
            .iter()
            .map(|(job, script)| format!("  {job}:\n    runs-on: kinhin-docker\n    steps:\n      - run: {script}\n"));
        let text = format!("on: workflow_dispatch\njobs:\n{}", jobs.collect::<String>());
        let url = format!("{}/contents/.gitea/workflows/{name}.yml", self.repository);
        let path = std::env::temp_dir().join(format!("{PREFIX}{name}.yml"));
        std::fs::write(&path, text).unwrap();
        let content = run("base64", &["-w0", path.to_str().unwrap()]);
        std::fs::remove_file(&path).unwrap();
        self.send("POST", &url, &json!({"content": content, "message": name}));
    }

    fn dispatch(&self, name: &str) {
        let path = format!("workflows/{name}.yml/dispatches");
        self.ask("POST", &path, &json!({"ref": "main"}));
    }

    fn runners(&self) -> usize {
        self.ask("GET", "runners", &Value::Null)["runners"]
            .as_array()
            .map_or(0, Vec::len)
    }

    /// The jobs that ended.
    fn finished(&self) -> BTreeSet<Job> {
        let answer = self.ask("GET", "jobs?limit=50", &Value::Null);
        let text = |job: &Value, key: &str| job[key].as_str().unwrap_or_default().to_owned();
        let jobs = answer["jobs"].as_array().cloned().unwrap_or_default();
        jobs.iter()
            .filter(|job| text(job, "status") == "completed")
            .map(|job| (text(job, "name"), text(job, "conclusion"), text(job, "runner_name")))
            .collect()
    }
}

/// An engine as the daemon would build it.
fn engine(folder: &Path, instance: &str, token: &str) -> (Engine, Log) {
    let scope = variable("KINHIN_LIVE_REPO");
    let image = variable("KINHIN_LIVE_IMAGE");
    let text = format!(
        "accounts: [{{name: live, forge: gitea, scope: {scope}, instance: '{instance}', allow_insecure_http: true}}]\n\
         docker: {{image: {image}, cpus: 1, memory_gb: 1}}\nisolation: shared\nmax_runners: 2\npoll_interval: 10\n\
         runtimes: {{default: docker}}\n"
    );
    let naming = InstanceNaming::resolve(Some(PREFIX), BuildKind::Debug).unwrap();
    let home = env::home_dir().unwrap_or_default();
    let loaded = load(
        &text,
        &Facts {
            host: host::facts(),
            naming: &naming,
            home: home.to_str().unwrap(),
            support_directory: folder.to_str().unwrap(),
            time_zone: "UTC",
            probe: &Machine,
        },
    );
    let resources = HostResources::measure(&SystemOs, folder);
    let settings = Settings::new(&loaded.unwrap().config, &resources).unwrap();

    let redactor = Arc::new(LogRedactor::new().unwrap());
    let clock = Arc::new(SystemClock::new());
    let (log, _writer) = Log::new(
        LogOptions::default(),
        Arc::clone(&redactor),
        clock.clone(),
        Box::new(io::sink()),
    );
    let docker = DockerSettings {
        cpus: 1,
        memory_gb: 1,
        ..DockerSettings::new(image, LinuxPlatform::native(host::ARCH))
    };
    let machine = Host {
        os: host::OS,
        home,
        path: env::var_os("PATH"),
        temporary_directory: env::temp_dir(),
        files: Arc::new(SystemOs),
        interfaces: system_interfaces,
    };
    let services = kinhin_runtimes::Services {
        runner: Arc::new(SystemRunner::new(Reach::Process)),
        redactor: Arc::clone(&redactor),
        log: log.clone(),
    };
    let http = kinhin_forges::Services {
        redactor: Arc::clone(&redactor),
        clock: clock.clone(),
        pacer: Arc::new(SystemPacer),
        log: log.clone(),
    };
    let disk = folder.to_owned();
    let engine = Engine::new(Parts {
        settings,
        runtime: Arc::new(DockerRuntime::new(docker, naming.clone(), machine, services)),
        connector: Arc::new(GiteaConnector::new(http, Arc::new(Token(token.to_owned()))).unwrap()),
        os: Arc::new(SystemOs),
        clock,
        log: log.clone(),
        redactor,
        naming,
        state_directory: folder.to_owned(),
        run_stamp: RunStamp::new(folder, kinhin_core::host::boot_id(), Arc::new(SystemOs), log.clone()),
        free_disk_gb: Arc::new(move || free_disk_gb(&SystemOs, &disk)),
        timings: Timings::default(),
    });
    (engine.unwrap(), log)
}

async fn until(engine: &Engine, log: &Log, what: &str, is_so: impl Fn(&FleetStatus) -> bool) {
    let start = Instant::now();
    while !is_so(&engine.status()) {
        if start.elapsed() > LIMIT {
            show(log);
            panic!("never: {what}\n{:#?}", engine.status());
        }
        sleep(Duration::from_millis(500)).await;
    }
    println!("== {what} (after {:.0?})", start.elapsed());
}

fn show(log: &Log) {
    for entry in &log.recent(500) {
        println!("   {:<28} {}", entry.component, entry.message);
    }
}

#[tokio::test(flavor = "multi_thread", worker_threads = 4)]
#[ignore = "needs a Gitea and a Docker daemon"]
async fn real_jobs_run_and_nothing_is_left() {
    let instance = variable("KINHIN_LIVE_GITEA");
    let token = std::fs::read_to_string(variable("KINHIN_LIVE_TOKEN_FILE")).unwrap();
    let token = token.trim();
    let gitea = Gitea {
        repository: format!("{instance}/api/v1/repos/{}", variable("KINHIN_LIVE_REPO")),
        token: token.to_owned(),
    };
    gitea.commit("passes", &[("passes", "echo it works")]);
    gitea.commit("fails", &[("fails", "exit 3")]);
    gitea.commit("pair", &[("left", "sleep 8"), ("right", "sleep 8")]);
    gitea.commit("slow", &[("slow", "sleep 25")]);
    assert_eq!((containers(), gitea.runners()), (Vec::new(), 0), "before");

    let folder = tempfile::tempdir().unwrap();
    let (first, log) = engine(folder.path(), &instance, token);
    first.start().await.unwrap();

    let job = |name: &str| gitea.finished().into_iter().find(|(job, ..)| job == name);
    for (name, conclusion) in [("passes", "success"), ("fails", "failure")] {
        gitea.dispatch(name);
        first.poll_now();
        until(&first, &log, &format!("job '{name}' ended"), |_| job(name).is_some()).await;
        let (_, result, runner) = job(name).unwrap();
        println!("   {name}: {result} on {runner}");
        assert_eq!(result, conclusion);
        assert!(runner.starts_with(PREFIX));
        until(&first, &log, "its instance is gone", |status| status.records.is_empty()).await;
        assert_eq!((containers(), gitea.runners()), (Vec::new(), 0));
    }

    gitea.dispatch("pair");
    first.poll_now();
    until(&first, &log, "two jobs run at once", |status| {
        let busy = status.records.iter().filter(|record| record.phase == VmPhase::Busy);
        busy.count() == 2
    })
    .await;
    println!("   containers: {:?}", containers());
    until(&first, &log, "both ended", |_| job("left").and(job("right")).is_some()).await;
    let (left, right) = (job("left").unwrap(), job("right").unwrap());
    println!("   {left:?} {right:?}");
    assert_eq!((left.1.as_str(), right.1.as_str()), ("success", "success"));
    assert_ne!(left.2, right.2);

    // The next engine takes over a job that runs.
    until(&first, &log, "their instances are gone", |status| {
        status.records.is_empty()
    })
    .await;
    gitea.dispatch("slow");
    first.poll_now();
    let is_busy = |status: &FleetStatus| status.records.iter().any(|record| record.phase == VmPhase::Busy);
    until(&first, &log, "job 'slow' runs", is_busy).await;
    first.detach().await;
    let kept = containers();
    println!("   detached; left: {kept:?}");
    show(&log);
    assert_eq!(kept.len(), 1);

    let (second, log) = engine(folder.path(), &instance, token);
    second.start().await.unwrap();
    until(&second, &log, "job 'slow' ended", |_| job("slow").is_some()).await;
    println!("   {:?}", job("slow").unwrap());
    assert_eq!(
        job("slow"),
        Some(("slow".to_owned(), "success".to_owned(), kept[0].clone()))
    );
    second.stop().await;
    show(&log);
    println!("   left: {:?}, {} runners", containers(), gitea.runners());
    assert_eq!((containers(), gitea.runners()), (Vec::new(), 0), "after");
}
