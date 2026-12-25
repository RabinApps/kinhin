//! The `LaunchAgent`: `DaemonLaunchAgentTests`, `DaemonAgentEnvironmentTests` and `LaunchAgentEscapingTests`.

use std::path::Path;

use kinhin_core::paths::Platform;
use kinhin_daemon::{InstalledDaemon, ServiceError, ServiceHost, TartHome, service_binary};
use kinhin_domain::{BuildKind, CategorizedError, ErrorCategory};
use kinhin_testkit::command::Reply;
use kinhin_testkit::os::{Call, FaultyOs};
use plist::Value;

use crate::world::{BINARY, World, write};

const HEALTHY: &str = "gui/501/com.kinhin.daemon = {\n\tstate = running\n\tlast exit code = 0\n}";
const NO_TART_HOME: TartHome = TartHome::Configured(None);

/// A Mac on which the agent runs once it is loaded.
fn mac() -> World {
    let world = World::new(Platform::MacOs);
    world.runner.on("print", [Reply::says(HEALTHY)]);
    world
}

fn tart_home(path: &str) -> TartHome {
    TartHome::Configured(Some(path.to_owned()))
}

/// The agent's variables, by name.
fn variables(world: &World) -> Vec<(String, String)> {
    let root = Value::from_file(world.file()).unwrap();
    let variables = root.as_dictionary().unwrap().get("EnvironmentVariables");
    let variables = variables
        .into_iter()
        .flat_map(|variables| variables.as_dictionary().unwrap());
    variables
        .map(|(name, value)| (name.clone(), value.as_string().unwrap().to_owned()))
        .collect()
}

/// An agent of the user's with these variables.
fn agent_with(entries: &str) -> String {
    format!("<plist version=\"1.0\"><dict><key>EnvironmentVariables</key><dict>{entries}</dict></dict></plist>")
}

const TWO: &str = "<key>LANG</key><string>en_US.UTF-8</string><key>TART_HOME</key><string>/Volumes/Old/tart</string>";

#[tokio::test]
async fn an_install_replaces_the_agent_that_runs_and_checks_that_the_new_one_does() {
    let world = mac();
    assert!(world.service().carries_tart_home());
    world.install(BINARY, NO_TART_HOME).await.unwrap();

    let file = world.file().display().to_string();
    let expected = [
        format!("bootout gui/501 {file}"),
        format!("bootstrap gui/501 {file}"),
        "print gui/501/com.kinhin.daemon".to_owned(),
    ];
    assert_eq!(world.commands(), expected);
    assert!(world.runner.calls().iter().all(|call| call[0] == "/bin/launchctl"));
    assert!(world.logged("launchagent written to "));
}

/// The text is that of `Daemon.agentPlist`, with this program.
#[tokio::test]
async fn the_agent_is_the_one_swift_writes() {
    let world = mac();
    let logs = world.paths().logs();
    let (out, err) = (logs.join("daemon.out.log"), logs.join("daemon.err.log"));
    let text = |variables: &str| {
        format!(
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
<plist version=\"1.0\">
<dict>
    <key>Label</key>
    <string>com.kinhin.daemon</string>
    <key>ProgramArguments</key>
    <array>
        <string>{BINARY}</string>
        <string>daemon</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>{}</string>
    <key>StandardErrorPath</key>
    <string>{}</string>
{variables}</dict>
</plist>",
            out.display(),
            err.display()
        )
    };
    world.install(BINARY, NO_TART_HOME).await.unwrap();
    assert_eq!(std::fs::read_to_string(world.file()).unwrap(), text(""));

    world.install(BINARY, tart_home("/Volumes/S/tart")).await.unwrap();
    let variables = "    <key>EnvironmentVariables</key>
    <dict>
        <key>TART_HOME</key>
        <string>/Volumes/S/tart</string>
    </dict>
";
    assert_eq!(std::fs::read_to_string(world.file()).unwrap(), text(variables));
}

#[tokio::test]
async fn special_characters_survive_in_the_agent() {
    let world = mac();
    let path = "/Applications/R&D <\"tools\"> 'x' &amp;/kinhin";
    world.install(path, tart_home(path)).await.unwrap();
    let root = Value::from_file(world.file()).unwrap();
    let program = root.as_dictionary().unwrap().get("ProgramArguments").unwrap();
    assert_eq!(program.as_array().unwrap()[0].as_string(), Some(path));
    assert_eq!(variables(&world), [("TART_HOME".to_owned(), path.to_owned())]);
}

#[tokio::test]
async fn an_install_keeps_the_variables_that_the_config_does_not_decide() {
    let lang = ("LANG".to_owned(), "en_US.UTF-8".to_owned());
    let home = |path: &str| ("TART_HOME".to_owned(), path.to_owned());
    for (configured, expected) in [
        (NO_TART_HOME, vec![lang.clone()]),
        (
            tart_home("/Volumes/New/tart"),
            vec![lang.clone(), home("/Volumes/New/tart")],
        ),
        (TartHome::Unknown, vec![lang.clone(), home("/Volumes/Old/tart")]),
    ] {
        let world = mac();
        write(&world.file(), &agent_with(TWO));
        let removes = configured == NO_TART_HOME;
        world.install(BINARY, configured).await.unwrap();
        assert_eq!(variables(&world), expected);
        let text = "removing TART_HOME=/Volumes/Old/tart from the LaunchAgent: the config no longer sets it";
        assert_eq!(world.logged(text), removes);
    }
}

#[tokio::test]
async fn an_agent_that_cannot_be_read_loses_its_variables_and_the_log_says_so() {
    let world = mac();
    write(&world.file(), "not a plist");
    world.install(BINARY, TartHome::Unknown).await.unwrap();
    assert!(variables(&world).is_empty());
    assert!(world.logged("to keep its environment: "));

    let world = mac();
    write(&world.file(), &agent_with(TWO));
    world.os.fail(Call::Open, 1, std::io::ErrorKind::PermissionDenied);
    world.install(BINARY, TartHome::Unknown).await.unwrap();
    assert!(variables(&world).is_empty());
    assert!(world.logged("to keep its environment: "));

    // What is no text is not something to hand to a process.
    let world = mac();
    write(&world.file(), &agent_with("<key>N</key><integer>1</integer>"));
    world.install(BINARY, TartHome::Unknown).await.unwrap();
    assert!(variables(&world).is_empty());
}

#[tokio::test]
async fn an_old_daemon_that_does_not_go_is_not_built_over() {
    for (stderr, why) in [("I/O error\n", "I/O error"), ("", "exit 5")] {
        let world = mac();
        world.runner.on("bootout", [Reply::fails(5, stderr)]);
        let error = world.install(BINARY, NO_TART_HOME).await.unwrap_err();
        assert_eq!(
            error.to_string(),
            format!(
                "could not stop the running daemon (launchctl bootout failed: {why}) — run `launchctl bootout \
                 gui/$(id -u)/com.kinhin.daemon` and retry"
            )
        );
        // Nothing is loaded over the old daemon, and nothing looks installed that is not.
        assert!(!world.commands().iter().any(|command| command.starts_with("bootstrap")));
        assert!(!world.service().is_installed());
    }
}

#[tokio::test]
async fn a_failed_bootout_without_an_agent_is_fine() {
    let world = World::new(Platform::MacOs);
    world.runner.on("bootout", [Reply::fails(3, "No such process")]);
    world
        .runner
        .on("print", [Reply::fails(113, "not found"), Reply::says(HEALTHY)]);
    world.install(BINARY, NO_TART_HOME).await.unwrap();
    assert_eq!(world.commands().len(), 4);
}

#[tokio::test]
async fn launchd_can_refuse_the_agent() {
    let world = mac();
    world.runner.on(
        "bootstrap",
        [Reply::fails(5, "Bootstrap failed: 5: Input/output error")],
    );
    let error = world.install(BINARY, NO_TART_HOME).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "launchctl bootstrap failed: Bootstrap failed: 5: Input/output error"
    );
    assert_eq!(error.category(), ErrorCategory::Runtime);
    assert!(!world.service().is_installed());

    // With an agent from before, that one runs again.
    let world = mac();
    let old = agent_with(TWO);
    write(&world.file(), &old);
    world.runner.on("bootstrap", [Reply::fails(5, "no"), Reply::says("")]);
    world.install(BINARY, NO_TART_HOME).await.unwrap_err();
    assert_eq!(std::fs::read_to_string(world.file()).unwrap(), old);
    let commands = world.commands();
    let steps: Vec<_> = commands
        .iter()
        .map(|command| command.split(' ').next().unwrap())
        .collect();
    assert_eq!(steps, ["bootout", "bootstrap", "bootout", "bootstrap"]);
}

/// `testLaunchAgentHealthRequiresRunningStateAndZeroLastExitCode`
#[tokio::test]
async fn the_daemon_has_to_run_and_never_have_failed() {
    for healthy in [
        "state = running\nlast exit code = 0",
        "state = running\nlast exit code = 0: EX_OK",
        "state = running\nlast exit code = (never exited)",
        "state = running",
    ] {
        let world = World::new(Platform::MacOs);
        world.runner.on("print", [Reply::says(healthy)]);
        world.install(BINARY, NO_TART_HOME).await.unwrap();
    }
    // `launchctl print` lists the agent's variables, and the error reaches the terminal.
    let with_a_secret = "gui/501/com.kinhin.daemon = {\n\tstate = spawn scheduled\n\tenvironment = {\n\t\t\
                         OTEL_EXPORTER_OTLP_HEADERS => x-team=DECOY\n\t}\n\tlast exit code = 78: EX_CONFIG\n}";
    let nested = "state = waiting\nevents = {\n\tstate = running\n}";
    for (status, why) in [
        (
            Reply::says("state = waiting\nlast exit code = 0"),
            "state = waiting, last exit code = 0",
        ),
        (
            Reply::says("state = running\nlast exit code = 78"),
            "state = running, last exit code = 78",
        ),
        (
            Reply::says("state = running\nlast exit code = EX"),
            "state = running, last exit code = EX",
        ),
        (
            Reply::says(with_a_secret),
            "state = spawn scheduled, last exit code = 78: EX_CONFIG",
        ),
        (Reply::says(nested), "state = waiting"),
        (Reply::says(""), "launchctl did not report a running daemon"),
        (Reply::fails(113, "Could not find service\n"), "Could not find service"),
    ] {
        let world = World::new(Platform::MacOs);
        world.runner.on("print", [status]);
        let error = world.install(BINARY, NO_TART_HOME).await.unwrap_err();
        assert_eq!(
            error.to_string(),
            format!("launchctl bootstrapped the daemon but it is not healthy: {why}")
        );
    }
}

/// What a real launchd says right after `bootstrap`.
#[tokio::test(start_paused = true)]
async fn the_daemon_gets_time_to_start() {
    let starting = || Reply::says("state = xpcproxy\nlast exit code = (never exited)");
    let world = World::new(Platform::MacOs);
    let scheduled = Reply::says("state = spawn scheduled\nlast exit code = (never exited)");
    world
        .runner
        .on("print", [scheduled, starting(), starting(), Reply::says(HEALTHY)]);
    world.install(BINARY, NO_TART_HOME).await.unwrap();

    let world = World::new(Platform::MacOs);
    world.runner.on("print", [starting()]);
    let error = world.install(BINARY, NO_TART_HOME).await.unwrap_err();
    let why =
        "launchctl bootstrapped the daemon but it is not healthy: state = xpcproxy, last exit code = (never exited)";
    assert_eq!(error.to_string(), why);
}

#[tokio::test]
async fn without_launchctl_nothing_is_installed() {
    for step in ["bootout", "print", "bootstrap"] {
        let world = World::new(Platform::MacOs);
        world.runner.on(step, [Reply::Missing]);
        let error = world.install(BINARY, NO_TART_HOME).await.unwrap_err();
        assert!(matches!(error, ServiceError::Command(_)), "{error}");
    }
    let world = World::new(Platform::MacOs);
    world.runner.on("bootout", [Reply::fails(3, "")]);
    world.runner.on("print", [Reply::Missing]);
    assert!(world.install(BINARY, NO_TART_HOME).await.is_err());
}

#[tokio::test]
async fn an_agent_that_cannot_be_written_is_not_loaded() {
    let world = mac();
    world.os.fail(Call::CreateDir, 1, std::io::ErrorKind::PermissionDenied);
    let error = world.install(BINARY, NO_TART_HOME).await.unwrap_err();
    assert!(matches!(error, ServiceError::File { .. }), "{error}");
    assert!(world.commands().is_empty());
}

#[tokio::test]
async fn an_uninstall_stops_the_agent_in_both_ways_and_removes_it() {
    let world = mac();
    world.install(BINARY, NO_TART_HOME).await.unwrap();
    world.uninstall().await.unwrap();
    assert!(!world.service().is_installed());
    let file = world.file().display().to_string();
    assert_eq!(
        world.commands()[3..],
        [format!("bootout gui/501 {file}"), format!("unload {file}")]
    );
}

#[tokio::test]
async fn an_uninstall_without_launchctl_still_removes_the_agent() {
    let world = mac();
    write(&world.file(), &agent_with(""));
    world.runner.on("bootout", [Reply::Missing]);
    world.runner.on("unload", [Reply::Missing]);
    world.uninstall().await.unwrap();
    assert!(!world.service().is_installed());
    assert!(world.logged("launchctl bootout failed: ") && !world.logged("launchctl unload"));

    // Any other reason is worth a line.
    let world = mac();
    world.runner.on("unload", [Reply::Hangs]);
    let cancel = tokio_util::sync::CancellationToken::new();
    cancel.cancel();
    world.service().uninstall(&cancel).await.unwrap();
    assert!(world.logged("could not run launchctl unload (cancelled); removing the plist anyway"));
}

#[test]
fn a_test_can_move_the_agents() {
    let world = mac();
    let moved = world.folder.path().join("agents");
    write(&moved.join("com.kinhin.daemon.plist"), &agent_with(""));
    let is_installed = |folder: &Path| {
        let host = ServiceHost {
            launch_agents: Some(folder.into()),
            ..world.host()
        };
        InstalledDaemon::new(host).is_installed()
    };
    assert!(is_installed(&moved));
    // An empty one counts as none.
    assert!(!is_installed(Path::new("")));
}

#[test]
fn only_a_program_that_stays_can_be_a_service() {
    let os = FaultyOs::new();
    os.report_read_only_volumes();
    let binary = |platform, build, path: &str| service_binary(&os, platform, build, Path::new(path));
    let (mac, linux) = (Platform::MacOs, Platform::Linux);

    // A read-only store on Linux, such as that of Nix, is there to stay.
    assert_eq!(binary(linux, BuildKind::Release, BINARY).unwrap(), BINARY);
    for (platform, build, path, why) in [
        (
            linux,
            BuildKind::Release,
            "/root/.npm/_npx/1/kinhin",
            "refusing to install a daemon from the npx cache (/root/.npm/_npx/1/kinhin), which npm may delete; install \
             kinhin first (npx kinhin, or npm i -g @kinhin/cli)",
        ),
        (
            Platform::Windows,
            BuildKind::Release,
            r"C:\npm\_npx\1\kinhin.exe",
            r"refusing to install a daemon from the npx cache (C:\npm\_npx\1\kinhin.exe), which npm may delete; install kinhin first (npx kinhin, or npm i -g @kinhin/cli)",
        ),
        (
            linux,
            BuildKind::Debug,
            BINARY,
            "refusing to install a systemd user unit for a debug build (/usr/local/bin/kinhin); install a release build",
        ),
        (
            mac,
            BuildKind::Debug,
            BINARY,
            "refusing to install a LaunchAgent for a debug build (/usr/local/bin/kinhin); install a release build",
        ),
        (
            Platform::Windows,
            BuildKind::Debug,
            BINARY,
            "refusing to install a scheduled task for a debug build (/usr/local/bin/kinhin); install a release build",
        ),
        (
            mac,
            BuildKind::Release,
            env!("CARGO_MANIFEST_DIR"),
            concat!(
                "refusing to install a daemon from a read-only volume (",
                env!("CARGO_MANIFEST_DIR"),
                "), such as a disk image; move kinhin.app to Applications, open it from there and try again"
            ),
        ),
    ] {
        let error = binary(platform, build, path).unwrap_err();
        assert_eq!(error.to_string(), why);
        assert_eq!(error.category(), ErrorCategory::Other);
    }
    // A volume that does not say.
    os.fail(Call::IsReadOnlyVolume, 1, std::io::ErrorKind::NotFound);
    assert!(binary(mac, BuildKind::Release, BINARY).is_ok());
}
