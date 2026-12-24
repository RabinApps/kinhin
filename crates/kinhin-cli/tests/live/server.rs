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

/// A job as the server shows it.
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
}

impl Repository {
    pub fn create(name: &str) -> Self {
        let token = fs::read_to_string(Path::new(&variable("KINHIN_LIVE_FOLDER")).join("token")).unwrap();
        let repository = Self {
            url: variable("KINHIN_LIVE_URL"),
            scope: format!("{OWNER}/{name}"),
            token: token.trim().to_owned(),
        };
        let body = json!({"name": name, "auto_init": true, "default_branch": "main"});
        repository.send("POST", "user/repos", Some(&body)).unwrap();
        repository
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
        let job = |(name, script): &(&str, &str)| {
            let lines = script.lines().map(|line| format!("          {line}\n"));
            let lines = lines.collect::<String>();
            format!("  {name}:\n    runs-on: kinhin-docker\n    steps:\n      - run: |\n{lines}")
        };
        let jobs = jobs.iter().map(job).collect::<String>();
        let text = format!("on: workflow_dispatch\njobs:\n{jobs}");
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
        let answer = self.ask("jobs?limit=50").unwrap_or_default();
        let jobs = answer["jobs"].as_array().cloned().unwrap_or_default();
        let last = jobs
            .iter()
            .filter(|job| job["name"] == name)
            .max_by_key(|job| job["id"].as_i64());
        let text = |key: &str| last.and_then(|job| job[key].as_str()).unwrap_or_default().to_owned();
        Job {
            status: text("status"),
            conclusion: text("conclusion"),
            runner: text("runner_name"),
        }
    }

    /// The names of the registered runners, or why the server does not say.
    pub fn runners(&self) -> Result<Vec<String>, String> {
        let answer = self.ask("runners")?;
        let runners = answer["runners"].as_array().cloned().unwrap_or_default();
        let name = |runner: &Value| runner["name"].as_str().unwrap_or_default().to_owned();
        Ok(runners.iter().map(name).collect())
    }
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
