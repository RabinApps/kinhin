//! Hyper-V VMs, over a scripted PowerShell. `powershell.rs` runs the scripts themselves with stand-ins for the commands of
//! Hyper-V, and `live.rs` makes real VMs.

mod live;
#[cfg(windows)]
mod powershell;

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use base64::Engine as _;
use base64::prelude::BASE64_STANDARD;
use kinhin_domain::{
    CacheAccess, HostOs, InstanceId, InstanceNaming, InstanceState, IsolationMode, RegistrationRequest, RepoRoute,
    Runtime, RuntimeError, RuntimeHealth, RuntimeId, Secret, ShellResult,
};
use kinhin_runtimes::{Error, GuestAccount, HYPERV_NOT_STRICT, HyperVMachines, HyperVSettings};
use kinhin_testkit::runtime::conformance::{
    EXIT_SCRIPT, OUTPUT, OUTPUT_SCRIPT, Subject, check_lifecycle, check_unreachable,
};
use serde_json::{Value, json};
use tokio_util::sync::CancellationToken;

use crate::fake::{Answer, Call, FakeDocker, State, failure, ok};
use crate::{Bench, id, provider, route, services};

const PASSWORD: &str = "it's $ecret";

/// The script and the request that a command got.
fn read(call: &Call) -> (String, Value) {
    let input = call.input.as_deref().unwrap();
    let decode = |line: &str| String::from_utf8(BASE64_STANDARD.decode(line).unwrap()).unwrap();
    let (script, request) = input.trim_end().split_once('\n').unwrap();
    (decode(script), serde_json::from_str(&decode(request)).unwrap())
}

/// Which of the scripts it is, by a command that only it has.
fn verb(script: &str) -> &'static str {
    let verbs = [
        ("Get-VMSwitch", "health"),
        ("Get-ChildItem", "list"),
        ("New-VHD", "provision"),
        ("Invoke-Command", "run"),
        ("Remove-VM", "remove"),
    ];
    let of_script = |(command, _): &&(&str, _)| script.contains(&format!("{command} -"));
    let found = verbs
        .iter()
        .filter(|(command, _)| *command != "Get-VMSwitch")
        .find(of_script);
    found.map_or("health", |(_, verb)| verb)
}

fn answer(answer: &Value) -> ShellResult {
    ok(&BASE64_STANDARD.encode(answer.to_string()))
}

/// What the scripts do, on VMs in memory.
fn simulate(state: &mut State, call: &Call) -> ShellResult {
    let (script, request) = read(call);
    let name = request["name"].as_str().unwrap_or_default().to_owned();
    match verb(&script) {
        "health" => answer(&json!("none")),
        "list" => {
            let machines: Vec<_> = state
                .containers
                .iter()
                .map(|(name, runs)| json!({ "name": name, "state": if *runs { "Running" } else { "Off" } }))
                .collect();
            answer(&json!({ "machines": machines, "folders": [] }))
        }
        "provision" => {
            state.containers.insert(name, true);
            ok("")
        }
        "run" => {
            if state.containers.get(&name) != Some(&true) {
                return failure(&format!("there is no VM {name}"));
            }
            let script = BASE64_STANDARD.decode(request["script"].as_str().unwrap()).unwrap();
            let (exit_code, stdout) = match &*String::from_utf8(script).unwrap() {
                OUTPUT_SCRIPT => (0, OUTPUT),
                EXIT_SCRIPT => (3, ""),
                _ => (0, ""),
            };
            answer(&json!({ "exit_code": exit_code, "stdout": stdout, "stderr": "" }))
        }
        _ => {
            state.containers.remove(&name);
            ok("")
        }
    }
}

/// A PC with a fake PowerShell, and the settings of its VMs.
struct Pc {
    bench: Bench,
    settings: HyperVSettings,
}

impl Pc {
    fn new() -> Self {
        let mut bench = Bench::new(HostOs::Windows);
        bench.docker = Arc::new(FakeDocker::other(simulate));
        bench.services = services(bench.docker.clone());
        bench.log = bench.services.log.clone();
        let guest = GuestAccount {
            user: "kinhin".to_owned(),
            password: Secret::new(PASSWORD.to_owned()),
        };
        let mut settings = HyperVSettings::new(PathBuf::from("base disk.vhdx"), PathBuf::from("machines"), guest);
        settings.powershell.clone_from(&bench.settings.binary);
        Self { bench, settings }
    }

    /// One whose next listings say this.
    fn listing(listing: &Value) -> Self {
        let pc = Self::new();
        // Every command has the same arguments, so the first one gets it.
        pc.bench.docker.next("-Command", [Answer::Result(answer(listing))]);
        pc
    }

    fn machines(&self) -> HyperVMachines {
        let (host, services) = (self.bench.host.clone(), self.bench.services.clone());
        HyperVMachines::new(self.settings.clone(), InstanceNaming::default(), host, services)
    }

    /// The scripts that ran, each with its request.
    fn requests(&self) -> Vec<(&'static str, Value)> {
        let calls = self.bench.docker.calls();
        let read = calls.iter().map(read);
        read.map(|(script, request)| (verb(&script), request)).collect()
    }

    fn verbs(&self) -> Vec<&'static str> {
        self.requests().iter().map(|(verb, _)| *verb).collect()
    }
}

/// The machines as the runtime that they become, for the shared suite.
struct AsRuntime(HyperVMachines);

#[async_trait]
impl Runtime for AsRuntime {
    /// They have none of their own yet, and the suite does not ask.
    fn id(&self) -> RuntimeId {
        panic!("Hyper-V has no id yet")
    }

    async fn health(&self) -> RuntimeHealth {
        self.0.health().await
    }

    async fn provision(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.0.provision(id, route, cancel).await
    }

    async fn await_ready(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        self.0.await_ready(id, timeout, cancel).await
    }

    async fn exec_registration(
        &self,
        id: &InstanceId,
        _ip: Option<&str>,
        script: Secret<String>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        self.0.exec_registration(id, script, timeout, cancel).await
    }

    async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        self.0.existing_instance_ids().await
    }

    async fn state(&self, id: &InstanceId) -> Result<InstanceState, RuntimeError> {
        self.0.state(id).await
    }

    async fn states(&self, ids: &[InstanceId]) -> Result<BTreeMap<InstanceId, InstanceState>, RuntimeError> {
        self.0.states(ids).await
    }

    async fn registration_script(&self, _request: RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError> {
        panic!("Hyper-V has no registration yet")
    }

    async fn teardown(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        self.0.teardown(id).await
    }
}

fn shared() -> RepoRoute {
    route(IsolationMode::Shared)
}

async fn provision(pc: &Pc, route: &RepoRoute) -> Result<(), RuntimeError> {
    let cancel = CancellationToken::new();
    pc.machines().provision(&id("kinhin-a"), route, &cancel).await
}

#[tokio::test]
async fn it_does_what_every_runtime_does() {
    let pc = Pc::new();
    let (first, second) = (id("kinhin-a"), id("kinhin-b"));
    let subject = Subject {
        runtime: &AsRuntime(pc.machines()),
        route: &shared(),
        ids: [&first, &second],
    };
    check_lifecycle(&subject).await.unwrap();
    assert_eq!(pc.bench.docker.containers(), [""; 0]);
}

#[tokio::test]
async fn without_hyper_v_nothing_reads_as_gone() {
    let refusal = "this user may not manage Hyper-V";
    let refused = Pc::new();
    refused.bench.docker.always("-Command", failure(refusal));
    let mut without = Pc::new();
    without.settings.powershell = Some(without.bench.disk.path().join("missing"));
    let mut elsewhere = Pc::new();
    elsewhere.bench.host.os = HostOs::Linux;
    for (pc, why) in [
        (&refused, refusal),
        (
            &without,
            "Windows PowerShell is not installed (powershell was not found).",
        ),
        (&elsewhere, "Hyper-V VMs only run on a Windows PC"),
    ] {
        let runtime = AsRuntime(pc.machines());
        let (first, second) = (id("kinhin-a"), id("kinhin-b"));
        let subject = Subject {
            runtime: &runtime,
            route: &shared(),
            ids: [&first, &second],
        };
        check_unreachable(&subject).await.unwrap();
        let RuntimeHealth::Broken(said) = runtime.health().await else {
            panic!("not broken");
        };
        assert!(said.contains(why), "{said}");
        let swept = pc.machines().sweep_leftovers(Duration::ZERO).await;
        assert!(swept.unwrap_err().to_string().contains(why));
    }
}

#[tokio::test]
async fn health_says_what_to_do() {
    assert!(Pc::new().machines().health().await.is_ready());
    for (problem, expected) in [
        ("service", "the Hyper-V service (vmms) does not run"),
        ("rights", "add it to the group Hyper-V Administrators"),
        ("switch", "Hyper-V has no virtual switch named 'Default Switch'"),
        ("image", "the base disk base disk.vhdx is not there"),
        ("something new", "hyper-v: checking this PC failed: unexpected output"),
    ] {
        let RuntimeHealth::Broken(why) = Pc::listing(&json!(problem)).machines().health().await else {
            panic!("{problem} is not broken");
        };
        assert!(why.contains(expected), "{why}");
    }
    let RuntimeHealth::Missing { tool, fix } = Pc::listing(&json!("module")).machines().health().await else {
        panic!("not missing");
    };
    assert_eq!(tool, "Hyper-V");
    assert!(fix.contains("Turn Windows features on or off"), "{fix}");
}

#[tokio::test]
async fn a_vm_gets_the_settings() {
    let mut pc = Pc::new();
    (pc.settings.cpus, pc.settings.memory_gb) = (3, 6);
    pc.settings.switch = "Jobs é".to_owned();
    provision(&pc, &shared()).await.unwrap();
    let expected = json!({
        "name": "kinhin-a", "cpus": 3, "memory_gb": 6, "image": "base disk.vhdx", "machines": "machines",
        "switch": "Jobs é",
    });
    assert_eq!(pc.requests(), [("provision", expected)]);
    assert_eq!(
        pc.bench.logged(),
        ["kinhin-a: starting Hyper-V VM from base disk.vhdx (3 vCPU, 6 GB)"]
    );
}

#[tokio::test]
async fn what_the_vms_cannot_do_starts_nothing() {
    let outside = RepoRoute {
        outside_runner: true,
        ..shared()
    };
    let mut cached = RepoRoute {
        cache_mount: true,
        ..shared()
    };
    cached.isolation.cache = CacheAccess::Seeded;
    for (route, why) in [
        (route(IsolationMode::Strict), HYPERV_NOT_STRICT),
        (outside, "a Hyper-V VM cannot have one"),
        (cached, "cannot mount the toolchain cache"),
    ] {
        let pc = Pc::new();
        let error = provision(&pc, &route).await.unwrap_err();
        assert!(error.to_string().contains(why), "{error}");
        assert_eq!(pc.bench.docker.calls().len(), 0);
    }
}

#[tokio::test]
async fn a_vm_that_does_not_start_is_an_error() {
    let pc = Pc::new();
    pc.bench
        .docker
        .always("-Command", failure("Not enough memory in the system"));
    assert_eq!(
        provision(&pc, &shared()).await.unwrap_err().to_string(),
        "hyper-v: starting the VM failed: Not enough memory in the system"
    );
}

/// Neither the arguments nor the text of the script hold a secret: the first can be read, the second logged.
#[tokio::test]
async fn secrets_go_over_standard_input_and_not_in_the_script() {
    let pc = Pc::new();
    let (id, cancel) = (id("kinhin-a"), CancellationToken::new());
    pc.bench.docker.put_container(id.as_str(), true);
    let script = Secret::new("$token = 'geheim é'".to_owned());
    let ran = pc.machines();
    let ran = ran.exec_registration(&id, script, Duration::from_secs(9), &cancel);
    assert!(ran.await.unwrap().succeeded());
    let call = pc.bench.docker.calls().pop().unwrap();
    assert_eq!(call.timeout, Duration::from_secs(9));
    let (options, command) = call.arguments.split_at(call.arguments.len() - 1);
    assert_eq!(
        options.join(" "),
        "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command"
    );
    // It would need quoting on its way to PowerShell.
    assert!(!command[0].contains('"'), "{command:?}");
    assert!(call.input.as_ref().unwrap().is_ascii());
    let (script, request) = read(&call);
    assert!(!script.contains(PASSWORD) && !script.contains("geheim"));
    assert_eq!(
        (&request["user"], &request["password"]),
        (&json!("kinhin"), &json!(PASSWORD))
    );
    let sent = BASE64_STANDARD.decode(request["script"].as_str().unwrap()).unwrap();
    assert_eq!(sent, "$token = 'geheim é'".as_bytes());
}

#[tokio::test]
async fn output_that_cannot_be_read_is_not_repeated() {
    for said in ["geheim", "Z2VoZWlt"] {
        let pc = Pc::new();
        pc.bench.docker.always("-Command", ok(said));
        let error = pc.machines().existing_instance_ids().await.unwrap_err();
        assert!(matches!(provider(&error), Error::UnreadableAnswer { .. }));
        assert_eq!(error.to_string(), "hyper-v: listing VMs failed: unexpected output");
    }
}

#[tokio::test]
async fn only_vms_of_this_fleet_are_listed() {
    let machine = |name: &str, state: &str| json!({ "name": name, "state": state });
    let listing = json!({
        "machines": [machine("kinhin-a", "Off"), machine("Windows 11", "Running")], "folders": [],
    });
    let ids = Pc::listing(&listing).machines().existing_instance_ids().await.unwrap();
    assert_eq!(ids, [id("kinhin-a")]);
    for (state, expected) in [
        ("Running", InstanceState::Running),
        ("Starting", InstanceState::Running),
        ("Off", InstanceState::Stopped),
        ("Paused", InstanceState::Stopped),
        ("OffCritical", InstanceState::Stopped),
    ] {
        let listing = json!({ "machines": [machine("kinhin-a", state)], "folders": [] });
        let pc = Pc::listing(&listing);
        assert_eq!(pc.machines().state(&id("kinhin-a")).await.unwrap(), expected, "{state}");
    }
}

#[tokio::test(start_paused = true)]
async fn windows_may_take_a_while_to_come_up() {
    let pc = Pc::new();
    let (id, cancel) = (id("kinhin-a"), CancellationToken::new());
    pc.bench.docker.put_container(id.as_str(), true);
    let listing = json!({ "machines": [{ "name": "kinhin-a", "state": "Running" }], "folders": [] });
    let broken = json!({ "exit_code": 5, "stdout": "", "stderr": "not yet" });
    pc.bench.docker.next(
        "-Command",
        [
            Answer::Result(failure("The credential is invalid.")),
            Answer::Result(answer(&listing)),
            Answer::Result(answer(&broken)),
        ],
    );
    let ready = pc.machines().await_ready(&id, Duration::from_mins(5), &cancel).await;
    assert_eq!(ready.unwrap(), None);
    assert_eq!(pc.verbs(), ["run", "list", "run", "list", "run"]);
    assert_eq!(pc.bench.logged(), [""; 0]);
}

#[tokio::test(start_paused = true)]
async fn a_windows_that_does_not_come_up_says_why() {
    let id = id("kinhin-a");
    let wait = async |pc: &Pc, minutes, cancel: &CancellationToken| {
        let timeout = Duration::from_mins(minutes);
        pc.machines().await_ready(&id, timeout, cancel).await.unwrap_err()
    };
    let ended = json!({ "machines": [{ "name": "kinhin-a", "state": "Off" }], "folders": [] });
    let running = json!({ "machines": [{ "name": "kinhin-a", "state": "Running" }], "folders": [] });
    let invalid = || Answer::Result(failure("The credential is invalid."));

    let pc = Pc::new();
    pc.bench
        .docker
        .next("-Command", [invalid(), Answer::Result(answer(&ended))]);
    let error = wait(&pc, 5, &CancellationToken::new()).await;
    assert!(matches!(provider(&error), Error::EndedAtStart(_)));

    let pc = Pc::new();
    let tries = (0..40).flat_map(|_| [invalid(), Answer::Result(answer(&running))]);
    pc.bench.docker.next("-Command", tries);
    let error = wait(&pc, 1, &CancellationToken::new()).await;
    assert!(matches!(provider(&error), Error::NotReady(_)));
    assert_eq!(
        pc.bench.logged(),
        [
            "kinhin-a: the VM did not run a script in time; the last try: hyper-v: running a script in the VM failed: The \
          credential is invalid."
        ]
    );

    // Nobody knows whether it still runs.
    let pc = Pc::new();
    pc.bench.docker.always("-Command", failure("the service stopped"));
    let error = wait(&pc, 5, &CancellationToken::new()).await;
    assert_eq!(error.to_string(), "hyper-v: listing VMs failed: the service stopped");

    // Without time for a single try there is nothing to tell.
    let pc = Pc::new();
    assert!(matches!(
        provider(&wait(&pc, 0, &CancellationToken::new()).await),
        Error::NotReady(_)
    ));
    assert_eq!(pc.bench.logged(), [""; 0]);
}

#[tokio::test(start_paused = true)]
async fn waiting_can_be_cancelled() {
    let id = id("kinhin-a");
    let running = json!({ "machines": [{ "name": "kinhin-a", "state": "Running" }], "folders": [] });
    let failed = || Answer::Result(failure("not yet"));
    // While a script runs, and between two of them.
    for answers in [vec![Answer::Hangs], vec![failed(), Answer::Result(answer(&running))]] {
        let pc = Pc::new();
        pc.bench.docker.next("-Command", answers);
        let (machines, cancel) = (pc.machines(), CancellationToken::new());
        let (ready, ()) = tokio::join!(machines.await_ready(&id, Duration::from_mins(5), &cancel), async {
            tokio::time::sleep(Duration::from_secs(1)).await;
            cancel.cancel();
        });
        assert!(matches!(ready, Err(RuntimeError::Cancelled)));
    }
}

#[tokio::test]
async fn disks_without_a_vm_are_swept() {
    let listing = json!({
        "machines": [{ "name": "kinhin-used", "state": "Off" }],
        "folders": [
            { "name": "KINHIN-USED", "age": 9000 },
            { "name": "kinhin-old", "age": 9000 },
            { "name": "kinhin-young", "age": 20 },
            { "name": "kinhin-future", "age": -5 },
            { "name": "of somebody else", "age": 9000 },
        ],
    });
    let pc = Pc::listing(&listing);
    pc.machines().sweep_leftovers(Duration::from_mins(10)).await.unwrap();
    let requests = pc.requests();
    assert_eq!(pc.verbs(), ["list", "remove"]);
    assert_eq!(requests[1].1["name"], "kinhin-old");

    let pc = Pc::listing(&listing);
    pc.bench.docker.always("-Command", failure("the disk is in use"));
    let swept = pc.machines().sweep_leftovers(Duration::from_mins(10)).await;
    assert_eq!(
        swept.unwrap_err().to_string(),
        "hyper-v: removing the VM failed: the disk is in use"
    );
}
