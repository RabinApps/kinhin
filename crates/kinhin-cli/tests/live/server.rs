//! The Gitea or Forgejo that the script started, asked past kinhin.

use std::io::Write;
use std::path::Path;
use std::process::{Command, Stdio};
use std::{env, fs};

use serde_json::{Value, json};

use crate::docker::{docker, run};

const OWNER: &str = "live";

pub fn variable(name: &str) -> String {
    env::var(name).unwrap_or_else(|_| panic!("{name} is not set: run scripts/rust/live-test.sh"))
}

/// What the server is. The two differ in what their API says, see docs/forges/gitea.md.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Kind {
    Gitea,
    Forgejo { major: u32 },
}

impl Kind {
    /// From a version such as `1.26.4`, or `15.0.0+gitea-1.22.0` on Forgejo.
    fn of(version: &str) -> Self {
        if !version.contains("+gitea-") {
            return Self::Gitea;
        }
        let major = version.split('.').next().unwrap().parse().unwrap();
        Self::Forgejo { major }
    }
}

/// A job as the server shows it, in Gitea's words.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Job {
    pub status: String,
    pub conclusion: String,
    pub runner: String,
}

impl Job {
    /// Whether it ended, and how.
    pub fn ended(&self, conclusion: &str) -> bool {
        self.status == "completed" && self.conclusion == conclusion
    }
}

/// One repository on the server.
pub struct Repository {
    url: String,
    /// `owner/name`.
    pub scope: String,
    pub token: String,
    kind: Kind,
}

impl Repository {
    pub fn create(name: &str) -> Self {
        let token = fs::read_to_string(Path::new(&variable("KINHIN_LIVE_FOLDER")).join("token")).unwrap();
        let mut repository = Self {
            url: variable("KINHIN_LIVE_URL"),
            scope: format!("{OWNER}/{name}"),
            token: token.trim().to_owned(),
            kind: Kind::Gitea,
        };
        let version = repository.send("GET", "version", None).unwrap();
        repository.kind = Kind::of(version["version"].as_str().unwrap());
        let body = json!({"name": name, "auto_init": true, "default_branch": "main"});
        repository.send("POST", "user/repos", Some(&body)).unwrap();
        repository
    }

    /// What an account on this server has as its `forge`.
    pub fn forge(&self) -> &'static str {
        match self.kind {
            Kind::Gitea => "gitea",
            Kind::Forgejo { .. } => "forgejo",
        }
    }

    /// Whether the server lists its runners and removes them. Forgejo does from 15.
    pub fn lists_runners(&self) -> bool {
        !matches!(self.kind, Kind::Forgejo { major: ..15 })
    }

    /// Whether the server ends a runner after its job when it is asked to. Forgejo does from 15.
    pub fn holds_runners_to_one_job(&self) -> bool {
        self.lists_runners()
    }

    /// Whether a workflow can cancel another one of its group. Forgejo's can from 13.
    pub fn has_concurrency_groups(&self) -> bool {
        !matches!(self.kind, Kind::Forgejo { major: ..13 })
    }

    fn send(&self, method: &str, path: &str, body: Option<&Value>) -> Result<Value, String> {
        let authorization = format!("Authorization: token {}", self.token);
        let url = format!("{}/api/v1/{path}", self.url);
        let mut arguments = vec!["--silent", "--show-error", "--fail-with-body", "--max-time", "10"];
        arguments.extend(["--noproxy", "*", "--request", method, "--header", &authorization]);
        let body = body.map(Value::to_string);
        if let Some(body) = &body {
            arguments.extend(["--header", "Content-Type: application/json", "--data-raw", body]);
        }
        arguments.push(&url);
        let answer = run("curl", &arguments)?;
        Ok(serde_json::from_str(&answer).unwrap_or(Value::Null))
    }

    fn ask(&self, path: &str) -> Result<Value, String> {
        self.send("GET", &format!("repos/{}/actions/{path}", self.scope), None)
    }

    /// Writes the workflow `name`. Each job has a name and the lines it runs.
    pub fn commit(&self, name: &str, jobs: &[(&str, &str)]) {
        self.commit_for("kinhin-docker", "", name, jobs);
    }

    /// The same for runners with `label`, with `settings` for the whole workflow, in lines.
    pub fn commit_for(&self, label: &str, settings: &str, name: &str, jobs: &[(&str, &str)]) {
        let job = |(name, script): &(&str, &str)| {
            let lines = script.lines().map(|line| format!("          {line}\n"));
            let lines = lines.collect::<String>();
            format!("  {name}:\n    runs-on: {label}\n    steps:\n      - run: |\n{lines}")
        };
        let jobs = jobs.iter().map(job).collect::<String>();
        let text = format!("on: workflow_dispatch\n{settings}jobs:\n{jobs}");
        let path = format!("repos/{}/contents/.gitea/workflows/{name}.yml", self.scope);
        let body = json!({"content": base64(&text), "message": name});
        self.send("POST", &path, Some(&body)).unwrap();
    }

    /// Queues the jobs of the workflow `name`.
    pub fn dispatch(&self, name: &str) {
        let path = format!("repos/{}/actions/workflows/{name}.yml/dispatches", self.scope);
        self.send("POST", &path, Some(&json!({"ref": "main"}))).unwrap();
    }

    /// The last job `name`. One without a status when there is none, or the server does not say.
    pub fn job(&self, name: &str) -> Job {
        match self.kind {
            Kind::Gitea => self.listed_job(name),
            Kind::Forgejo { .. } => self.task(name).unwrap_or_default(),
        }
    }

    /// The number of the last job `name`, 0 without one. Only Gitea says.
    pub fn newest(&self, name: &str) -> i64 {
        let last = self.last_listed(name);
        last.and_then(|job| job["id"].as_i64()).unwrap_or_default()
    }

    /// The last job `name` as Gitea lists it. It lists the oldest first, 50 at once at most.
    fn last_listed(&self, name: &str) -> Option<Value> {
        let count = self.ask("jobs?limit=1").ok()?["total_count"].as_u64()?;
        let last = count.div_ceil(50).max(1);
        let pages = last.saturating_sub(1).max(1)..=last;
        let pages = pages.map(|page| self.ask(&format!("jobs?limit=50&page={page}")).unwrap_or_default());
        let jobs = pages.flat_map(|page| page["jobs"].as_array().cloned().unwrap_or_default());
        jobs.filter(|job| job["name"] == name)
            .max_by_key(|job| job["id"].as_i64())
    }

    fn listed_job(&self, name: &str) -> Job {
        let last = self.last_listed(name);
        let text = |key: &str| {
            last.as_ref()
                .and_then(|job| job[key].as_str())
                .unwrap_or_default()
                .to_owned()
        };
        Job {
            status: text("status"),
            conclusion: text("conclusion"),
            runner: text("runner_name"),
        }
    }

    /// Forgejo has no list of jobs, only one of tasks: the jobs that a runner has taken. It does not name the runner, so
    /// the server's database has to.
    fn task(&self, name: &str) -> Option<Job> {
        let answer = self.ask("tasks?limit=50").ok()?;
        let tasks = answer["workflow_runs"].as_array()?.iter();
        let last = tasks
            .filter(|task| task["name"] == name)
            .max_by_key(|task| task["id"].as_i64())?;
        let query = "SELECT action_runner.name FROM action_task JOIN action_runner \
            ON action_runner.id = action_task.runner_id WHERE action_task.id = ";
        let runner = select(&format!("{query}{}", last["id"].as_i64()?)).ok()?.concat();
        let (status, conclusion) = match last["status"].as_str()? {
            "running" => ("in_progress", ""),
            conclusion => ("completed", conclusion),
        };
        Some(Job {
            status: status.to_owned(),
            conclusion: conclusion.to_owned(),
            runner,
        })
    }

    /// Whether the server answers.
    pub fn is_up(&self) -> bool {
        self.ask("tasks?limit=1").is_ok()
    }

    /// The runners that a server without a list of them keeps for good.
    pub fn kept_runners(&self) -> Vec<String> {
        let (_, name) = self.scope.split_once('/').unwrap();
        let query = "SELECT action_runner.name FROM action_runner JOIN repository \
            ON repository.id = action_runner.repo_id WHERE action_runner.deleted IS NULL AND repository.name = ";
        select(&format!("{query}'{name}'")).unwrap()
    }

    /// The names of the registered runners, or why the server does not say.
    pub fn runners(&self) -> Result<Vec<String>, String> {
        let answer = self.ask("runners")?;
        // Forgejo answers with the list alone.
        let runners = answer.as_array().or(answer["runners"].as_array());
        let runners = runners.cloned().unwrap_or_default();
        let name = |runner: &Value| runner["name"].as_str().unwrap_or_default().to_owned();
        Ok(runners.iter().map(name).collect())
    }
}

/// Asks Forgejo's database. Returns a line for each row.
fn select(query: &str) -> Result<Vec<String>, String> {
    let database = "/data/gitea/gitea.db";
    let sqlite = ["exec", "--user", "1000", &container(), "sqlite3", "-readonly", database].map(str::to_owned);
    let mut arguments: Vec<_> = sqlite.iter().map(String::as_str).collect();
    arguments.push(query);
    Ok(run("docker", &arguments)?.lines().map(str::to_owned).collect())
}

/// What the script calls the server's container.
fn container() -> String {
    variable("KINHIN_LIVE_SERVER")
}

/// The server no longer answers, and keeps its connections.
pub struct Hanging(());

impl Hanging {
    pub fn begin() -> Self {
        docker(&["pause", &container()]);
        Self(())
    }
}

impl Drop for Hanging {
    fn drop(&mut self) {
        docker(&["unpause", &container()]);
    }
}

/// The server does not run, and its port refuses connections.
pub struct Down(());

impl Down {
    pub fn begin() -> Self {
        docker(&["stop", "--timeout", "3", &container()]);
        Self(())
    }
}

impl Drop for Down {
    fn drop(&mut self) {
        docker(&["start", &container()]);
    }
}

/// The address of the server inside Docker's network.
pub fn private_address() -> String {
    let format = "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}";
    docker(&["inspect", "--format", format, &container()]).trim().to_owned()
}

/// `text` in Base64. With openssl, which is the same on every system.
pub fn base64(text: &str) -> String {
    let mut child = Command::new("openssl")
        .args(["base64", "-A"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    child.stdin.take().unwrap().write_all(text.as_bytes()).unwrap();
    let output = child.wait_with_output().unwrap();
    assert!(output.status.success());
    String::from_utf8(output.stdout).unwrap().trim().to_owned()
}
