//! The Tart runtime over a scripted `tart`, `ssh`, `ps` and `lsof`: `FakeTart.swift` and the tests of `Runtimes/Tart*`. It is
//! the same fake as for Docker, with other verbs.

mod cache;
mod image;
mod lifecycle;
mod live;
mod network;
mod outside;
mod owner;
mod phases;
mod prune;
mod ssh;
mod start;
mod usage;

use std::collections::VecDeque;
use std::io::{self, Write};
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_domain::{HostOs, InstanceNaming, RepoRoute, Runtime, RuntimeError, ShellResult};
use kinhin_runtimes::{Launch, Launched, Launcher, Outcome, TartRuntime, TartServices, TartSettings};
use kinhin_testkit::runtime::conformance::{EXIT_SCRIPT, OUTPUT, OUTPUT_SCRIPT};
use serde_json::json;
use tokio_util::sync::CancellationToken;

use crate::fake::{Call, FakeDocker, State, failure, ok};
use crate::{Bench, id, make_executable, services};

const HOST_KEY: &str = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeGuestHostKey";
/// The key of kinhin for its VMs.
const PUBLIC_KEY: &str = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIExample kinhin-guest";
/// The image of every route here.
const IMAGE: &str = "tahoe-base";
const HELP: &str = "  --no-audio  Disable audio\n  --no-clipboard  Disable clipboard sharing\n";

/// How a `tart run` goes.
#[derive(Clone, Debug)]
enum Run {
    /// It does not start.
    Missing,
    /// It ends at once, and says this.
    Ends(bool, &'static str),
    /// The start is cancelled while it fails, and says this.
    Cancelled(CancellationToken, &'static str),
    /// It runs until [`Machines::end`].
    Goes,
}

/// What the runtime started.
#[derive(Clone, Debug, PartialEq, Eq)]
struct Started {
    arguments: Vec<String>,
    path: std::ffi::OsString,
    home: Option<PathBuf>,
}

/// Starts VMs that only the fake knows.
struct Machines {
    tart: Arc<FakeDocker>,
    plans: Mutex<VecDeque<Run>>,
    started: Mutex<Vec<Started>>,
    ended: Arc<Mutex<Option<Outcome>>>,
}

struct Machine(Arc<Mutex<Option<Outcome>>>);

impl Launched for Machine {
    fn outcome(&mut self) -> Option<Outcome> {
        self.0.lock().unwrap().clone()
    }
}

fn outcome(is_success: bool) -> Outcome {
    let how = if is_success { "exit status: 0" } else { "exit status: 1" };
    Outcome {
        is_success,
        how: how.to_owned(),
    }
}

impl Launcher for Machines {
    fn launch(&self, mut launch: Launch) -> io::Result<Box<dyn Launched>> {
        let name = launch.arguments.last().unwrap().clone();
        let (arguments, path, home) = (launch.arguments, launch.path, launch.home);
        self.started.lock().unwrap().push(Started { arguments, path, home });
        let mut plan = self.plans.lock().unwrap().pop_front().unwrap_or(Run::Goes);
        if let Run::Cancelled(cancel, said) = plan {
            cancel.cancel();
            plan = Run::Ends(false, said);
        }
        match plan {
            Run::Missing => Err(io::ErrorKind::NotFound.into()),
            Run::Ends(is_success, said) => {
                launch.errors.write_all(said.as_bytes()).unwrap();
                Ok(Box::new(Machine(Arc::new(Mutex::new(Some(outcome(is_success)))))))
            }
            Run::Goes | Run::Cancelled(..) => {
                self.tart.put_container(&name, true);
                Ok(Box::new(Machine(Arc::clone(&self.ended))))
            }
        }
    }
}

/// A Mac with a fake `tart` and Softnet, and the settings of its runtime.
struct Mac {
    bench: Bench,
    settings: TartSettings,
    machines: Arc<Machines>,
}

impl Mac {
    fn new() -> Self {
        let mut bench = Bench::new(HostOs::MacOs);
        let tart = Arc::new(FakeDocker::other(simulate));
        bench.docker = tart.clone();
        bench.services = services(tart.clone());
        bench.log = bench.services.log.clone();
        // Of this machine, only the folder of the test counts.
        bench.files.serve_below(bench.disk.path());
        let tools = bench.disk.path().join("tools");
        std::fs::create_dir(&tools).unwrap();
        make_executable(&tools.join(format!("softnet{}", std::env::consts::EXE_SUFFIX)));
        bench.host.path = Some(std::env::join_paths([bench.disk.path().join("early"), tools]).unwrap());
        let settings = TartSettings {
            binary: bench.settings.binary.clone(),
            ..TartSettings::new(bench.disk.path().join("kin hin/state"))
        };
        let machines = Machines {
            tart,
            plans: Mutex::default(),
            started: Mutex::default(),
            ended: Arc::default(),
        };
        Self {
            bench,
            settings,
            machines: Arc::new(machines),
        }
    }

    fn tool(&self) -> &FakeDocker {
        &self.bench.docker
    }

    fn runtime(&self) -> TartRuntime {
        TartRuntime::new(
            self.settings.clone(),
            InstanceNaming::default(),
            self.bench.host.clone(),
            TartServices {
                common: self.bench.services.clone(),
                launcher: self.machines.clone(),
            },
        )
    }

    fn plan(&self, runs: impl IntoIterator<Item = Run>) {
        self.machines.plans.lock().unwrap().extend(runs);
    }

    /// Lets a VM that runs die, and its `tart run` say this.
    fn crash(&self, name: &str, said: &str) {
        std::fs::write(self.state(&format!("tart-runs/{name}.log")), said).unwrap();
        self.tool().put_container(name, false);
        self.end(false);
    }

    /// Ends every `tart run`.
    fn end(&self, is_success: bool) {
        *self.machines.ended.lock().unwrap() = Some(outcome(is_success));
    }

    fn started(&self) -> Vec<Started> {
        self.machines.started.lock().unwrap().clone()
    }

    /// The commands of `tart` that ran, without the scripts.
    fn lines(&self) -> Vec<String> {
        let calls = self.tool().calls();
        let tart = calls.iter().filter(|call| call.program.ends_with("docker-cli"));
        tart.map(|call| {
            let words = call.arguments.iter().filter(|word| !word.contains('\n'));
            words.cloned().collect::<Vec<_>>().join(" ")
        })
        .collect()
    }

    fn state(&self, file: &str) -> PathBuf {
        self.settings.state.join(file)
    }

    fn pin(&self, name: &str) -> PathBuf {
        self.state("known-hosts").join(format!("{name}.known_hosts"))
    }
}

async fn provision(runtime: &TartRuntime, name: &str, route: &RepoRoute) -> Result<(), RuntimeError> {
    runtime.provision(&id(name), route, &CancellationToken::new()).await
}

async fn ready(runtime: &TartRuntime, name: &str) -> Result<Option<String>, RuntimeError> {
    let wait = Duration::from_mins(3);
    runtime.await_ready(&id(name), wait, &CancellationToken::new()).await
}

/// What the real commands do. A container of the fake is a VM here, and an image is a VM that is stopped.
fn simulate(state: &mut State, call: &Call) -> ShellResult {
    let words: Vec<_> = call.arguments.iter().map(String::as_str).collect();
    if call.program.ends_with("ssh") {
        return match call.input.as_deref() {
            Some(OUTPUT_SCRIPT) => ok(OUTPUT),
            Some(EXIT_SCRIPT) => ShellResult {
                exit_code: 3,
                ..ShellResult::default()
            },
            _ => ok(""),
        };
    }
    if call.program.ends_with("ssh-keygen") {
        return keygen(&words);
    }
    if call.program.ends_with("cp") {
        return copy(&words);
    }
    if call.program.ends_with("pgrep") {
        return failure("");
    }
    let missing = |name: &str| failure(&format!("the specified VM \"{name}\" does not exist"));
    match words.as_slice() {
        ["--version"] => ok("2.40.0\n"),
        ["run", "--help"] => ok(HELP),
        ["list", "--format", "json"] => {
            state.containers.entry(IMAGE.to_owned()).or_insert(false);
            let entry = |(name, runs): (&String, &bool)| {
                let running = if *runs { "running" } else { "stopped" };
                json!({"Name": name, "Source": "local", "State": running, "Disk": 50, "Size": 50, "SizeOnDisk": 20})
            };
            ok(&json!(state.containers.iter().map(entry).collect::<Vec<_>>()).to_string())
        }
        ["clone", _, name] | ["create", "--linux", name] => {
            state.containers.insert((*name).to_owned(), false);
            ok("")
        }
        ["set" | "prune" | "pull" | "run", ..] => ok(""),
        ["rename", from, to] if !state.containers.contains_key(*to) => match state.containers.remove(*from) {
            Some(runs) => {
                state.containers.insert((*to).to_owned(), runs);
                ok("")
            }
            None => missing(from),
        },
        ["ip", "--wait", "5", name] if state.containers.get(*name) == Some(&true) => ok("192.168.64.3\n"),
        ["stop", name] => match state.containers.get_mut(*name) {
            Some(runs) if *runs => {
                *runs = false;
                ok("")
            }
            Some(_) => failure(&format!("VM \"{name}\" is not running")),
            None => missing(name),
        },
        ["delete", name] => state.containers.remove(*name).map_or_else(|| missing(name), |_| ok("")),
        ["exec", _, "bash", "-c", script] if script.contains("ssh-keygen -A") => ok(&format!("{HOST_KEY} root@vm\n")),
        ["exec", _, "bash", "-c", script]
            if script.contains("authorized_keys") || script.contains("000-kinhin-hardening") =>
        {
            ok("")
        }
        _ => failure("Error: unknown"),
    }
}

/// `cp -R`, for a folder with files alone.
fn copy(words: &[&str]) -> ShellResult {
    let [.., from, to] = words else { return failure("usage") };
    std::fs::create_dir(to).unwrap();
    for entry in std::fs::read_dir(from).unwrap() {
        let entry = entry.unwrap();
        std::fs::copy(entry.path(), PathBuf::from(to).join(entry.file_name())).unwrap();
    }
    ok("")
}

/// A new pair of keys, or the public half of one.
fn keygen(words: &[&str]) -> ShellResult {
    if words.first() == Some(&"-y") {
        return ok(&format!("{PUBLIC_KEY}\n"));
    }
    let private = PathBuf::from(words.last().unwrap());
    std::fs::write(&private, "private").unwrap();
    std::fs::write(private.with_added_extension("pub"), format!("{PUBLIC_KEY}\n")).unwrap();
    ok("")
}
