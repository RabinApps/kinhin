//! `AtlassianTartFrontEndTests`, `AtlassianContainerStepTests`, `OutsideRunnerLinuxGuestTests` and
//! `OutsideRunnerDiskLimitTests` over a made-up environment and disk. Time is paused in all of them.

use std::collections::{BTreeMap, VecDeque};
use std::net::Ipv4Addr;
use std::sync::{Arc, Mutex, MutexGuard};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::log::Log;
use kinhin_domain::{BuildKind, ShellResult, StepEnvironmentKind, StepPairing, StepPairings, StepSystem};
use kinhin_outside::Error;
use kinhin_outside::broker::Handler;
use kinhin_outside::disk::{DiskLimit, DiskLook};
use kinhin_outside::frame::{Call, Stream};
use kinhin_outside::front_end::{FrontEnd, Parts};
use kinhin_outside::request::{Request, Share};
use kinhin_outside::step::{Admit, SharedFolder, StepEnvironment, StepGuest, StepHost, StepMount, StepOutput};
use tokio::sync::Notify;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::{log, logged};

const GB: u64 = 1 << 30;
const ROOM: DiskLook = DiskLook {
    free: 100 * GB,
    left: Some(5 * GB),
};

struct State {
    events: Vec<String>,
    /// How often each work fails from now on.
    failures: BTreeMap<&'static str, u32>,
    look: DiskLook,
    system: StepSystem,
    kind: StepEnvironmentKind,
    starts: u8,
    /// The exit codes of the next commands; 0 without one.
    exits: VecDeque<i32>,
    /// Ends in the middle of the next look.
    ends: Option<FrontEnd>,
}

/// Both the environment and the disk.
struct World {
    state: Mutex<State>,
    is_running: Notify,
}

impl World {
    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap()
    }

    fn did(&self, work: &'static str) -> Result<(), Error> {
        let mut state = self.state();
        state.events.push(work.to_owned());
        let left = state.failures.entry(work).or_default();
        if *left == 0 {
            return Ok(());
        }
        *left -= 1;
        Err(Error::Step(format!("{work} failed")))
    }

    fn events(&self) -> Vec<String> {
        std::mem::take(&mut self.state().events)
    }

    fn fail(&self, work: &'static str, times: u32) {
        self.state().failures.insert(work, times);
    }

    fn set_left(&self, left: Option<u64>) {
        self.state().look.left = left;
    }
}

#[async_trait]
impl StepEnvironment for World {
    fn kind(&self) -> StepEnvironmentKind {
        self.state().kind
    }

    async fn prepare(&self, cancel: &CancellationToken) -> Result<(), Error> {
        self.did("prepare")?;
        let waits = self.state().failures.contains_key("the image is never ready");
        if waits {
            self.is_running.notify_one();
            cancel.cancelled().await;
            // One that does not notice its end must not start anything either.
        }
        Ok(())
    }

    async fn start(
        &self,
        mounts: &[StepMount],
        admit: &Admit<'_>,
        _cancel: &CancellationToken,
    ) -> Result<StepGuest, Error> {
        self.did("start")?;
        let system = self.state().system;
        admit(system)?;
        let mut state = self.state();
        for mount in mounts {
            state.events.push(format!("{}={}", mount.host_path, mount.guest_path));
        }
        state.starts += 1;
        let address = Ipv4Addr::new(203, 0, 113, state.starts);
        Ok(StepGuest { address, system })
    }

    fn mount_commands(&self, system: StepSystem) -> &'static str {
        assert_eq!(system, StepSystem::Linux);
        "mounts it\n"
    }

    async fn exec(
        &self,
        script: &str,
        output: Option<&dyn StepOutput>,
        _timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, Error> {
        let Some(output) = output else {
            assert!(script.contains("/etc/zshenv") && script.contains("\nmounts it\n"));
            self.did("ask")?;
            let failed = self.did("ready").is_err();
            return Ok(ShellResult {
                exit_code: i32::from(failed),
                stdout: String::new(),
                stderr: format!("  no git{}  ", "!".repeat(600)),
            });
        };
        self.state().events.push(script.trim().to_owned());
        output.write(Stream::Stdout, b"out ").await;
        if script.contains("waits") {
            self.is_running.notify_one();
            cancel.cancelled().await;
            return Err(Error::Cancelled);
        }
        let exit_code = self.state().exits.pop_front().unwrap_or_default();
        Ok(ShellResult {
            exit_code,
            stdout: String::new(),
            stderr: String::new(),
        })
    }

    async fn destroy(&self) -> Result<(), Error> {
        self.did("destroy")
    }
}

#[async_trait]
impl StepHost for World {
    async fn share(&self, shares: &[Share]) -> Result<Vec<SharedFolder>, Error> {
        self.did("share")?;
        let folder = |share: &Share| SharedFolder {
            name: share.name.clone(),
            path: format!("/real/{}", share.name),
        };
        Ok(shares.iter().map(folder).collect())
    }

    async fn take_back(&self) -> Result<(), Error> {
        self.did("take back")
    }

    async fn discard(&self) -> Result<(), Error> {
        self.did("discard")
    }

    async fn look(&self) -> Result<DiskLook, Error> {
        let ends = self.state().ends.take();
        if let Some(front_end) = ends {
            // Its first step is enough: the rest waits for this look.
            tokio::select! {
                biased;
                () = front_end.close() => {}
                () = std::future::ready(()) => {}
            }
        }
        let mut state = self.state();
        let look = state.look;
        let left = state.failures.entry("look").or_default();
        if *left == 0 {
            return Ok(look);
        }
        *left -= 1;
        Err(Error::Step("no answer".to_owned()))
    }
}

/// What a call printed.
#[derive(Default)]
struct Printed(Mutex<Vec<u8>>);

#[async_trait]
impl StepOutput for Printed {
    async fn write(&self, _stream: Stream, data: &[u8]) {
        self.0.lock().unwrap().extend(data);
    }
}

#[derive(Clone)]
struct Bench {
    world: Arc<World>,
    front_end: FrontEnd,
    log: Log,
}

impl Bench {
    fn new() -> Self {
        Self::serving(docker_pairings())
    }

    fn serving(pairings: StepPairings) -> Self {
        let world = Arc::new(World {
            state: Mutex::new(State {
                events: Vec::new(),
                failures: BTreeMap::new(),
                look: ROOM,
                system: StepSystem::Linux,
                kind: StepEnvironmentKind::Docker,
                starts: 0,
                exits: VecDeque::new(),
                ends: None,
            }),
            is_running: Notify::new(),
        });
        let (log, _) = log();
        let front_end = FrontEnd::new(Parts {
            instance: "kinhin-1-ab".to_owned(),
            environment: world.clone(),
            host: world.clone(),
            limit: DiskLimit {
                limit: 5 * GB,
                floor: 10 * GB,
                environment: StepEnvironmentKind::Docker,
            },
            pairings,
            log: log.clone(),
        });
        Self { world, front_end, log }
    }

    async fn perform(&self, request: Request, cancel: &CancellationToken) -> Result<(i32, String), String> {
        let printed = Printed::default();
        let status = self.front_end.perform(request, &printed, cancel).await;
        let text = String::from_utf8(printed.0.into_inner().unwrap()).unwrap();
        status.map(|status| (status, text)).map_err(|error| error.to_string())
    }

    /// `tart <line>`, and what it printed.
    async fn tart(&self, line: &str) -> Result<String, String> {
        let arguments = line.split(' ').map(str::to_owned).collect();
        let tool = "tart".to_owned();
        let request = Request::parse(&Call { tool, arguments }).unwrap();
        self.perform(request, &CancellationToken::new())
            .await
            .map(|(_, text)| text)
    }

    async fn ssh(&self, address: &str, command: &str) -> Result<(i32, String), String> {
        let address = address.trim().parse().unwrap();
        let command = command.to_owned();
        self.perform(Request::Ssh { address, command }, &CancellationToken::new())
            .await
    }

    /// Clones and starts `name`, and returns its address.
    async fn boot(&self, name: &str) -> Result<String, String> {
        self.tart(&format!("clone image {name}")).await?;
        self.run(name).await?;
        self.tart(&format!("ip {name} --wait 1")).await
    }

    async fn run(&self, name: &str) -> Result<String, String> {
        self.tart(&format!(
            "run {name} --no-audio --no-graphics --dir=build:/w/build --dir=tmp:/w/tmp"
        ))
        .await
    }
}

/// A release build does not serve containers of Docker, whatever its variables say.
fn release_pairings() -> StepPairings {
    StepPairings::served(BuildKind::Release, |_| Some("1".to_owned()))
}

fn docker_pairings() -> StepPairings {
    StepPairings::served(BuildKind::Debug, |_| Some("1".to_owned()))
}

fn unavailable(reason: &str) -> String {
    format!("kinhin-1-ab keeps its runner outside the VM: {reason}")
}

const START: [&str; 9] = [
    "destroy",
    "take back",
    "prepare",
    "share",
    "start",
    "/real/build=/Volumes/My Shared Files/build",
    "/real/tmp=/Volumes/My Shared Files/tmp",
    "ask",
    "ready",
];

/// `AtlassianTartFrontEndTests.testAStepGetsTwoVMsUnderTheInstancesOwnName`, as the runner's scripts call it.
#[tokio::test(start_paused = true)]
async fn a_step_gets_two_environments_one_after_the_other() {
    let bench = Bench::new();
    assert_eq!(bench.tart("list --source local -q").await.unwrap(), "");
    bench.tart("pull image").await.unwrap();
    bench.world.events();
    bench.tart("clone image a-clone").await.unwrap();
    bench.tart("clone image a").await.unwrap();
    // The same again changes nothing.
    bench.tart("clone image a").await.unwrap();
    bench.tart("set a --cpu 12 --memory 32768").await.unwrap();
    // Nothing is made before the runner starts a VM.
    assert_eq!(bench.world.events(), ["destroy", "take back"]);

    bench.run("a-clone").await.unwrap();
    let address = bench.tart("ip a-clone --wait 30").await.unwrap();
    assert_eq!(address, "203.0.113.1\n");
    assert_eq!(bench.world.events(), START);
    assert_eq!(bench.ssh(&address, "git clone").await.unwrap(), (0, "out ".to_owned()));
    bench.world.state().exits.push_back(3);
    assert_eq!(bench.ssh(&address, "false").await.unwrap(), (3, "out ".to_owned()));
    let ran = [
        "exec /bin/zsh -c 'git clone' </dev/null",
        "exec /bin/zsh -c 'false' </dev/null",
    ];
    assert_eq!(bench.world.events(), ran);
    bench.tart("stop a-clone").await.unwrap();
    bench.tart("delete a-clone").await.unwrap();
    assert_eq!(bench.world.events(), ["destroy", "take back"]);

    // The build is in the folders of the clone, and in a fresh environment.
    bench.run("a").await.unwrap();
    assert_eq!(bench.tart("ip a --wait 30").await.unwrap(), "203.0.113.2\n");
    let refused = "kinhin refuses this: ssh to an address that is not this runner's VM";
    assert_eq!(bench.ssh(&address, "x").await.unwrap_err(), refused);
    bench.tart("delete a").await.unwrap();
    assert_eq!(bench.ssh("203.0.113.2", "x").await.unwrap_err(), refused);
}

/// `OutsideRunnerMacGuestTests`: a macOS guest has all that the runner needs but a disk that its clone can use.
#[tokio::test(start_paused = true)]
async fn a_mac_clones_on_a_disk_of_its_own() {
    let bench = Bench::serving(release_pairings());
    bench.world.state().kind = StepEnvironmentKind::TartVm;
    bench.world.state().system = StepSystem::MacOs;
    bench.tart("list --source local -q").await.unwrap();
    bench.tart("clone image a-clone").await.unwrap();
    bench.tart("clone image a").await.unwrap();
    bench.world.events();
    bench.run("a-clone").await.unwrap();
    let address = bench.tart("ip a-clone --wait 30").await.unwrap();
    // Nothing is prepared in it.
    assert_eq!(bench.world.events(), START[..7]);
    let build = "/usr/bin/hdiutil create";
    let ran = async |address: &str| {
        bench.ssh(address, "git clone").await.unwrap();
        bench.world.events().concat()
    };
    let cloned = ran(&address).await;
    assert!(
        cloned.contains(build) && cloned.contains("-c 'git clone' </dev/null"),
        "{cloned}"
    );

    // The step itself runs as it is.
    bench.run("a").await.unwrap();
    let address = bench.tart("ip a --wait 30").await.unwrap();
    bench.world.events();
    assert_eq!(ran(&address).await, "exec /bin/zsh -c 'git clone' </dev/null");

    // Without the folder of the build there is nothing to copy out.
    bench
        .tart("run a-clone --no-audio --no-graphics --dir=tmp:/w/tmp")
        .await
        .unwrap();
    let address = bench.tart("ip a-clone --wait 30").await.unwrap();
    bench.world.events();
    assert!(!ran(&address).await.contains(build));
}

#[tokio::test(start_paused = true)]
async fn an_unknown_name_is_refused() {
    let bench = Bench::new();
    bench.boot("a").await.unwrap();
    let refused = "kinhin refuses this: the unknown VM 'other'";
    for line in ["set other --cpu 1 --memory 1", "ip other --wait 1"] {
        assert_eq!(bench.tart(line).await.unwrap_err(), refused);
    }
    assert_eq!(bench.run("other").await.unwrap_err(), refused);
    bench.world.events();
    // It never was there, so nothing is to be deleted.
    bench.tart("stop other").await.unwrap();
    assert_eq!(bench.world.events(), Vec::<String>::new());

    // A VM whose start never comes, and a caller that does not wait for it.
    let bench = Bench::new();
    bench.tart("clone image b").await.unwrap();
    let late = "kinhin refuses this: the address of a VM that was not started";
    assert_eq!(bench.tart("ip b --wait 1").await.unwrap_err(), late);
    let gone = CancellationToken::new();
    gone.cancel();
    let ask = bench.perform(Request::Ip("b".to_owned()), &gone);
    assert_eq!(ask.await.unwrap_err(), "cancelled");
    // Asked for first, started then.
    let (address, _) = tokio::join!(bench.tart("ip b --wait 1"), bench.run("b"));
    assert_eq!(address.unwrap(), "203.0.113.1\n");
}

const SECOND_STEP: &str = "kinhin refuses this: a second step of the same runner, which would find the folders of the \
                           first. Run it again: kinhin starts another runner after each step";

/// A step never gets the folders of the one before, whatever its runner says that it did with them.
#[tokio::test(start_paused = true)]
async fn a_runner_gets_one_step() {
    let bench = Bench::new();
    bench.boot("a").await.unwrap();
    // The runner never deleted the VM: the next step does not join it, and that one ends.
    bench.world.events();
    for _ in 0..2 {
        assert_eq!(bench.boot("b").await.unwrap_err(), SECOND_STEP);
        assert_eq!(bench.world.events(), ["destroy", "take back"]);
    }
    let unknown = "kinhin refuses this: the unknown VM 'b'";
    assert_eq!(bench.run("b").await.unwrap_err(), unknown);

    // The third name begins the next step, also after a listing and when the runner deleted both.
    for deleted in [false, true] {
        let bench = Bench::new();
        bench.tart("list --source local -q").await.unwrap();
        bench.boot("c-clone").await.unwrap();
        bench.boot("c").await.unwrap();
        if deleted {
            bench.tart("delete c-clone c").await.unwrap();
            bench.tart("list --source local -q").await.unwrap();
        }
        assert_eq!(bench.boot("d").await.unwrap_err(), SECOND_STEP);
    }

    // A step that never began is none: its runner may ask again.
    let bench = Bench::new();
    bench.world.fail("destroy", 1);
    assert_eq!(bench.boot("a").await.unwrap_err(), "destroy failed");
    bench.boot("a").await.unwrap();
}

#[tokio::test(start_paused = true)]
async fn a_name_that_is_started_again_gets_a_fresh_environment() {
    let bench = Bench::new();
    bench.boot("a").await.unwrap();
    let waits = tokio::spawn({
        let bench = bench.clone();
        async move { bench.ssh("203.0.113.1", "waits").await }
    });
    bench.world.is_running.notified().await;
    bench.run("a").await.unwrap();
    // The commands of the old one end with it.
    assert_eq!(waits.await.unwrap().unwrap_err(), "cancelled");
    assert_eq!(bench.tart("ip a --wait 1").await.unwrap(), "203.0.113.2\n");
}

#[tokio::test(start_paused = true)]
async fn what_fails_a_start_is_what_the_address_says() {
    for (work, why) in [
        ("destroy", "destroy failed".to_owned()),
        ("take back", "take back failed".to_owned()),
        ("prepare", "prepare failed".to_owned()),
        ("share", "share failed".to_owned()),
        ("start", "start failed".to_owned()),
        ("ask", "ask failed".to_owned()),
        (
            "ready",
            unavailable(&format!("preparing the Linux VM failed: no git{}", "!".repeat(494))),
        ),
    ] {
        let bench = Bench::new();
        bench.tart("clone image a").await.unwrap();
        bench.world.fail(work, 1);
        bench.run("a").await.unwrap();
        assert_eq!(bench.tart("ip a --wait 1").await.unwrap_err(), why, "{work}");
        assert_eq!(bench.ssh("203.0.113.1", "x").await.unwrap_err(), why, "{work}");
    }
}

/// `strict` stays refused for a pairing that has not passed a live run.
#[tokio::test(start_paused = true)]
async fn only_what_was_tried_live_is_started() {
    let live = |what: &str| {
        let text = format!(
            "kinhin runs strict Bitbucket steps in {what} only once that has passed a live run against Bitbucket"
        );
        unavailable(&text)
    };
    let docker = live(&format!("{}s", StepEnvironmentKind::Docker.display_name()));
    let bench = Bench::serving(release_pairings());
    assert_eq!(bench.boot("a").await.unwrap_err(), docker);
    assert!(!bench.world.events().iter().any(|event| event == "prepare"));

    // Its system shows only once it runs.
    let bench = Bench::new();
    bench.world.state().system = StepSystem::MacOs;
    assert_eq!(bench.boot("a").await.unwrap_err(), docker);
    // The image of a VM decides which system it has.
    for (served, system, name) in [
        (StepPairing::BITBUCKET_LINUX_TART, StepSystem::MacOs, "macOS"),
        (StepPairing::BITBUCKET_MACOS_TART, StepSystem::Linux, "Linux"),
    ] {
        let bench = Bench::serving([served].into_iter().collect());
        bench.world.state().kind = StepEnvironmentKind::TartVm;
        bench.world.state().system = system;
        let why = bench.boot("a").await.unwrap_err();
        let expected = format!(
            "the step's VM is {name}, and kinhin runs strict Bitbucket steps in {name} VMs only once that has passed a \
             live run against Bitbucket"
        );
        assert_eq!(why, unavailable(&expected));
    }
}

#[tokio::test(start_paused = true)]
async fn nothing_starts_after_the_end() {
    // Also without room: the end is no reason to clean up as after a step.
    for left in [Some(GB), None] {
        let bench = Bench::new();
        bench.world.set_left(left);
        bench.tart("clone image a").await.unwrap();
        bench.world.fail("the image is never ready", 0);
        bench.run("a").await.unwrap();
        bench.world.is_running.notified().await;
        bench.front_end.close().await;
        let events = bench.world.events();
        assert!(!events.iter().any(|event| event == "start" || event == "discard"));
        assert_eq!(bench.tart("list --source local -q").await.unwrap_err(), "cancelled");
        let failed = bench.front_end.remove_everything().await.unwrap_err();
        assert_eq!(failed.to_string(), "cancelled");
        assert_eq!(logged(&bench.log), Vec::<String>::new());
    }

    // A start that a newer one replaced before it began.
    let bench = Bench::new();
    bench.tart("clone image a").await.unwrap();
    bench.run("a").await.unwrap();
    bench.tart("stop a").await.unwrap();
    bench.front_end.remove_everything().await.unwrap();
    assert_eq!(logged(&bench.log), Vec::<String>::new());
    assert!(!bench.world.events().iter().any(|event| event == "prepare"));
}

/// `testAStepWhoseDiskIsGoneIsStoppedOnceAndTheNextOneRuns`, but for the next one.
#[tokio::test(start_paused = true)]
async fn a_step_whose_disk_is_gone_ends_once() {
    let bench = Bench::new();
    bench.tart("list --source local -q").await.unwrap();
    bench.tart("clone image a-clone").await.unwrap();
    bench.tart("clone image a").await.unwrap();
    bench.run("a-clone").await.unwrap();
    let address = bench.tart("ip a-clone --wait 1").await.unwrap();
    sleep(Duration::from_secs(5)).await;
    bench.world.events();
    bench.world.set_left(None);
    // The disk is seen to be gone while a command runs, and the guest does not go at once.
    bench.world.fail("destroy", 2);
    let why = unavailable("stopped, because the step's disk of 5.0 GB (docker.disk_gb) is no longer mounted");
    assert_eq!(bench.ssh(&address, "waits").await.unwrap_err(), why);
    let events = bench.world.events();
    assert_eq!(events[1..], ["destroy", "destroy", "destroy", "take back", "discard"]);
    // The rest of the step says the same and starts nothing.
    bench.world.set_left(Some(GB));
    for line in ["ip a --wait 1", "set a --cpu 1 --memory 1", "stop a-clone"] {
        assert_eq!(bench.tart(line).await.unwrap_err(), why);
    }
    assert_eq!(bench.run("a").await.unwrap_err(), why);
    assert_eq!(bench.world.events(), Vec::<String>::new());
    assert_eq!(
        logged(&bench.log),
        [
            "stopping the step: the step's disk of 5.0 GB (docker.disk_gb) is no longer mounted",
            "deleting the stopped step's VM failed; trying again: destroy failed",
            "deleting the stopped step's VM failed; trying again: destroy failed",
        ]
    );
    // Nor does the next one of the same runner.
    bench.tart("list --source local -q").await.unwrap();
    assert_eq!(bench.boot("b").await.unwrap_err(), SECOND_STEP);
    assert!(!bench.world.events().iter().any(|event| event == "start"));
}

#[tokio::test(start_paused = true)]
async fn low_space_starts_nothing() {
    let bench = Bench::new();
    bench.world.state().look.free = 9 * GB;
    let refused = bench.boot("a").await.unwrap_err();
    assert!(refused.ends_with("has 9.0 GB of free disk space, less than the 10.0 GB to keep (reserve.disk_gb)"));
    bench.front_end.close().await;
    let events = bench.world.events();
    assert!(!events.contains(&"start".to_owned()));
    assert!(events.ends_with(&["destroy", "take back", "discard"].map(str::to_owned)));

    // What cannot be measured is not taken for room.
    let bench = Bench::new();
    bench.world.fail("look", 1);
    let unknown = "stopped, because the disk space the step uses cannot be measured: no answer";
    assert_eq!(bench.boot("a").await.unwrap_err(), unavailable(unknown));
}

/// The runner may be uploading them by then.
#[tokio::test(start_paused = true)]
async fn low_space_after_the_step_touches_no_files() {
    let bench = Bench::new();
    bench.boot("a").await.unwrap();
    bench.world.events();
    bench.world.fail("destroy", 20);
    assert_eq!(bench.tart("stop a").await.unwrap_err(), "destroy failed");
    bench.world.set_left(None);
    sleep(Duration::from_secs(20)).await;
    let events = bench.world.events();
    assert_eq!(events, ["destroy"; 6]);
    let said = logged(&bench.log);
    assert_eq!(
        said.last().unwrap(),
        "cleaning up the stopped step failed: destroy failed"
    );
    // No call waits for it.
    bench.world.fail("destroy", 0);
    bench.world.set_left(Some(GB));
    bench.tart("list --source local -q").await.unwrap();
}

#[tokio::test(start_paused = true)]
async fn the_end_of_the_instance_ends_the_clean_up() {
    let bench = Bench::new();
    bench.boot("a").await.unwrap();
    bench.world.fail("destroy", 99);
    bench.world.set_left(None);
    // Until the first attempt failed.
    while !logged(&bench.log).iter().any(|line| line.contains("trying again")) {
        sleep(Duration::from_millis(100)).await;
    }
    bench.front_end.close().await;
    let said = logged(&bench.log);
    assert_eq!(said.last().unwrap(), "cleaning up the stopped step failed: cancelled");
}

/// Who saw the disk speaks of a guest that is gone by then.
#[tokio::test(start_paused = true)]
async fn an_end_during_a_look_is_no_full_disk() {
    let bench = Bench::new();
    bench.boot("a").await.unwrap();
    bench.world.set_left(None);
    bench.world.state().ends = Some(bench.front_end.clone());
    sleep(Duration::from_secs(5)).await;
    bench.front_end.close().await;
    assert_eq!(logged(&bench.log), Vec::<String>::new());
}

#[tokio::test(start_paused = true)]
async fn a_guest_that_does_not_go_is_said_to_the_runner() {
    let bench = Bench::new();
    bench.boot("a").await.unwrap();
    for line in ["delete a", "list --source local -q"] {
        bench.world.fail("destroy", 1);
        assert_eq!(bench.tart(line).await.unwrap_err(), "destroy failed", "{line}");
    }
}

/// `testACommandThatFailedOnAFullDiskIsToldTheLimit`.
#[tokio::test(start_paused = true)]
async fn a_command_that_filled_the_disk_is_told_so() {
    let bench = Bench::new();
    let address = bench.boot("a").await.unwrap();
    bench.world.set_left(Some(0));
    assert_eq!(bench.ssh(&address, "x").await.unwrap(), (0, "out ".to_owned()));
    bench.world.state().exits.push_back(1);
    let (status, said) = bench.ssh(&address, "x").await.unwrap();
    assert_eq!(status, 1);
    assert!(
        said.ends_with("are full: together they hold at most 5.0 GB (docker.disk_gb)\n"),
        "{said}"
    );
}

#[tokio::test(start_paused = true)]
async fn a_call_that_is_taken_back_ends_its_command() {
    let bench = Bench::new();
    let address = bench.boot("a").await.unwrap().trim().parse().unwrap();
    let cancel = CancellationToken::new();
    let command = "waits".to_owned();
    let (ended, ()) = tokio::join!(bench.perform(Request::Ssh { address, command }, &cancel), async {
        bench.world.is_running.notified().await;
        cancel.cancel();
    });
    assert_eq!(ended.unwrap_err(), "cancelled");
}
