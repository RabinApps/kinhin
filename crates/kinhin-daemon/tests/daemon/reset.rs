//! `ResetEverythingTests`. Everything here is in the folder of the test.

use std::collections::BTreeMap;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

use async_trait::async_trait;
use kinhin_core::paths::Platform;
use kinhin_daemon::{
    Client, Connect, Doorway, Error, InstalledDaemon, Reset, ResetError, ResetReport, ResetScope, ServiceHost, Stream,
    UsersUninstall,
};
use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_schema::rpc::{FleetStatus, HostInfoReply, RpcMethod, SetupProblem, VmPhase};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::{Call, FaultyOs};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader, duplex, split};

use crate::images::{has_call, made_for_projects, vms, with_tart, with_vms};
use crate::world::{CONFIG, Door, World, ask};

/// Where the unit is, below the folder of the configs.
const UNIT: &str = "systemd/user/kinhin.service";

/// What a reset of `world` works with, on `platform`. No service is installed.
fn fresh(world: &World, platform: Platform) -> Reset {
    let (workshop, _) = world.workshop();
    let host = ServiceHost {
        platform,
        paths: world.paths(),
        home: workshop.home.clone(),
        xdg_config_home: Some(world.folder.path().join("cfg").into()),
        launch_agents: Some(world.folder.path().join("agents").into()),
        path: None,
        system_root: None,
        environment: BTreeMap::new(),
        task: None,
        daemon: Door(world.door.clone()).client(),
        os: world.os.clone(),
        clock: world.clock.clone(),
        runner: Arc::new(FakeRunner::new()),
        log: workshop.log.clone(),
        redactor: world.redactor.clone(),
    };
    Reset {
        workshop,
        daemon: Door(world.door.clone()).client(),
        service: Some(InstalledDaemon::new(host)),
        platform,
        path: None,
        sandbox: UsersUninstall {
            homes: world.folder.path().join("sandbox"),
            commands: Arc::new(FakeRunner::new()),
            kinhin: Some("/bin/kinhin".into()),
            effective_user: 501,
            is_interactive: false,
        },
    }
}

/// Makes the service look installed.
fn install(world: &World) -> PathBuf {
    let unit = world.folder.path().join("cfg").join(UNIT);
    std::fs::create_dir_all(unit.parent().unwrap()).unwrap();
    std::fs::write(&unit, "[Unit]").unwrap();
    unit
}

/// A support folder with something of everything.
fn used() -> World {
    let world = World::new();
    for file in [
        "config.yaml.bak",
        "logs/kinhin.log",
        "state/fleet.json",
        "toolchain-cache/npm/a/b",
        "eta.sqlite",
    ] {
        let path = world.file(file);
        std::fs::create_dir_all(path.parent().unwrap()).unwrap();
        std::fs::write(path, "x".repeat(1_500)).unwrap();
    }
    world
}

/// What is in the support folder.
fn left(world: &World) -> Vec<String> {
    let entries = std::fs::read_dir(world.paths().support()).unwrap();
    let mut names: Vec<_> = entries
        .map(|entry| entry.unwrap().file_name().into_string().unwrap())
        .collect();
    names.sort();
    names
}

async fn run(reset: &Reset, scope: ResetScope) -> ResetReport {
    let plan = reset.plan(scope).await.unwrap();
    reset.execute(plan).await.unwrap()
}

#[tokio::test]
async fn the_config_scope_keeps_the_rest() {
    let world = used();
    let reset = fresh(&world, Platform::Linux);
    let plan = reset.plan(ResetScope::Config).await.unwrap();
    let file = |name: &str| world.file(name).display().to_string();
    let expected = format!(
        "kinhin reset — Config & credentials
  delete {}
  delete {}
  delete {} and {}
  (the daemon and the toolchain cache are kept)
  this cannot be undone",
        file("config.yaml"),
        file("config.yaml.bak"),
        file("logs"),
        file("state"),
    );
    assert_eq!(plan.describe(), expected);
    // A plan changes nothing.
    assert!(world.file("state/fleet.json").exists() && world.file("config.yaml").exists());

    let report = reset.execute(plan).await.unwrap();
    assert_eq!(
        report.completed,
        ["removed config, logs and state", "no stored tokens found"]
    );
    assert_eq!(report.left_behind, [""; 0]);
    assert_eq!(left(&world), ["eta.sqlite", "logs", "state", "toolchain-cache"]);
    assert!(!world.file("state/fleet.json").exists() && !world.file("logs/kinhin.log").exists());
    // The second time there is nothing left to remove.
    assert_eq!(run(&reset, ResetScope::Config).await.left_behind, [""; 0]);
}

#[tokio::test]
async fn everything_is_everything_in_the_folder_and_nothing_outside() {
    let world = used();
    let unit = install(&world);
    let outside = world.folder.path().join("precious");
    std::fs::create_dir(&outside).unwrap();
    std::fs::write(outside.join("photo"), "x").unwrap();
    #[cfg(unix)]
    {
        std::os::unix::fs::symlink(&outside, world.file("link")).unwrap();
        std::os::unix::fs::symlink(&outside, world.file("state/link")).unwrap();
    }
    let reset = fresh(&world, Platform::Linux);
    let plan = reset.plan(ResetScope::All).await.unwrap();
    let support = world.paths().support().display().to_string();
    let expected = format!(
        "kinhin reset — Everything
  remove the daemon service (kinhin.service)
  removing the toolchain cache (2 KB)
  empty {support}
  this cannot be undone"
    );
    assert_eq!(plan.describe(), expected);
    assert_eq!(plan.notes(), [""; 0]);
    let report = reset.execute(plan).await.unwrap();
    let expected = [
        "removed the daemon service (kinhin.service)".to_owned(),
        format!("emptied {support}"),
        "no stored tokens found".to_owned(),
    ];
    assert_eq!((&report.completed[..], report.left_behind.len()), (&expected[..], 0));
    assert_eq!(left(&world), ["logs", "state"]);
    assert_eq!(std::fs::read_dir(world.file("state")).unwrap().count(), 0);
    assert!(outside.join("photo").exists() && !unit.exists());

    // A folder that was never there is not made.
    std::fs::remove_dir_all(world.paths().support()).unwrap();
    assert_eq!(run(&reset, ResetScope::All).await.left_behind, [""; 0]);
    assert!(!world.paths().support().exists());
}

/// A wrong `KINHIN_SUPPORT_DIR` must not cost anybody their home.
#[tokio::test]
async fn a_folder_that_holds_the_home_is_never_emptied() {
    let world = used();
    let support = world.paths().support().to_owned();
    let inside = support.join("me");
    for home in [&support, &inside] {
        let mut reset = fresh(&world, Platform::Linux);
        reset.workshop.home.clone_from(home);
        for scope in [ResetScope::Config, ResetScope::All] {
            let error = reset.plan(scope).await.unwrap_err();
            assert!(matches!(error, ResetError::NotOurFolder(_)), "{error}");
            assert_eq!(error.category(), ErrorCategory::Other);
        }
    }
    assert!(world.file("config.yaml").exists());
}

#[tokio::test]
async fn what_this_version_cannot_do_is_refused() {
    let world = used();
    let linux = fresh(&world, Platform::Linux);
    let error = linux.plan(ResetScope::Sandbox).await.unwrap_err();
    assert_eq!(error.to_string(), "only a Mac has sandbox users");
    let windows = fresh(&world, Platform::Windows);
    let plan = windows.plan(ResetScope::Daemon).await.unwrap();
    let line = "remove the daemon scheduled task (kinhin-daemon)";
    assert!(plan.describe().contains(line), "{}", plan.describe());
    // This Windows does not say who the user is, so nothing can be removed, and the files stay.
    let error = windows.execute(plan).await.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Runtime);
    // One that leaves the daemon alone does without it.
    let without = Reset {
        service: None,
        ..fresh(&world, Platform::Windows)
    };
    let plan = without.plan(ResetScope::All).await.unwrap();
    assert!(!plan.describe().contains("remove the daemon"), "{}", plan.describe());
    assert_eq!(without.execute(plan).await.unwrap().left_behind, [""; 0]);
    assert_eq!(left(&world), ["logs", "state"]);
}

/// `testPlanReportsATartThatCannotBeListed` and others: what stays is said before and after.
#[tokio::test]
async fn a_mac_can_have_more_than_this_version_removes() {
    let world = used();
    let mut reset = fresh(&world, Platform::MacOs);
    let plan = reset.plan(ResetScope::All).await.unwrap();
    assert!(!plan.describe().contains("sandbox"), "{}", plan.describe());
    assert!(
        plan.describe()
            .contains("remove the daemon LaunchAgent (com.kinhin.daemon)")
    );

    let tools = world.folder.path().join("tools");
    std::fs::create_dir(&tools).unwrap();
    let tart = tools.join(format!("tart{}", std::env::consts::EXE_SUFFIX));
    std::fs::write(&tart, "").unwrap();
    make_executable(&tart);
    reset.path = Some(tools.into());
    world.configure("accounts: [");
    let plan = reset.plan(ResetScope::All).await.unwrap();
    let text = plan.describe();
    for part in [
        "\n  note: the config could not be read (config: ",
        "\n  warning: this version cannot remove Tart VMs that an earlier daemon left",
        "\n  warning: could not list the images of VMs (config: ",
    ] {
        assert!(text.contains(part), "{part}: {text}");
    }
    assert!(plan.notes()[0].contains("the tart path came from the defaults"));
    let report = reset.execute(plan).await.unwrap();
    assert_eq!(report.left_behind.len(), 2, "{report:?}");

    // A config that is not there is nothing to worry about.
    let plan = reset.plan(ResetScope::All).await.unwrap();
    assert_eq!(plan.notes(), [""; 0]);
}

/// Those for projects too, which Swift forgets. An image that kinhin did not make stays.
#[tokio::test]
async fn the_images_of_vms_that_kinhin_made_go_with_everything() {
    let project = "vm-p0123456789abcdef";
    let world = used();
    let tart = with_tart(&world, &["vm", project], "image: vm\n");
    made_for_projects(&world, project);
    let reset = fresh(&world, Platform::MacOs);
    let plan = reset.plan(ResetScope::All).await.unwrap();
    let line = format!("\n  remove 1 image of VMs: {project}\n");
    assert!(plan.describe().contains(&line), "{}", plan.describe());
    let report = reset.execute(plan).await.unwrap();
    assert!(
        report.completed.contains(&"removed 1 image of VMs".to_owned()),
        "{report:?}"
    );
    assert!(has_call(&tart, &["delete", project]) && !has_call(&tart, &["delete", "vm"]));

    let used_by = ["vm", project, "kinhin-1797000000-00000001"];
    for (answers, expected) in [
        (
            vec![vms(&used_by)],
            "the image vm-p0123456789abcdef stays, because there are VMs of it: kinhin-",
        ),
        (
            vec![vms(&used_by[..2]), Reply::fails(1, "no answer")],
            "could not remove the images of VMs (",
        ),
    ] {
        let world = used();
        let tart = with_vms(&world, answers, "image: vm\n");
        made_for_projects(&world, project);
        let reset = fresh(&world, Platform::MacOs);
        let report = run(&reset, ResetScope::All).await;
        let is_said = report.left_behind.iter().any(|line| line.starts_with(expected));
        assert!(is_said, "{report:?}");
        assert!(!has_call(&tart, &["delete", project]));
    }
    let world = used();
    let tart = with_tart(&world, &["vm", project], "image: vm\n");
    made_for_projects(&world, project);
    tart.on("delete", [Reply::fails(1, "busy")]);
    let report = run(&fresh(&world, Platform::MacOs), ResetScope::All).await;
    let is_said = report
        .left_behind
        .iter()
        .any(|line| line.contains(project) && line.contains("busy"));
    assert!(is_said, "{report:?}");
}

/// `SandboxUninstallTests`.
#[tokio::test]
async fn the_sandbox_users_go_through_an_administrator() {
    let world = used();
    let mut reset = fresh(&world, Platform::MacOs);
    let plan = reset.plan(ResetScope::Sandbox).await.unwrap();
    let report = reset.execute(plan).await.unwrap();
    assert_eq!(report.completed, ["no sandbox users installed"]);

    std::fs::create_dir(&reset.sandbox.homes).unwrap();
    for (user, is_interactive, line) in [
        (0, false, "/bin/kinhin sandbox uninstall"),
        (501, true, "/usr/bin/sudo /bin/kinhin sandbox uninstall"),
        (501, false, "/usr/bin/sudo -n /bin/kinhin sandbox uninstall"),
    ] {
        let runner = Arc::new(FakeRunner::new());
        runner.on("uninstall", [Reply::says(""), Reply::fails(1, "a task is running")]);
        reset.sandbox.commands = runner.clone();
        reset.sandbox.effective_user = user;
        reset.sandbox.is_interactive = is_interactive;
        let plan = reset.plan(ResetScope::Sandbox).await.unwrap();
        assert!(plan.describe().contains("remove the kinhin sandbox users (_kinhinsb*)"));
        assert_eq!(
            reset.execute(plan).await.unwrap().completed,
            ["removed the sandbox users"]
        );
        assert_eq!(runner.calls()[0].join(" "), line);
        // Everything else goes all the same.
        let plan = reset.plan(ResetScope::Sandbox).await.unwrap();
        let left = reset.execute(plan).await.unwrap().left_behind;
        assert!(
            left[0].contains("could not be removed: a task is running; run sudo "),
            "{left:?}"
        );
    }
    let runner = Arc::new(FakeRunner::new());
    runner.on("uninstall", [Reply::Missing]);
    reset.sandbox.commands = runner;
    let plan = reset.plan(ResetScope::Sandbox).await.unwrap();
    assert_eq!(reset.execute(plan.clone()).await.unwrap().left_behind.len(), 1);
    reset.sandbox.kinhin = None;
    let left = reset.execute(plan).await.unwrap().left_behind;
    assert!(left[0].contains("does not know where it is"), "{left:?}");
    assert!(world.paths().config().exists());
}

fn make_executable(file: &Path) {
    #[cfg(unix)]
    std::fs::set_permissions(file, std::os::unix::fs::PermissionsExt::from_mode(0o755)).unwrap();
    #[cfg(not(unix))]
    let _ = file;
}

/// `testExecuteReportsWhatItCouldNotDelete…`
#[tokio::test]
async fn what_cannot_be_deleted_does_not_end_the_reset() {
    let world = used();
    let reset = fresh(&world, Platform::Linux);
    let plan = reset.plan(ResetScope::Config).await.unwrap();
    world.os.fail(Call::RemoveFile, 1, io::ErrorKind::PermissionDenied);
    world.os.fail(Call::RemoveDirAll, 2, io::ErrorKind::PermissionDenied);
    world.os.fail(Call::SetMode, 1, io::ErrorKind::PermissionDenied);
    let report = reset.execute(plan).await.unwrap();
    let left = &report.left_behind;
    assert_eq!(left.len(), 2, "{left:?}");
    assert!(left[0].starts_with("could not delete config.yaml: "), "{left:?}");
    assert!(left[1].starts_with("could not delete state: "), "{left:?}");
    // Only what is true is claimed.
    assert_eq!(report.completed, ["no stored tokens found"]);
    assert!(!world.file("logs/kinhin.log").exists());

    let plan = reset.plan(ResetScope::All).await.unwrap();
    world.os.fail(Call::ReadDir, 1, io::ErrorKind::PermissionDenied);
    let report = reset.execute(plan).await.unwrap();
    assert!(report.left_behind[0].starts_with("could not list "), "{report:?}");
    assert!(world.file("eta.sqlite").exists());

    // Something in the cache that nobody can look at does not count.
    world.os.fail(Call::SymlinkMetadata, 3, io::ErrorKind::PermissionDenied);
    let plan = reset.plan(ResetScope::All).await.unwrap();
    assert!(!plan.describe().contains("toolchain cache"), "{}", plan.describe());
}

/// `testKeychainFailure…`: the tokens are tried all the same.
#[tokio::test]
async fn a_store_that_cannot_be_read_is_in_the_plan_and_the_report() {
    let mut world = used();
    world.platform = Platform::MacOs;
    world.environment.clear();
    let reset = fresh(&world, Platform::MacOs);
    let plan = reset.plan(ResetScope::Config).await.unwrap();
    assert!(
        plan.describe().contains("  warning: could not read the Keychain ("),
        "{}",
        plan.describe()
    );
    let report = reset.execute(plan).await.unwrap();
    assert_eq!(report.left_behind.len(), 1, "{report:?}");
    assert!(report.left_behind[0].starts_with("the tokens in the Keychain could not be removed ("));

    let mut world = used();
    world.environment.pop();
    let reset = fresh(&world, Platform::Linux);
    let report = run(&reset, ResetScope::Config).await;
    assert_eq!(report.completed[1], "no stored tokens found");
}

/// The file with the tokens is in the folder that goes first.
#[cfg(unix)]
#[tokio::test]
async fn the_tokens_go_with_everything() {
    use kinhin_core::credentials::{Account, open};
    use kinhin_domain::Secret;

    let mut world = used();
    world.platform = Platform::Linux;
    world.environment.clear();
    for scope in [ResetScope::Config, ResetScope::All] {
        let reset = fresh(&world, Platform::Linux);
        let store = open(reset.workshop.credentials.clone()).unwrap();
        store
            .set(&Account::alerts("ops"), &Secret::new("a-token".to_owned()))
            .unwrap();
        let plan = reset.plan(scope).await.unwrap();
        assert!(
            plan.describe().contains("\n  delete 1 stored token: alerts:ops\n"),
            "{}",
            plan.describe()
        );
        let report = reset.execute(plan).await.unwrap();
        assert_eq!(report.completed.last().unwrap(), "removed 1 stored token");
        assert_eq!(store.list().unwrap(), [""; 0]);
    }
}

/// `testExecuteThrowsWhenTheLaunchAgentCannotBeRemoved`: the daemon would make everything again.
#[tokio::test]
async fn a_daemon_that_stays_ends_the_reset() {
    let world = used();
    install(&world);
    let reset = fresh(&world, Platform::Linux);
    let plan = reset.plan(ResetScope::All).await.unwrap();
    world.os.fail(Call::RemoveFile, 1, io::ErrorKind::PermissionDenied);
    let error = reset.execute(plan).await.unwrap_err();
    assert!(matches!(error, ResetError::Service(_)), "{error}");
    assert!(world.file("config.yaml").exists());

    world.os.before(Call::SymlinkMetadata, 1, || panic!("the disk panics"));
    let error = reset.plan(ResetScope::All).await.unwrap_err();
    assert!(error.to_string().starts_with("the reset broke down: "), "{error}");
}

#[tokio::test]
async fn the_daemon_scope_stops_the_fleet_and_keeps_the_files() {
    let world = used();
    let daemon = world.start().await;
    let reset = fresh(&world, Platform::Linux);
    // This one is no service, and nobody but the user can end it.
    let plan = reset.plan(ResetScope::Daemon).await.unwrap();
    assert!(
        plan.describe()
            .contains("\n  warning: the daemon that runs is no service")
    );
    let unit = install(&world);
    let plan = reset.plan(ResetScope::Daemon).await.unwrap();
    let expected = "kinhin reset — Daemon
  stop the fleet (the running daemon): a job that runs by then ends with it
  remove the daemon service (kinhin.service)
  this cannot be undone";
    assert_eq!(plan.describe(), expected);
    let report = reset.execute(plan).await.unwrap();
    let expected = ["stopped the fleet", "removed the daemon service (kinhin.service)"];
    assert_eq!(
        (&report.completed[..], report.left_behind.len()),
        (&expected.map(str::to_owned)[..], 0)
    );
    assert!(!daemon.status().await.running && !unit.exists());
    assert!(world.file("config.yaml").exists());
    daemon.end().await.unwrap();
}

/// Swift's daemon goes on with tokens and a config that the user has removed. This one waits for new ones, and a job never
/// ends without a word in the plan.
#[tokio::test]
async fn a_daemon_without_a_config_waits_for_a_new_setup() {
    let world = used();
    world.wait_for_jobs(1);
    let daemon = world.start().await;
    let is_one = |status: &FleetStatus| status.records.len() == 1;
    let id = daemon.until_status("an instance", is_one).await.records[0].id.clone();
    let reset = fresh(&world, Platform::Linux);
    let plan = reset.plan(ResetScope::Config).await.unwrap();
    assert_eq!(plan.notes(), [""; 0]);
    let text = plan.describe();
    for line in [
        "\n  stop the fleet (the running daemon): a job that runs by then ends with it\n",
        "\n  note: the daemon goes on without a fleet and waits for a new setup\n",
    ] {
        assert!(text.contains(line), "{text}");
    }
    world.outside.forge.register(&*id, true);
    let is_busy = |status: &FleetStatus| status.records.iter().any(|record| record.phase == VmPhase::Busy);
    daemon.until_status("a job", is_busy).await;
    let plan = reset.plan(ResetScope::Config).await.unwrap();
    assert!(plan.describe().contains("): 1 running job ends with it\n"));
    assert_eq!(plan.notes(), ["1 running job ends with the fleet"]);

    let report = reset.execute(plan).await.unwrap();
    assert_eq!(report.left_behind, [""; 0]);
    let host: HostInfoReply = ask(&daemon.client, RpcMethod::HostInfo).await;
    assert_eq!(
        (host.setup_complete, host.setup_problem),
        (false, Some(SetupProblem::ConfigMissing))
    );
    assert!(daemon.status().await.records.is_empty());
    // Which the next config is.
    world.configure(CONFIG);
    daemon.client.command(RpcMethod::ReloadConfig, None).await.unwrap();
    let host: HostInfoReply = ask(&daemon.client, RpcMethod::HostInfo).await;
    assert!(host.setup_complete);
    daemon.end().await.unwrap();
}

/// As Swift's does, which knows no `host_info` either.
#[tokio::test]
async fn a_daemon_that_keeps_its_config_is_said() {
    let world = used();
    let daemon = world.start().await;
    let mut reset = fresh(&world, Platform::Linux);
    // Of its own, because the daemon removes files too.
    let os = Arc::new(FaultyOs::new());
    reset.workshop.os = os.clone();
    let plan = reset.plan(ResetScope::Config).await.unwrap();
    // The config stays, so the daemon goes on with it.
    os.fail(Call::RemoveFile, 1, io::ErrorKind::PermissionDenied);
    let report = reset.execute(plan).await.unwrap();
    let left = &report.left_behind;
    assert!(left[0].starts_with("could not delete config.yaml: "), "{left:?}");
    assert!(
        left[1].starts_with("the daemon still has the old config and tokens in memory; "),
        "{left:?}"
    );
    assert_eq!(report.completed, ["stopped the fleet", "no stored tokens found"]);
    daemon.end().await.unwrap();
}

/// A daemon that answers `ping` and is gone after it.
struct GoneSoon(AtomicBool);

#[async_trait]
impl Connect for GoneSoon {
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        if self.0.swap(true, Ordering::SeqCst) {
            return Err(Error::ConnectionFailed {
                path: PathBuf::from("memory"),
                source: None,
            });
        }
        let (ours, theirs) = duplex(1024);
        tokio::spawn(async move {
            let (read, mut write) = split(theirs);
            BufReader::new(read).lines().next_line().await.unwrap();
            write.write_all(b"{\"id\":1,\"ok\":true}\n").await.unwrap();
        });
        Ok(Box::new(ours))
    }
}

#[tokio::test]
async fn a_fleet_that_does_not_stop_is_left_behind() {
    // Without a config there is no fleet to stop.
    let world = World::empty();
    let daemon = world.start().await;
    install(&world);
    let mut reset = fresh(&world, Platform::Linux);
    let report = run(&reset, ResetScope::Daemon).await;
    assert_eq!((report.completed.len(), report.left_behind.len()), (1, 0), "{report:?}");
    daemon.end().await.unwrap();

    install(&world);
    world.configure(CONFIG);
    reset.daemon = Client::over(Arc::new(GoneSoon(AtomicBool::new(false))));
    let report = run(&reset, ResetScope::Daemon).await;
    assert!(
        report.left_behind[0].starts_with("could not stop the fleet ("),
        "{report:?}"
    );

    // One that is gone has no config in memory either.
    reset.daemon = Client::over(Arc::new(GoneSoon(AtomicBool::new(false))));
    let report = run(&reset, ResetScope::Config).await;
    assert_eq!(report.left_behind.len(), 1, "{report:?}");
}
