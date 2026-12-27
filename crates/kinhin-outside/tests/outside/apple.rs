//! `AppleContainerStepEnvironmentTests` over a scripted `container`. The container itself, with its limits, its firewall and
//! its network, is tested where it is made, in `kinhin-runtimes`.

use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_core::os::SystemOs;
use kinhin_domain::{HostOs, InstanceNaming, LinuxPlatform, StepEnvironmentKind, StepSystem};
use kinhin_outside::Error;
use kinhin_outside::apple::AppleSteps;
use kinhin_outside::step::{StepEnvironment, StepGuest, StepMount};
use kinhin_runtimes::{AppleContainerRuntime, ApplePool, AppleSettings, Host, Services};
use kinhin_testkit::command::{FakeRunner, Reply};
use tempfile::TempDir;
use tokio_util::sync::CancellationToken;

use crate::docker::{Bytes, Printed, make_executable, mount};
use crate::{instance, log};

const LIMIT: Duration = Duration::from_secs(9);

struct Bench {
    _disk: TempDir,
    runner: Arc<FakeRunner>,
    scripts: Arc<Mutex<Vec<String>>>,
    steps: AppleSteps,
}

impl Bench {
    fn new(has_container: bool) -> Self {
        let disk = tempfile::tempdir().unwrap();
        // On Windows only a file with this end is a program.
        let program = disk.path().join("container.exe");
        if has_container {
            make_executable(&program);
        }
        let (log, redactor) = log();
        let runner = Arc::new(FakeRunner::new());
        // What the check of the firewall says from inside the container.
        runner.on("-c", [Reply::says("kinhin-firewall-holds\n")]);
        runner.on("property", [Reply::says(r#"{"vminit": {"image": "vminit:1"}}"#)]);
        let services = Services {
            runner: runner.clone(),
            redactor,
            log,
        };
        let host = Host {
            os: HostOs::MacOs,
            home: disk.path().to_path_buf(),
            path: None,
            temporary_directory: disk.path().to_path_buf(),
            files: Arc::new(SystemOs),
            interfaces: || Ok(Vec::new()),
        };
        let settings = AppleSettings {
            binary: Some(program),
            ..AppleSettings::new(ApplePool::new("img", LinuxPlatform::Arm64))
        };
        let runtime = AppleContainerRuntime::new(settings, InstanceNaming::default(), host, services);
        let scripts = Arc::default();
        let bytes = Box::new(Bytes(Arc::clone(&scripts)));
        Self {
            _disk: disk,
            runner,
            scripts,
            steps: AppleSteps::new(instance(), runtime, bytes, Duration::ZERO),
        }
    }

    async fn start(&self, mounts: &[StepMount]) -> Result<StepGuest, String> {
        let cancel = CancellationToken::new();
        let started = self.steps.start(mounts, &|_| Ok(()), &cancel).await;
        started.map_err(|error| error.to_string())
    }

    /// The arguments of the commands so far whose first one is `verb`.
    fn ran(&self, verb: &str) -> Vec<String> {
        let calls = self.runner.calls();
        let of_verb = calls.iter().filter(|words| words[1] == verb);
        of_verb.map(|words| words[1..].join(" ")).collect()
    }
}

#[tokio::test]
async fn a_step_runs_in_a_container_with_its_folders() {
    let bench = Bench::new(true);
    assert_eq!(bench.steps.kind(), StepEnvironmentKind::AppleContainer);
    // Its folders are there without a command.
    assert_eq!(bench.steps.mount_commands(StepSystem::Linux), "");
    bench.runner.on("-s", [Reply::says("Linux\n")]);
    let first = bench.start(&[mount("build", "/w x/build")]).await.unwrap();
    assert_eq!(
        (first.address.to_string().as_str(), first.system),
        ("192.0.2.1", StepSystem::Linux)
    );
    let run = bench.ran("run").concat();
    assert!(
        run.contains("--volume /w x/build:/Volumes/My Shared Files/build"),
        "{run}"
    );

    let (printed, cancel) = (Printed::default(), CancellationToken::new());
    let done = bench.steps.exec("make", Some(&printed), LIMIT, &cancel).await.unwrap();
    assert_eq!(done.exit_code, 3);
    assert_eq!(*printed.0.lock().unwrap(), b"\xFFpiece");
    assert_eq!(*bench.scripts.lock().unwrap(), ["make"]);
    let done = bench.steps.exec("uname", None, LIMIT, &cancel).await.unwrap();
    assert_eq!(done.stdout, "Linux\n");
    // Nobody else on this Mac can read what a step runs.
    let execs = bench.ran("exec");
    assert_eq!(execs.last().unwrap(), "exec -i kinhin-1-ab /bin/sh -s");
    assert!(!execs.concat().contains("uname"), "{execs:?}");

    bench.steps.destroy().await.unwrap();
    let words = bench.runner.calls().concat();
    assert!(words.contains(&"kinhin-1-ab".to_owned()));
    assert_eq!(bench.start(&[]).await.unwrap().address.to_string(), "192.0.2.2");
}

#[tokio::test]
async fn a_container_that_is_not_fit_starts_no_step() {
    let bench = Bench::new(true);
    // A colon ends a folder of the flag.
    for path in ["/w/a:b", "relative", "/w/a\nb"] {
        let refused = bench.start(&[mount("build", path)]).await.unwrap_err();
        let why = "kinhin refuses this: a container mount at '/Volumes/My Shared Files/build'";
        assert_eq!(refused, why);
    }
    let elsewhere = StepMount {
        guest_path: "/x:ro".to_owned(),
        ..mount("build", "/w")
    };
    let refused = bench.start(&[elsewhere]).await.unwrap_err();
    assert!(refused.ends_with("a container mount at '/x:ro'"), "{refused}");
    assert!(bench.runner.calls().is_empty());

    bench.runner.on(
        "-s",
        [
            Reply::says("Darwin\n"),
            Reply::fails(1, "no"),
            Reply::Missing,
            Reply::says("Linux\n"),
        ],
    );
    let why = "kinhin-1-ab keeps its runner outside the VM: the step's container is not Linux, or runs no command";
    for _ in 0..2 {
        assert_eq!(bench.start(&[]).await.unwrap_err(), why);
    }
    assert!(bench.start(&[]).await.unwrap_err().contains("os error 2"));
    let refuse = |system: StepSystem| Err(Error::Step(format!("no {system:?}")));
    let refused = bench.steps.start(&[], &refuse, &CancellationToken::new()).await;
    assert_eq!(refused.unwrap_err().to_string(), "no Linux");
}

#[tokio::test(start_paused = true)]
async fn an_image_that_is_being_replaced_is_waited_for() {
    let bench = Bench::new(true);
    let cancel = CancellationToken::new();
    let missing = || Reply::says("other\n");
    bench.runner.on(
        "--quiet",
        [missing(), missing(), Reply::says("other\nimg\n"), missing()],
    );
    bench.steps.prepare(&cancel).await.unwrap();
    let gone = bench.steps.prepare(&cancel).await.unwrap_err().to_string();
    assert!(
        gone.ends_with("there is no container image 'img': kinhin image prepare"),
        "{gone}"
    );
    cancel.cancel();
    let stopped = bench.steps.prepare(&cancel).await.unwrap_err();
    assert_eq!(stopped.to_string(), "cancelled");
}

#[tokio::test]
async fn without_the_command_nothing_runs() {
    let bench = Bench::new(false);
    let cancel = CancellationToken::new();
    bench.steps.prepare(&cancel).await.unwrap_err();
    bench.start(&[]).await.unwrap_err();
    let output = Printed::default();
    bench.steps.exec("x", None, LIMIT, &cancel).await.unwrap_err();
    bench.steps.exec("x", Some(&output), LIMIT, &cancel).await.unwrap_err();
    bench.steps.destroy().await.unwrap_err();

    let bench = Bench::new(true);
    cancel.cancel();
    let stopped = bench.steps.exec("x", Some(&output), LIMIT, &cancel).await;
    assert_eq!(stopped.unwrap_err().to_string(), "cancelled");
}
