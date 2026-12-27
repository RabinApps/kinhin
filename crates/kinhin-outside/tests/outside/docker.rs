//! `DockerStepEnvironmentTests` over a scripted `docker`. The container itself, with its limits and its firewall, is
//! tested where it is made, in `kinhin-runtimes`.

use std::path::Path;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::command::Command;
use kinhin_core::os::SystemOs;
use kinhin_domain::{HostOs, InstanceNaming, LinuxPlatform, StepEnvironmentKind, StepSystem};
use kinhin_outside::Error;
use kinhin_outside::docker::{ByteRunner, DockerSteps};
use kinhin_outside::frame::Stream;
use kinhin_outside::step::{StepEnvironment, StepGuest, StepMount, StepOutput};
use kinhin_runtimes::{DockerRuntime, DockerSettings, Host, Services};
use kinhin_testkit::command::{FakeRunner, Reply};
use tempfile::TempDir;
use tokio_util::sync::CancellationToken;

use crate::{instance, log, logged};

/// Says one piece and ends with 3, or is cancelled.
pub(crate) struct Bytes(pub(crate) Arc<Mutex<Vec<String>>>);

#[async_trait]
impl ByteRunner for Bytes {
    async fn stream(
        &self,
        command: &Command,
        output: &dyn StepOutput,
        cancel: &CancellationToken,
    ) -> Result<i32, Error> {
        let script = String::from_utf8(command.input.as_ref().unwrap().expose().clone()).unwrap();
        self.0.lock().unwrap().push(script);
        if cancel.is_cancelled() {
            return Err(Error::Cancelled);
        }
        output.write(Stream::Stdout, b"\xFFpiece").await;
        Ok(3)
    }
}

#[derive(Default)]
pub(crate) struct Printed(pub(crate) Mutex<Vec<u8>>);

#[async_trait]
impl StepOutput for Printed {
    async fn write(&self, _stream: Stream, data: &[u8]) {
        self.0.lock().unwrap().extend(data);
    }
}

struct Bench {
    _disk: TempDir,
    runner: Arc<FakeRunner>,
    scripts: Arc<Mutex<Vec<String>>>,
    log: kinhin_core::log::Log,
    steps: DockerSteps,
}

impl Bench {
    fn new(has_docker: bool) -> Self {
        let disk = tempfile::tempdir().unwrap();
        // On Windows only a file with this end is a program.
        let program = disk.path().join("docker.exe");
        if has_docker {
            make_executable(&program);
        }
        let (log, redactor) = log();
        let runner = Arc::new(FakeRunner::new());
        // What the check of the firewall says from inside the container.
        runner.on("-c", [Reply::says("kinhin-firewall-holds\n")]);
        let services = Services {
            runner: runner.clone(),
            redactor,
            log: log.clone(),
        };
        let host = Host {
            // The rules for a container are those of a Linux host, whatever runs the test.
            os: HostOs::Linux,
            home: disk.path().to_path_buf(),
            path: None,
            temporary_directory: disk.path().to_path_buf(),
            files: Arc::new(SystemOs),
            interfaces: || Ok(Vec::new()),
        };
        let settings = DockerSettings {
            binary: Some(program),
            ..DockerSettings::new("img", LinuxPlatform::Amd64)
        };
        let runtime = DockerRuntime::new(settings, InstanceNaming::default(), host, services.clone());
        let scripts = Arc::default();
        let bytes = Box::new(Bytes(Arc::clone(&scripts)));
        let steps = DockerSteps::new(instance(), runtime, services, bytes, Duration::ZERO, (1001, 1002));
        Self {
            _disk: disk,
            runner,
            scripts,
            log,
            steps,
        }
    }

    async fn start(&self, mounts: &[StepMount]) -> Result<StepGuest, String> {
        let cancel = CancellationToken::new();
        let started = self.steps.start(mounts, &|_| Ok(()), &cancel).await;
        started.map_err(|error| error.to_string())
    }

    /// The arguments of the commands so far that have `word`.
    fn ran(&self, word: &str) -> Vec<String> {
        let calls = self.runner.calls();
        let with_word = calls.iter().filter(|words| words.iter().any(|other| other == word));
        with_word.map(|words| words[1..].join(" ")).collect()
    }
}

#[cfg(unix)]
pub(crate) fn make_executable(path: &Path) {
    use std::os::unix::fs::PermissionsExt as _;
    std::fs::write(path, "").unwrap();
    std::fs::set_permissions(path, std::fs::Permissions::from_mode(0o755)).unwrap();
}

#[cfg(windows)]
pub(crate) fn make_executable(path: &Path) {
    std::fs::write(path, "").unwrap();
}

pub(crate) fn mount(name: &str, host_path: &str) -> StepMount {
    StepMount {
        name: name.to_owned(),
        host_path: host_path.to_owned(),
        guest_path: format!("/Volumes/My Shared Files/{name}"),
    }
}

const CHOWN: &str = "chown -R -h 1001:1002 -- /Volumes/My Shared Files/build";

#[tokio::test]
async fn a_step_runs_in_a_container_and_its_files_come_back() {
    let bench = Bench::new(true);
    assert_eq!(bench.steps.kind(), StepEnvironmentKind::Docker);
    // By an argument that only this command has.
    bench.runner.on("-s", [Reply::says("Linux\n")]);
    let first = bench.start(&[mount("build", "/w/build")]).await.unwrap();
    assert_eq!(
        (first.address.to_string().as_str(), first.system),
        ("192.0.2.1", StepSystem::Linux)
    );
    let started = bench.ran("--detach");
    let flag = "--mount type=bind,source=/w/build,target=/Volumes/My Shared Files/build --rm img";
    assert!(started[0].contains(flag), "{started:?}");

    let (printed, cancel) = (Printed::default(), CancellationToken::new());
    let done = bench
        .steps
        .exec("make", Some(&printed), Duration::from_secs(9), &cancel)
        .await
        .unwrap();
    assert_eq!(done.exit_code, 3);
    assert_eq!(*printed.0.lock().unwrap(), b"\xFFpiece");
    assert_eq!(*bench.scripts.lock().unwrap(), ["make"]);
    // Nobody else on this machine can read what a step runs.
    assert!(bench.ran("make").is_empty());
    let done = bench
        .steps
        .exec("uname", None, Duration::from_secs(9), &cancel)
        .await
        .unwrap();
    assert_eq!(done.stdout, "Linux\n");
    let back = format!("exec --user 0 kinhin-1-ab {CHOWN}");
    assert_eq!(bench.ran("chown"), [back.clone(), back]);

    bench.steps.destroy().await.unwrap();
    let janitor = format!(
        "run --rm --pull never --network none --cap-drop ALL --cap-add CHOWN --cap-add DAC_OVERRIDE --cap-add FOWNER \
         --security-opt no-new-privileges --user 0:0 --mount type=bind,source=/w/build,target=/Volumes/My Shared \
         Files/build img {CHOWN}"
    );
    let calls = bench.runner.calls();
    let last: Vec<_> = calls[calls.len() - 3..]
        .iter()
        .map(|words| words[1..].join(" "))
        .collect();
    assert_eq!(last, ["kill kinhin-1-ab", janitor.as_str(), "rm --force kinhin-1-ab"]);
    // Nothing is held any more, so nothing is handed back.
    bench.steps.destroy().await.unwrap();
    assert_eq!(bench.runner.calls().len(), calls.len() + 1);
    let second = bench.start(&[]).await.unwrap();
    assert_eq!(second.address.to_string(), "192.0.2.2");
    bench
        .steps
        .exec("uname", None, Duration::from_secs(9), &cancel)
        .await
        .unwrap();
    assert_eq!(bench.ran("chown").len(), 3);
}

#[tokio::test]
async fn a_container_that_is_not_fit_starts_no_step() {
    let bench = Bench::new(true);
    for path in ["/w/a,readonly", "/w/a\"b", "/w/it's", "relative"] {
        let refused = bench.start(&[mount("build", path)]).await.unwrap_err();
        assert_eq!(refused, "kinhin refuses this: a container mount for 'build'");
    }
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
    let refused = bench
        .steps
        .start(&[], &refuse, &CancellationToken::new())
        .await
        .unwrap_err();
    assert_eq!(refused.to_string(), "no Linux");
    bench.runner.on("--detach", [Reply::fails(1, "in use")]);
    bench.start(&[]).await.unwrap_err();
}

#[tokio::test(start_paused = true)]
async fn an_image_that_is_being_replaced_is_waited_for() {
    let bench = Bench::new(true);
    let cancel = CancellationToken::new();
    let missing = || Reply::fails(1, "No such image");
    bench
        .runner
        .on("inspect", [missing(), missing(), Reply::says("sha256:1"), missing()]);
    bench.steps.prepare(&cancel).await.unwrap();
    assert_eq!(bench.ran("inspect").len(), 3);
    let gone = bench.steps.prepare(&cancel).await.unwrap_err().to_string();
    assert!(
        gone.ends_with("there is no Docker image 'img': kinhin image prepare --docker"),
        "{gone}"
    );
}

#[tokio::test]
async fn files_that_cannot_be_handed_back_are_said() {
    let bench = Bench::new(true);
    let cancel = CancellationToken::new();
    bench.runner.on("-s", [Reply::says("Linux\n")]);
    bench.start(&[mount("build", "/w/build")]).await.unwrap();
    bench.runner.on(
        "chown",
        [
            Reply::fails(1, "disk full"),
            Reply::fails(1, "Error: No such container: kinhin-1-ab"),
            Reply::Missing,
            Reply::fails(1, "no space"),
            Reply::Missing,
            Reply::says(""),
        ],
    );
    let run = || bench.steps.exec("x", None, Duration::from_secs(9), &cancel);
    run().await.unwrap();
    assert_eq!(
        logged(&bench.log),
        ["handing the step's files to this host's user failed: disk full"]
    );
    let gone = run().await.unwrap_err().to_string();
    assert!(
        gone.contains("the step's container is gone, its files still root's: "),
        "{gone}"
    );
    run().await.unwrap_err();

    // The container goes all the same, and the files are handed back the next time.
    bench.runner.on(
        "kill",
        [
            Reply::fails(1, "is not running"),
            Reply::Missing,
            Reply::fails(1, "hangs"),
            Reply::says(""),
        ],
    );
    let failed = bench.steps.destroy().await.unwrap_err().to_string();
    assert!(
        failed.contains("handing kinhin-1-ab's step files to this host's user"),
        "{failed}"
    );
    assert_eq!(bench.ran("rm"), ["rm --force kinhin-1-ab"]);
    bench.steps.destroy().await.unwrap_err();
    bench.steps.destroy().await.unwrap_err();
    assert_eq!(
        logged(&bench.log).last().unwrap(),
        "stopping the step's container failed: hangs"
    );
    bench.steps.destroy().await.unwrap();
    bench.runner.on("rm", [Reply::fails(1, "daemon is down")]);
    bench.steps.destroy().await.unwrap_err();
}

#[tokio::test]
async fn without_docker_nothing_runs() {
    let bench = Bench::new(false);
    let cancel = CancellationToken::new();
    bench.steps.prepare(&cancel).await.unwrap_err();
    bench.start(&[]).await.unwrap_err();
    let output = Printed::default();
    let exec = |output| bench.steps.exec("x", output, Duration::ZERO, &cancel);
    exec(None).await.unwrap_err();
    exec(Some(&output)).await.unwrap_err();

    let bench = Bench::new(true);
    cancel.cancel();
    let stopped = bench.steps.exec("x", Some(&output), Duration::ZERO, &cancel).await;
    assert_eq!(stopped.unwrap_err().to_string(), "cancelled");
}
