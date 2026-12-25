//! The process between kinhin and a runner agent. It outlives kinhin, so a job goes on while kinhin restarts, and with
//! it ends everything the runner started. kinhin's own command is that process, when it gets
//! [`HOST_SUPERVISOR_ARGUMENT`].

use std::collections::BTreeMap;
use std::env;
use std::ffi::{OsStr, OsString};
use std::fs::{self, File};
use std::io::{self, Read, Write};
use std::path::{Path, PathBuf};
use std::process::{Child, Command, ExitStatus, Stdio};
use std::thread::sleep;
use std::time::{Duration, Instant};

use kinhin_bootstrap::HostRemoval;
use kinhin_core::os::{Os, SystemOs};
use serde::{Deserialize, Serialize};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};

use super::folder::write_record;
use super::processes::{self, Record, identity};
use super::removal;

/// The only argument of kinhin's command when it is to be such a process: then it has to call [`supervise_host_runner`]
/// and nothing else.
pub const HOST_SUPERVISOR_ARGUMENT: &str = "__host-runner";

/// Starts the line that answers an order. Something else may write to the output too, such as a debugging tool.
const ANSWER: &str = "kinhin-host-runner: ";
const STARTED: &str = "started";
/// What the runner writes goes here.
pub(super) const LOG: &str = "daemon.log";

/// Between two looks at a runner that has just started.
const LOOK: Duration = Duration::from_millis(50);
/// How many of the last lines of a runner that failed at once are in the error.
const LAST_LINES: usize = 10;

/// What to run. Goes over standard input, because arguments have a length limit and every user can read them.
///
/// After an update kinhin's command can be newer than the kinhin that still runs. So a field may only be added when it can
/// be missing.
#[derive(Serialize, Deserialize)]
pub(super) struct Order {
    /// The folder of the runner, where it runs.
    pub(super) folder: PathBuf,
    pub(super) program: PathBuf,
    pub(super) arguments: Vec<String>,
    /// The variables it gets besides those of kinhin.
    pub(super) environment: BTreeMap<String, String>,
    /// What to do on the server once the runner has ended.
    pub(super) removal: Option<HostRemoval>,
    /// What the runner reads from its standard input.
    pub(super) input: Option<String>,
    /// How long the runner is watched before it counts as started. Without it, it does at once.
    pub(super) settle: Option<Duration>,
}

/// Starts the runner that `input` describes, says so on `output`, and returns when the runner and everything it started
/// have ended. Blocks. The process should end right after: on Windows that is what ends the rest.
pub fn supervise_host_runner(input: &mut dyn Read, output: &mut dyn Write) {
    let mut text = String::new();
    let order = input.read_to_string(&mut text);
    let order = order.and_then(|_| serde_json::from_str::<Order>(&text).map_err(io::Error::from));
    let runner = order.and_then(|order| {
        let runner = processes::enter().and_then(|()| start(&SystemOs, &order));
        runner.and_then(|mut runner| {
            let runs = settle(&mut runner, &order);
            runs.map(|runs| (runs.then_some(runner), order.removal))
        })
    });
    // Nobody listens any more when kinhin ended meanwhile. The runner stays: the next kinhin finds its record.
    let mut answer = |answer: &str| {
        let _ = writeln!(output, "{ANSWER}{answer}").and_then(|()| output.flush());
    };
    match runner {
        Ok((runner, removal)) => {
            answer(STARTED);
            runner.into_iter().for_each(processes::wait);
            // First: the fleet removes the instance once its runner is gone from the server, and with it what is left.
            removal.iter().for_each(removal::remove);
            // Nobody is left to hear of a process that cannot be ended.
            let _ = processes::leave();
        }
        Err(error) => {
            // The runner may run already, and must not when the answer says it does not.
            let _ = processes::leave();
            answer(&error.to_string().replace('\n', " "));
        }
    }
}

/// Starts the runner. The records are written first and last: whenever this process dies, one names what still runs.
fn start(os: &dyn Os, order: &Order) -> io::Result<Child> {
    identity(std::process::id()).and_then(|supervisor| {
        let mut record = Record {
            supervisor,
            runner: None,
        };
        write_record(os, &order.folder, &record)?;
        let log = File::create(order.folder.join(LOG));
        let (output, errors) = log.and_then(|output| output.try_clone().map(|errors| (output, errors)))?;
        let mut command = Command::new(&order.program);
        command.args(&order.arguments).envs(&order.environment);
        command.current_dir(&order.folder);
        let input = if order.input.is_some() {
            Stdio::piped()
        } else {
            Stdio::null()
        };
        let mut runner = command.stdin(input).stdout(output).stderr(errors).spawn()?;
        for (mut input, text) in runner.stdin.take().into_iter().zip(&order.input) {
            // It fails for a runner that ended already, which shows soon.
            let _ = input.write_all(text.as_bytes());
        }
        let written = identity(runner.id()).and_then(|identity| {
            record.runner = identity;
            write_record(os, &order.folder, &record)
        });
        written.map(|()| runner)
    })
}

/// Whether the runner, which has just started, still runs after the time that `order` gives it. One that has done its work
/// by then does not, and one that failed is an error with the end of its log.
fn settle(runner: &mut Child, order: &Order) -> io::Result<bool> {
    let Some(settle) = order.settle else {
        return Ok(true);
    };
    let until = Instant::now() + settle;
    while Instant::now() < until {
        match runner.try_wait() {
            Ok(Some(status)) if status.success() => return Ok(false),
            Ok(Some(status)) => return Err(failure(status, &order.folder)),
            _ => sleep(LOOK),
        }
    }
    Ok(true)
}

fn failure(status: ExitStatus, folder: &Path) -> io::Error {
    let log = fs::read(folder.join(LOG)).unwrap_or_default();
    let log = String::from_utf8_lossy(&log);
    let mut lines: Vec<_> = log.lines().rev().take(LAST_LINES).collect();
    lines.reverse();
    io::Error::other(format!("the runner ended at once ({status}): {}", lines.join(" ")))
}

/// Has a new process of `supervisor`, which is kinhin's own command, carry out `order`. Returns once the runner runs.
pub(super) async fn request(supervisor: &Path, order: &Order, limit: Duration) -> io::Result<()> {
    let mut command = tokio::process::Command::new(supervisor);
    command.arg(HOST_SUPERVISOR_ARGUMENT).current_dir(&order.folder);
    command
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null());
    for name in own_variables() {
        command.env_remove(name);
    }
    processes::start_apart(&mut command);
    let mut child = command.spawn()?;
    let answer = tokio::time::timeout(limit, converse(&mut child, order)).await;
    let answer = answer.unwrap_or_else(|_| Err(io::Error::from(io::ErrorKind::TimedOut)));
    if answer.is_err() {
        // After an answer it ends by itself. This fails for one that has ended.
        let _ = child.start_kill();
    }
    answer.and_then(|answer| (answer == STARTED).then_some(()).ok_or(io::Error::other(answer)))
}

/// The variables of this process that nothing it starts for long may have.
pub(crate) fn own_variables() -> impl Iterator<Item = OsString> {
    env::vars_os().map(|(name, _)| name).filter(|name| is_private(name))
}

/// Whether a variable is for kinhin alone. Jobs get the environment of kinhin, and its tokens can be in there.
fn is_private(name: &OsStr) -> bool {
    let name = name.to_string_lossy();
    name.starts_with("KINHIN_") || name == "CREDENTIALS_DIRECTORY"
}

/// Hands over the order and waits for the answer.
async fn converse(child: &mut tokio::process::Child, order: &Order) -> io::Result<String> {
    let order = serde_json::to_vec(order).unwrap_or_default();
    // Both are there: once.
    for (mut input, output) in child.stdin.take().into_iter().zip(child.stdout.take()) {
        // When this fails the answer is missing too. The end of the input ends the order.
        let _ = input.write_all(&order).await;
        drop(input);
        let mut lines = BufReader::new(output).lines();
        while let Some(line) = lines.next_line().await? {
            if let Some(answer) = line.strip_prefix(ANSWER) {
                return Ok(answer.to_owned());
            }
        }
    }
    Err(io::Error::other("the process that looks after the runner ended"))
}
