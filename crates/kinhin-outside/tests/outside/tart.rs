//! `TartStepEnvironmentTests` over a scripted `tart` and `ssh`. The VM itself, with its network and its host key, is tested
//! where it is made, in `kinhin-runtimes`.

use std::io;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_core::os::SystemOs;
use kinhin_domain::{HostOs, InstanceNaming, ShellResult, StepEnvironmentKind, StepSystem};
use kinhin_outside::Error;
use kinhin_outside::step::{StepEnvironment, StepGuest, StepMount};
use kinhin_outside::tart::TartSteps;
use kinhin_runtimes::{Host, Launch, Launched, Launcher, Outcome, Services, TartRuntime, TartServices, TartSettings};
use tempfile::TempDir;
use tokio_util::sync::CancellationToken;

use crate::docker::{Bytes, Printed, make_executable, mount};
use crate::{instance, log};

const LIMIT: Duration = Duration::from_secs(9);
const HOST_KEY: &str = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeGuestHostKey";

struct State {
    /// The VMs that there are, and whether they run.
    vms: Vec<(String, bool)>,
    calls: Vec<String>,
    /// How often SSH does not answer yet.
    refused: u32,
    /// Whether there is no SSH.
    is_mute: bool,
    /// What `uname` says.
    uname: &'static str,
    address: &'static str,
    /// How often the image is still away.
    away: u32,
}

/// `tart`, `ssh` and `ssh-keygen`, and starts the VMs.
struct Mac(Mutex<State>);

impl Mac {
    fn tart(state: &mut State, words: &[&str]) -> ShellResult {
        let says = |stdout: String| ShellResult {
            stdout,
            ..ShellResult::default()
        };
        match words {
            ["list", ..] => {
                let mut all = state.vms.clone();
                if state.away == 0 {
                    all.push(("img".to_owned(), false));
                }
                state.away = state.away.saturating_sub(1);
                let entries = all.iter().map(|(name, runs)| {
                    let state = if *runs { "running" } else { "stopped" };
                    serde_json::json!({
                        "Name": name, "Source": "local", "State": state, "Disk": 50, "Size": 50, "SizeOnDisk": 20
                    })
                });
                says(serde_json::Value::Array(entries.collect()).to_string())
            }
            ["clone", _, name] => {
                state.vms.push(((*name).to_owned(), false));
                says(String::new())
            }
            ["delete", name] => {
                state.vms.retain(|(vm, _)| vm != name);
                says(String::new())
            }
            ["ip", ..] => says(format!("{}\n", state.address)),
            ["run", "--help"] => says("  --no-audio  Disable audio\n".to_owned()),
            ["exec", ..] => says(format!("{HOST_KEY}\n")),
            _ => says(String::new()),
        }
    }
}

#[async_trait]
impl CommandRunner for Mac {
    async fn stream(
        &self,
        command: &Command,
        _cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let mut state = self.0.lock().unwrap();
        let words: Vec<_> = command.arguments.iter().map(String::as_str).collect();
        let program = command.program.file_name().unwrap().to_str().unwrap();
        state.calls.push(format!("{program} {}", words.join(" ")));
        if state.is_mute && program == "ssh" {
            return Err(CommandError::Cancelled);
        }
        let result = match program {
            "ssh" if state.refused > 0 => {
                state.refused -= 1;
                ShellResult {
                    exit_code: 255,
                    stderr: " Connection refused \n".to_owned(),
                    ..ShellResult::default()
                }
            }
            "ssh" => ShellResult {
                stdout: state.uname.to_owned(),
                ..ShellResult::default()
            },
            "ssh-keygen" => {
                let file = words.iter().position(|word| *word == "-f").map(|at| words[at + 1]);
                let file = file.unwrap();
                std::fs::write(file, "key").unwrap();
                std::fs::write(format!("{file}.pub"), "ssh-ed25519 AAAA kinhin-guest\n").unwrap();
                ShellResult::default()
            }
            _ => Self::tart(&mut state, &words),
        };
        on_stdout(&result.stdout);
        Ok(result)
    }
}

struct Running;

impl Launched for Running {
    fn outcome(&mut self) -> Option<Outcome> {
        None
    }
}

struct Starts(Arc<Mac>);

impl Launcher for Starts {
    fn launch(&self, launch: Launch) -> io::Result<Box<dyn Launched>> {
        let mut state = self.0.0.lock().unwrap();
        state.calls.push(format!("start {}", launch.arguments.join(" ")));
        for vm in &mut state.vms {
            vm.1 = true;
        }
        Ok(Box::new(Running))
    }
}

struct Bench {
    disk: TempDir,
    mac: Arc<Mac>,
    scripts: Arc<Mutex<Vec<String>>>,
    steps: TartSteps,
}

impl Bench {
    fn new() -> Self {
        Self::of("img", true)
    }

    fn of(image: &str, has_tart: bool) -> Self {
        let disk = tempfile::tempdir().unwrap();
        // On Windows only a file with this end is a program.
        let (program, tools) = (disk.path().join("tart.exe"), disk.path().join("tools"));
        std::fs::create_dir(&tools).unwrap();
        make_executable(&tools.join(format!("softnet{}", std::env::consts::EXE_SUFFIX)));
        if has_tart {
            make_executable(&program);
        }
        let (log, redactor) = log();
        let mac = Arc::new(Mac(Mutex::new(State {
            vms: Vec::new(),
            calls: Vec::new(),
            refused: 0,
            is_mute: false,
            uname: "Darwin\n",
            address: "192.168.64.3",
            away: 0,
        })));
        let services = TartServices {
            common: Services {
                runner: mac.clone(),
                redactor,
                log,
            },
            launcher: Arc::new(Starts(mac.clone())),
        };
        let host = Host {
            os: HostOs::MacOs,
            home: disk.path().to_path_buf(),
            path: Some(tools.into()),
            temporary_directory: disk.path().to_path_buf(),
            files: Arc::new(SystemOs),
            interfaces: || Ok(Vec::new()),
        };
        let settings = TartSettings {
            binary: Some(program),
            ..TartSettings::new(disk.path().join("tart-state"))
        };
        let runtime = TartRuntime::new(settings, InstanceNaming::default(), host, services);
        let scripts = Arc::default();
        let bytes = Box::new(Bytes(Arc::clone(&scripts)));
        Self {
            disk,
            mac,
            scripts,
            steps: TartSteps::new(instance(), runtime, image.to_owned(), bytes, Duration::from_mins(1)),
        }
    }

    fn change(&self, change: impl FnOnce(&mut State)) {
        change(&mut self.mac.0.lock().unwrap());
    }

    async fn start(&self, mounts: &[StepMount]) -> Result<StepGuest, String> {
        let cancel = CancellationToken::new();
        self.steps.prepare(&cancel).await.unwrap();
        let started = self.steps.start(mounts, &|_| Ok(()), &cancel).await;
        started.map_err(|error| error.to_string())
    }

    /// The commands so far that start so.
    fn ran(&self, start: &str) -> Vec<String> {
        let state = self.mac.0.lock().unwrap();
        let calls = state.calls.iter().filter(|call| call.starts_with(start));
        calls.cloned().collect()
    }
}

#[tokio::test(start_paused = true)]
async fn a_step_runs_in_a_vm_with_its_folders() {
    let bench = Bench::new();
    assert_eq!(bench.steps.kind(), StepEnvironmentKind::TartVm);
    // Its address is known before SSH answers.
    bench.change(|state| state.refused = 3);
    let guest = bench.start(&[mount("build", "/w x/build")]).await.unwrap();
    assert_eq!(
        (guest.address.to_string().as_str(), guest.system),
        ("192.168.64.3", StepSystem::MacOs)
    );
    assert_eq!(bench.ran("ssh ").len(), 4);
    let started = bench.ran("start").concat();
    assert!(started.ends_with("--dir build:/w x/build kinhin-1-ab"), "{started}");
    assert!(started.contains("--net-softnet"), "{started}");

    let (printed, cancel) = (Printed::default(), CancellationToken::new());
    let done = bench.steps.exec("make", Some(&printed), LIMIT, &cancel).await.unwrap();
    assert_eq!(done.exit_code, 3);
    assert_eq!(*printed.0.lock().unwrap(), b"\xFFpiece");
    assert_eq!(*bench.scripts.lock().unwrap(), ["make"]);
    let done = bench.steps.exec("uname", None, LIMIT, &cancel).await.unwrap();
    assert_eq!(done.stdout, "Darwin\n");
    // Nobody else on this Mac can read what a step runs.
    assert!(!bench.ran("ssh ").concat().contains("uname"));

    // Nobody else is taken for it.
    std::fs::remove_dir_all(bench.disk.path().join("tart-state")).unwrap();
    bench.steps.exec("x", None, LIMIT, &cancel).await.unwrap_err();

    bench.steps.destroy().await.unwrap();
    assert!(bench.mac.0.lock().unwrap().vms.is_empty());
    let gone = bench
        .steps
        .exec("x", None, LIMIT, &cancel)
        .await
        .unwrap_err()
        .to_string();
    assert!(gone.ends_with("the step's VM does not run"), "{gone}");
}

#[tokio::test(start_paused = true)]
async fn the_image_decides_what_the_guest_is() {
    for (uname, system) in [
        ("Linux\n", StepSystem::Linux),
        ("Darwin\n", StepSystem::MacOs),
        ("Haiku\n", StepSystem::MacOs),
    ] {
        let bench = Bench::new();
        bench.change(|state| state.uname = uname);
        assert_eq!(bench.start(&[]).await.unwrap().system, system);
        let mounts = bench.steps.mount_commands(system);
        // macOS does it by itself.
        assert_eq!(mounts.contains("mount -t virtiofs"), system == StepSystem::Linux);
    }
    let bench = Bench::new();
    let cancel = CancellationToken::new();
    bench.steps.prepare(&cancel).await.unwrap();
    let refuse = |system: StepSystem| Err(Error::Step(format!("no {system:?}")));
    let refused = bench.steps.start(&[], &refuse, &cancel).await.unwrap_err();
    assert_eq!(refused.to_string(), "no MacOs");
}

#[tokio::test(start_paused = true)]
async fn a_vm_that_is_not_fit_starts_no_step() {
    let bench = Bench::new();
    let elsewhere = StepMount {
        guest_path: "/elsewhere".to_owned(),
        ..mount("build", "/w")
    };
    let refused = bench.start(&[elsewhere]).await.unwrap_err();
    assert_eq!(refused, "kinhin refuses this: a Tart share at '/elsewhere'");
    assert!(bench.ran("start").is_empty());

    let bench = Bench::new();
    bench.change(|state| state.refused = u32::MAX);
    let silent = bench.start(&[]).await.unwrap_err();
    assert!(
        silent.ends_with("the step's VM does not answer over SSH: Connection refused"),
        "{silent}"
    );
    let bench = Bench::new();
    bench.change(|state| state.is_mute = true);
    assert_eq!(bench.start(&[]).await.unwrap_err(), "cancelled");
    // It never gets one that the runner could ask for.
    let bench = Bench::new();
    bench.change(|state| state.address = "fe80::1");
    let nowhere = bench.start(&[]).await.unwrap_err();
    assert!(nowhere.contains("could not resolve IP address"), "{nowhere}");

    // Whoever does not wait any more.
    let bench = Bench::new();
    let cancel = CancellationToken::new();
    bench.steps.prepare(&cancel).await.unwrap();
    bench.change(|state| state.refused = u32::MAX);
    let (started, ()) = tokio::join!(bench.steps.start(&[], &|_| Ok(()), &cancel), async {
        while bench.ran("ssh ").is_empty() {
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
        cancel.cancel();
    });
    assert_eq!(started.unwrap_err().to_string(), "cancelled");
}

#[tokio::test(start_paused = true)]
async fn an_image_that_is_being_replaced_is_waited_for() {
    let bench = Bench::new();
    let cancel = CancellationToken::new();
    bench.change(|state| state.away = 2);
    bench.steps.prepare(&cancel).await.unwrap();
    assert_eq!(bench.ran("tart.exe clone").len(), 1);
    bench.change(|state| state.away = u32::MAX);
    let gone = bench.steps.prepare(&cancel).await.unwrap_err().to_string();
    assert!(
        gone.ends_with("there is no image 'img': kinhin image prepare"),
        "{gone}"
    );
    cancel.cancel();
    let stopped = bench.steps.prepare(&cancel).await.unwrap_err();
    assert_eq!(stopped.to_string(), "cancelled");
    // The clone gets this one, and looks nowhere else.
    let bench = Bench::of("ghcr.io/acme/base:1", true);
    bench.change(|state| state.away = u32::MAX);
    bench.steps.prepare(&CancellationToken::new()).await.unwrap();
}

#[tokio::test]
async fn without_tart_nothing_runs() {
    let bench = Bench::of("img", false);
    let cancel = CancellationToken::new();
    bench.steps.prepare(&cancel).await.unwrap_err();
    bench.steps.start(&[], &|_| Ok(()), &cancel).await.unwrap_err();
    bench.steps.destroy().await.unwrap_err();
}
