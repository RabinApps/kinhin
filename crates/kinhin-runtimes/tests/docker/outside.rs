//! `DockerOutsideInstanceTests`: instances whose runner stays on this machine, over runners that live in memory.

use std::collections::BTreeMap;
use std::env::consts::EXE_SUFFIX;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{
    HostOs, InstanceId, InstanceState, IsolationMode, LinuxPlatform, RegistrationRequest, RepoRoute, Runtime,
    RuntimeError, Secret, ShellResult, StepEnvironmentKind,
};
use kinhin_runtimes::{
    ContainerSandbox, DockerRuntime, DockerSettings, HOST_GUEST_JOBS, OutsidePlan, OutsideRunning, OutsideSteps,
    ends_step,
};
use kinhin_testkit::forge::FakeForge;
use tokio_util::sync::CancellationToken;

use crate::fake::{failure, ok};
use crate::{Bench, id, route};

#[derive(Default)]
struct State {
    events: Vec<String>,
    plans: Vec<OutsidePlan>,
    /// The instances, and whether the runner of each runs.
    instances: BTreeMap<InstanceId, bool>,
    missing: Option<String>,
    is_unreadable: bool,
}

/// Runners outside that live in memory, for every runtime.
#[derive(Default)]
pub struct FakeOutside(Mutex<State>);

impl FakeOutside {
    pub fn plans(&self) -> Vec<OutsidePlan> {
        self.0.lock().unwrap().plans.clone()
    }

    /// Has [`missing_prerequisite`](OutsideRunning::missing_prerequisite) say this.
    pub fn lacks(&self, what: &str) {
        self.0.lock().unwrap().missing = Some(what.to_owned());
    }

    pub fn events(&self) -> Vec<String> {
        std::mem::take(&mut self.0.lock().unwrap().events)
    }

    fn note(&self, event: String) {
        self.0.lock().unwrap().events.push(event);
    }
}

#[async_trait]
impl OutsideRunning for FakeOutside {
    async fn missing_prerequisite(&self) -> Option<String> {
        self.0.lock().unwrap().missing.clone()
    }

    async fn prepare(&self, id: &InstanceId, plan: &OutsidePlan) -> Result<(), RuntimeError> {
        self.note(format!("prepare {id}"));
        let mut state = self.0.lock().unwrap();
        state.plans.push(plan.clone());
        state.instances.insert(id.clone(), false);
        Ok(())
    }

    async fn start(
        &self,
        id: &InstanceId,
        name: &str,
        bundle: &Secret<String>,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        if cancel.is_cancelled() {
            return Err(RuntimeError::Cancelled);
        }
        self.note(format!("start {id} {name} {}", bundle.expose()));
        self.0.lock().unwrap().instances.insert(id.clone(), true);
        Ok(())
    }

    async fn is_running(&self, id: &InstanceId) -> bool {
        self.0.lock().unwrap().instances.get(id) == Some(&true)
    }

    async fn stop(&self, id: &InstanceId) {
        self.note(format!("stop {id}"));
        self.0.lock().unwrap().instances.insert(id.clone(), false);
    }

    async fn existing(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        let state = self.0.lock().unwrap();
        if state.is_unreadable {
            return Err(RuntimeError::StreamUnsupported);
        }
        Ok(state.instances.keys().cloned().collect())
    }

    fn owns(&self, id: &InstanceId) -> bool {
        self.0.lock().unwrap().instances.contains_key(id)
    }

    async fn log(&self, id: &InstanceId, name: &str) -> Result<Option<Vec<u8>>, RuntimeError> {
        assert_eq!(id.as_str(), name);
        if self.0.lock().unwrap().is_unreadable {
            return Err(RuntimeError::StreamUnsupported);
        }
        let line = "[2026-12-24 10:00:00,000] Completing step with result Result{status=PASSED, error=None}.\nmore\n";
        Ok((!self.0.lock().unwrap().plans.is_empty()).then(|| line.as_bytes().to_vec()))
    }

    async fn remove_folder(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        self.note(format!("remove {id}"));
        self.0.lock().unwrap().instances.remove(id);
        Ok(())
    }
}

/// Runners outside for a runtime, whose pairing is served or not.
pub fn steps(is_served: bool) -> (OutsideSteps, Arc<FakeOutside>) {
    let runners = Arc::new(FakeOutside::default());
    let steps = OutsideSteps {
        runners: runners.clone(),
        is_served,
        disk_gb: Some(2),
        reserve_disk_gb: 20,
    };
    (steps, runners)
}

/// Docker with them.
fn outside(bench: &Bench, is_served: bool) -> (DockerRuntime, Arc<FakeOutside>) {
    let (steps, runners) = steps(is_served);
    (bench.runtime().with_outside(steps), runners)
}

/// What a runtime other than Docker does for an instance that keeps its runner outside, from its registration to its end.
/// `put_guest` makes the guest of a step, which has to be gone afterwards.
pub async fn lives_outside(runtime: &dyn Runtime, runners: &FakeOutside, put_guest: impl Fn()) {
    let (one, cancel) = (id("kinhin-1"), CancellationToken::new());
    runtime.provision(&one, &outside_route(), &cancel).await.unwrap();
    assert_eq!(runners.events(), ["prepare kinhin-1"]);
    assert_eq!(runtime.await_ready(&one, Duration::ZERO, &cancel).await.unwrap(), None);
    assert!(runtime.keeps_runner_outside(&one) && !runtime.keeps_runner_outside(&id("kinhin-2")));
    assert_eq!(runtime.state(&one).await.unwrap(), InstanceState::Stopped);

    let forge = FakeForge::gitea();
    let tokens = BTreeMap::from([("kinhin-1".to_owned(), Secret::new("a|b|secret".to_owned()))]);
    let (token, route) = (Secret::new(String::new()), outside_route());
    let request = RegistrationRequest {
        forge: &forge,
        token: &token,
        runner_tokens: &tokens,
        instance: &one,
        runner_count: 1,
        route: &route,
        labels: None,
    };
    let script = runtime.registration_script(request).await.unwrap();
    let exec = |script| runtime.exec_registration(&one, None, script, Duration::from_secs(5), &cancel);
    exec(script).await.unwrap();
    assert_eq!(runners.events(), ["start kinhin-1 kinhin-1 a|b|secret"]);
    assert_eq!(runtime.state(&one).await.unwrap(), InstanceState::Running);
    let states = runtime.states(&[one.clone(), id("kinhin-9")]).await.unwrap();
    let states: Vec<_> = states.into_values().collect();
    assert_eq!(states, [InstanceState::Running, InstanceState::Gone]);
    let said = exec(Secret::new(HOST_GUEST_JOBS.to_owned())).await.unwrap().stdout;
    assert!(said.contains("Completing step with result"), "{said}");
    let live = runtime.stream_exec(&one, None, "tail", Duration::ZERO, &cancel, &|_: &str| {});
    assert!(matches!(live.await, Err(RuntimeError::StreamUnsupported)));

    // It is listed once, with and without a step.
    assert_eq!(
        runtime.existing_instance_ids().await.unwrap(),
        std::slice::from_ref(&one)
    );
    put_guest();
    assert_eq!(
        runtime.existing_instance_ids().await.unwrap(),
        std::slice::from_ref(&one)
    );
    runtime.teardown(&one).await.unwrap();
    assert_eq!(runners.events(), ["stop kinhin-1", "remove kinhin-1"]);
    assert_eq!(runtime.existing_instance_ids().await.unwrap(), []);
}

pub fn outside_route() -> RepoRoute {
    RepoRoute {
        outside_runner: true,
        ..route(IsolationMode::Strict)
    }
}

async fn provision(runtime: &DockerRuntime) -> Result<(), RuntimeError> {
    let cancel = CancellationToken::new();
    runtime.provision(&id("kinhin-1"), &outside_route(), &cancel).await
}

async fn exec(runtime: &DockerRuntime, script: &str) -> Result<ShellResult, RuntimeError> {
    let (id, cancel) = (id("kinhin-1"), CancellationToken::new());
    let script = Secret::new(script.to_owned());
    let limit = Duration::from_secs(5);
    runtime.exec_registration(&id, None, script, limit, &cancel).await
}

#[tokio::test]
async fn an_instance_is_its_helper_and_not_its_container() {
    let mut bench = Bench::new(HostOs::Linux);
    bench.settings = DockerSettings {
        cpus: 3,
        memory_gb: 6,
        sandbox: Some(ContainerSandbox::GVisor),
        ..bench.settings
    };
    let gvisor = bench.disk.path().join(format!("runsc{EXE_SUFFIX}"));
    crate::make_executable(&gvisor);
    bench.host.path = Some(bench.disk.path().into());
    bench.docker.always("image inspect", ok("sha256:1"));
    let (runtime, runners) = outside(&bench, true);
    provision(&runtime).await.unwrap();
    assert_eq!(bench.docker.verbs(), ["image"], "no container before a step");
    let plan = OutsidePlan {
        environment: StepEnvironmentKind::Docker,
        image: "img".to_owned(),
        cpus: 3,
        memory_gb: 6,
        disk_gb: Some(2),
        reserve_disk_gb: 20,
        boot_timeout: Duration::from_secs(30),
        tool: bench.settings.binary.clone().unwrap(),
        tart_home: None,
        platform: Some(LinuxPlatform::Arm64.into()),
        sandbox: Some(ContainerSandbox::GVisor),
    };
    assert_eq!(runners.0.lock().unwrap().plans, [plan]);

    let one = id("kinhin-1");
    let cancel = CancellationToken::new();
    let ready = runtime.await_ready(&one, Duration::ZERO, &cancel).await.unwrap();
    assert_eq!(ready, None);
    assert!(runtime.keeps_runner_outside(&one) && !runtime.keeps_runner_outside(&id("kinhin-2")));
    assert_eq!(runtime.state(&one).await.unwrap(), InstanceState::Stopped);

    // The credential goes to the helper alone. A second registration ends the first helper.
    let forge = FakeForge::gitea();
    let bundle = Secret::new("a|b|secret".to_owned());
    let tokens = BTreeMap::from([("kinhin-1".to_owned(), bundle)]);
    let (token, route) = (Secret::new(String::new()), outside_route());
    let request = |tokens| RegistrationRequest {
        forge: &forge,
        token: &token,
        runner_tokens: tokens,
        instance: &one,
        runner_count: 1,
        route: &route,
        labels: None,
    };
    let script = runtime.registration_script(request(&tokens)).await.unwrap();
    let none = BTreeMap::new();
    let error = runtime.registration_script(request(&none)).await.unwrap_err();
    assert!(error.to_string().ends_with("it needs the credential of one runner"));
    let error = exec(&runtime, "uname").await.unwrap_err().to_string();
    assert!(error.ends_with("no script can run in it"), "{error}");
    runners.events();
    assert!(exec(&runtime, script.expose()).await.unwrap().succeeded());
    assert_eq!(runners.events(), ["start kinhin-1 kinhin-1 a|b|secret"]);
    assert!(exec(&runtime, script.expose()).await.unwrap().succeeded());
    assert_eq!(
        runners.events(),
        ["stop kinhin-1", "start kinhin-1 kinhin-1 a|b|secret"]
    );
    assert_eq!(runtime.state(&one).await.unwrap(), InstanceState::Running);
    let sink = |_: &str| {};
    let live = runtime.stream_exec(&one, None, "tail", Duration::ZERO, &cancel, &sink);
    assert_eq!(
        live.await.unwrap_err().to_string(),
        RuntimeError::StreamUnsupported.to_string()
    );

    // What the runner logged about its step, in the form of the script in a container.
    let said = exec(&runtime, HOST_GUEST_JOBS).await.unwrap().stdout;
    assert!(said.starts_with("+0000\n") && !said.contains("more"), "{said}");
    assert!(said.contains("Completing step with result"), "{said}");
}

#[tokio::test]
async fn an_instance_is_found_with_and_without_a_step() {
    let bench = Bench::new(HostOs::Linux);
    bench.docker.always("image inspect", ok("sha256:1"));
    let (runtime, runners) = outside(&bench, true);
    provision(&runtime).await.unwrap();
    bench.docker.put_container("kinhin-0", true);
    let listed = || runtime.existing_instance_ids();
    assert_eq!(listed().await.unwrap(), [id("kinhin-0"), id("kinhin-1")]);
    bench.docker.put_container("kinhin-1", true);
    assert_eq!(listed().await.unwrap(), [id("kinhin-0"), id("kinhin-1")]);
    runners.0.lock().unwrap().is_unreadable = true;
    listed().await.unwrap_err();

    // The helper, the container of its step, the folder. A removal that fails before the last one is repeated.
    runners.events();
    bench
        .docker
        .next("rm --force", [crate::fake::Answer::Result(failure("no daemon"))]);
    runtime.teardown(&id("kinhin-1")).await.unwrap_err();
    assert_eq!(runners.events(), ["stop kinhin-1"]);
    runtime.teardown(&id("kinhin-1")).await.unwrap();
    assert_eq!(runners.events(), ["stop kinhin-1", "remove kinhin-1"]);
    assert_eq!(bench.docker.containers(), ["kinhin-0"]);
    runtime.teardown(&id("kinhin-0")).await.unwrap();
    assert_eq!(runners.events(), Vec::<String>::new());
    assert_eq!(exec(&runtime, "true").await.unwrap().exit_code, 1, "a container again");
}

#[tokio::test]
async fn one_without_a_log_says_so() {
    let bench = Bench::new(HostOs::Linux);
    let (runtime, runners) = outside(&bench, false);
    runners.0.lock().unwrap().instances.insert(id("kinhin-1"), true);
    assert_eq!(exec(&runtime, HOST_GUEST_JOBS).await.unwrap().stdout, "+0000\n");
}

/// Neither a log that cannot be read nor a start that was called off counts as a success.
#[tokio::test]
async fn what_the_helper_cannot_do_is_an_error() {
    let bench = Bench::new(HostOs::Linux);
    let (runtime, runners) = outside(&bench, true);
    let one = id("kinhin-1");
    *runners.0.lock().unwrap() = State {
        instances: BTreeMap::from([(one.clone(), false)]),
        is_unreadable: true,
        ..State::default()
    };
    exec(&runtime, HOST_GUEST_JOBS).await.unwrap_err();
    let cancel = CancellationToken::new();
    cancel.cancel();
    let script = Secret::new("kinhin-1\nbundle\n".to_owned());
    let start = runtime.exec_registration(&one, None, script, Duration::from_secs(5), &cancel);
    assert!(matches!(start.await, Err(RuntimeError::Cancelled)));
    assert_eq!(runners.events(), [""; 0]);
}

#[tokio::test]
async fn nothing_starts_where_a_step_could_not_run() {
    let why = async |runtime: DockerRuntime| provision(&runtime).await.unwrap_err().to_string();
    let bench = Bench::new(HostOs::Linux);
    for runtime in [bench.runtime(), outside(&bench, false).0] {
        assert_eq!(
            why(runtime).await,
            "kinhin-1 keeps its runner outside the VM: kinhin runs strict Bitbucket steps in Docker containers only once \
             that has passed a live run against Bitbucket"
        );
    }
    for os in [HostOs::MacOs, HostOs::Windows] {
        let said = why(outside(&Bench::new(os), true).0).await;
        assert!(said.contains("only on a Linux host"), "{said}");
    }
    let (runtime, runners) = outside(&bench, true);
    runners.0.lock().unwrap().missing = Some("socat is not there".to_owned());
    assert!(why(runtime).await.ends_with("socat is not there"));
    bench.docker.always("image inspect", failure("no such image"));
    let said = why(outside(&bench, true).0).await;
    assert!(
        said.ends_with("there is no Docker image 'img': kinhin image prepare --docker"),
        "{said}"
    );
    assert_eq!(bench.docker.verbs(), ["image"]);

    let mut bench = Bench::new(HostOs::Linux);
    bench.settings.sandbox = Some(ContainerSandbox::GVisor);
    bench.host.path = None;
    let said = why(outside(&bench, true).0).await;
    // Unless this machine has it.
    assert!(said.contains("runsc") || said.contains("no Docker image"), "{said}");
    bench.settings.sandbox = None;
    bench.settings.binary = Some(bench.disk.path().join("missing"));
    assert!(why(outside(&bench, true).0).await.contains("Docker is not installed"));
    let mut bench = Bench::new(HostOs::Linux);
    bench.settings.binary = Some(bench.disk.path().join("docker-cli"));
    let (runtime, cancel) = (outside(&bench, true).0, CancellationToken::new());
    cancel.cancel();
    let stopped = runtime.provision(&id("kinhin-1"), &outside_route(), &cancel).await;
    stopped.unwrap_err();
}

#[test]
fn the_log_says_when_a_step_is_over() {
    const OVER: &str = "Finished executing step. StepId{accountUuid={1}, stepUuid={2}}";
    for (line, is_over) in [
        (format!("[2026-12-19 21:28:34,844] {OVER}"), true),
        (
            "[2026-12-19 21:28:34,663] Completing step with result Result{status=PASSED}.".to_owned(),
            false,
        ),
        // What a step prints.
        (format!("[2026-12-19 21:28:34,844][build] {OVER}"), false),
        (format!("[2026-12-19 21:28:34,844]{OVER}"), false),
        (format!("[2026-12-19 21:28:34,844 {OVER}"), false),
        (OVER.to_owned(), false),
        (String::new(), false),
    ] {
        assert_eq!(ends_step(&line), is_over, "{line}");
    }
}
