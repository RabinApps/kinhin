//! A Docker that lives in memory: `DockerFakingShell` in Swift. It keeps containers as the daemon does, and a test can
//! give any command another answer first.

use std::collections::{BTreeMap, VecDeque};
use std::io;
use std::sync::Mutex;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_domain::ShellResult;
use kinhin_testkit::runtime::conformance::{EXIT_SCRIPT, OUTPUT, OUTPUT_SCRIPT};
use tokio::sync::Notify;
use tokio_util::sync::CancellationToken;

/// A command that ran.
#[derive(Clone, Debug)]
pub struct Call {
    pub program: String,
    pub arguments: Vec<String>,
    pub input: Option<String>,
    pub timeout: Duration,
    pub tart_home: Option<String>,
}

impl Call {
    /// The arguments, for commands where none holds a space.
    pub fn line(&self) -> String {
        self.arguments.join(" ")
    }
}

/// What a command does instead of what Docker would do.
pub enum Answer {
    Result(ShellResult),
    /// It does not start.
    Missing,
    /// It runs until it is cancelled.
    Hangs,
    /// It removes the directory its last argument names, and then does what Docker does.
    RemovesItsContext,
    /// It waits for [`FakeDocker::release`], and then does what Docker does.
    Waits,
}

struct Rule {
    fragment: String,
    answers: VecDeque<Answer>,
    /// Given once the answers are used up.
    standing: Option<ShellResult>,
}

#[derive(Default)]
pub struct State {
    calls: Vec<Call>,
    rules: Vec<Rule>,
    /// The containers, and whether each runs.
    pub containers: BTreeMap<String, bool>,
    pub images: Vec<String>,
    /// The networks, and the instance each is for. Only of Apple's `container`.
    pub networks: BTreeMap<String, String>,
}

#[derive(Default)]
pub struct FakeDocker {
    state: Mutex<State>,
    /// What another tool than Docker does.
    other_tool: Option<fn(&mut State, &Call) -> ShellResult>,
    released: Notify,
}

pub fn ok(stdout: &str) -> ShellResult {
    ShellResult {
        stdout: stdout.to_owned(),
        ..ShellResult::default()
    }
}

pub fn failure(stderr: &str) -> ShellResult {
    ShellResult {
        exit_code: 1,
        stdout: String::new(),
        stderr: stderr.to_owned(),
    }
}

impl FakeDocker {
    /// One that does what `tool` does.
    pub fn other(tool: fn(&mut State, &Call) -> ShellResult) -> Self {
        Self {
            other_tool: Some(tool),
            ..Self::default()
        }
    }

    /// Answers every command whose arguments, joined with spaces, contain `fragment`. The first match wins.
    pub fn always(&self, fragment: &str, result: ShellResult) {
        self.rule(fragment, [], Some(result));
    }

    /// Answers the next such commands, one each. Later ones do what Docker does.
    pub fn next(&self, fragment: &str, answers: impl IntoIterator<Item = Answer>) {
        self.rule(fragment, answers, None);
    }

    fn rule(&self, fragment: &str, answers: impl IntoIterator<Item = Answer>, standing: Option<ShellResult>) {
        self.state.lock().unwrap().rules.push(Rule {
            fragment: fragment.to_owned(),
            answers: answers.into_iter().collect(),
            standing,
        });
    }

    /// Lets one command go on that [`Answer::Waits`].
    pub fn release(&self) {
        self.released.notify_one();
    }

    pub fn put_container(&self, name: &str, is_running: bool) {
        self.state
            .lock()
            .unwrap()
            .containers
            .insert(name.to_owned(), is_running);
    }

    pub fn networks(&self) -> Vec<String> {
        self.state.lock().unwrap().networks.keys().cloned().collect()
    }

    pub fn containers(&self) -> Vec<String> {
        self.state.lock().unwrap().containers.keys().cloned().collect()
    }

    pub fn calls(&self) -> Vec<Call> {
        self.state.lock().unwrap().calls.clone()
    }

    /// The first two words of each command, for the order of the work.
    pub fn verbs(&self) -> Vec<String> {
        self.calls().iter().map(|call| call.arguments[0].clone()).collect()
    }

    fn planned(&self, line: &str) -> Option<Answer> {
        let mut state = self.state.lock().unwrap();
        let matching = state.rules.iter_mut().filter(|rule| line.contains(&rule.fragment));
        matching.into_iter().find_map(|rule| {
            let next = rule.answers.pop_front();
            next.or_else(|| rule.standing.clone().map(Answer::Result))
        })
    }

    /// What the real command prints.
    fn simulate(&self, call: &Call) -> ShellResult {
        let mut state = self.state.lock().unwrap();
        if let Some(other_tool) = self.other_tool {
            return other_tool(&mut state, call);
        }
        let words: Vec<_> = call.arguments.iter().map(String::as_str).collect();
        match words.as_slice() {
            ["info", "--format", "{{.OSType}}"] => ok("linux\n"),
            ["info", ..] => ok("29.1.3\n"),
            ["ps", rest @ ..] => {
                let all = rest.contains(&"--all");
                let listed = state.containers.iter().filter(|(_, runs)| all || **runs);
                let names: Vec<_> = listed.map(|(name, _)| name.as_str()).collect();
                ok(&names.join("\n"))
            }
            ["run", "--detach", "--name", name, ..] => {
                if state.containers.contains_key(*name) {
                    return failure(&format!(
                        "docker: Error response from daemon: Conflict. The container name \"/{name}\" is already in use"
                    ));
                }
                state.containers.insert((*name).to_owned(), true);
                ok("4f5b2c\n")
            }
            ["run", "--rm", ..] => ok(""),
            ["start", name] => match state.containers.get_mut(*name) {
                Some(runs) => {
                    *runs = true;
                    ok(&format!("{name}\n"))
                }
                None => failure(&format!("Error response from daemon: No such container: {name}")),
            },
            // Docker 29 calls the removal of a missing container with --force a success; older ones exit with 1.
            ["rm", "--force", name] => match state.containers.remove(*name) {
                Some(_) => ok(&format!("{name}\n")),
                None => failure(&format!("Error response from daemon: No such container: {name}")),
            },
            ["image", "inspect", tag] => {
                if state.images.iter().any(|image| image == tag) {
                    ok("[{}]\n")
                } else {
                    failure(&format!("Error response from daemon: No such image: {tag}"))
                }
            }
            ["build", .., "--tag", tag, _] => {
                state.images.push((*tag).to_owned());
                ok("")
            }
            ["exec", "-i", name, "/bin/bash", "-ls"] if state.containers.get(*name) == Some(&true) => {
                match call.input.as_deref() {
                    Some(OUTPUT_SCRIPT) => ok(OUTPUT),
                    Some(EXIT_SCRIPT) => ShellResult {
                        exit_code: 3,
                        ..ShellResult::default()
                    },
                    _ => ok(""),
                }
            }
            ["exec", _, "/bin/bash", "-c", script] if script.contains("kinhin-firewall-holds") => {
                ok("kinhin-firewall-holds\n")
            }
            _ => failure("Error response from daemon: container is not running"),
        }
    }
}

#[async_trait]
impl CommandRunner for FakeDocker {
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let input = command.input.as_ref().map(|input| input.expose().clone());
        let call = Call {
            program: command.program.display().to_string(),
            arguments: command.arguments.clone(),
            input: input.map(|bytes| String::from_utf8(bytes).unwrap()),
            timeout: command.timeout,
            tart_home: command.environment.get("TART_HOME").map(|home| home.expose().clone()),
        };
        self.state.lock().unwrap().calls.push(call.clone());
        let result = match self.planned(&call.line()) {
            Some(Answer::Result(result)) => result,
            Some(Answer::Missing) => {
                return Err(CommandError::Launch {
                    program: command.program.clone(),
                    source: io::ErrorKind::NotFound.into(),
                });
            }
            Some(Answer::Hangs) => {
                cancel.cancelled().await;
                return Err(CommandError::Cancelled);
            }
            Some(Answer::RemovesItsContext) => {
                std::fs::remove_dir_all(call.arguments.last().unwrap()).unwrap();
                self.simulate(&call)
            }
            Some(Answer::Waits) => {
                self.released.notified().await;
                self.simulate(&call)
            }
            None => self.simulate(&call),
        };
        // As the real one, which stops the command and gives no result.
        if cancel.is_cancelled() {
            return Err(CommandError::Cancelled);
        }
        on_stdout(&result.stdout);
        Ok(result)
    }
}
