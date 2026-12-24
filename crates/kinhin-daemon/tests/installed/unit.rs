//! The systemd unit: `SystemdUnitTests`.

use std::io::ErrorKind;
use std::path::Path;

use kinhin_core::paths::Platform;
use kinhin_daemon::{InstalledDaemon, ServiceError, ServiceHost, TartHome};
use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_testkit::command::Reply;
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;

use crate::world::{BINARY, World, write};

fn linux() -> World {
    World::new(Platform::Linux)
}

/// The text is that of `Daemon.systemdUnit`, with this program.
const UNIT: &str = "[Unit]
Description=kinhin CI runner fleet
Wants=network-online.target
After=network-online.target

[Service]
ExecStart=\"/usr/local/bin/kinhin-rs\" daemon
Restart=always
RestartSec=5
KillMode=process

[Install]
WantedBy=default.target
";

#[tokio::test]
async fn an_install_writes_the_unit_and_restarts_it() {
    let world = linux();
    assert!(!world.service().is_installed() && !world.service().carries_tart_home());

    world.install(BINARY, TartHome::Unknown).await.unwrap();

    assert!(world.service().is_installed());
    assert_eq!(std::fs::read_to_string(world.file()).unwrap(), UNIT);
    let expected = [
        "--user daemon-reload",
        "--user enable kinhin.service",
        "--user restart kinhin.service",
    ];
    assert_eq!(world.commands(), expected);
    // `env` would look through the PATH of the caller.
    assert!(
        world
            .runner
            .calls()
            .iter()
            .all(|call| call[0].ends_with("systemctl") && call[0] != "systemctl")
    );
    assert!(world.logged("systemd unit written to "));
}

#[tokio::test]
async fn an_installed_program_keeps_its_spaces_percent_and_dollar_signs() {
    let world = linux();
    let path = "/home/me/my tools/100%/$bin/kinhin";
    world.install(path, TartHome::Unknown).await.unwrap();
    let unit = std::fs::read_to_string(world.file()).unwrap();
    assert!(
        unit.contains("ExecStart=\"/home/me/my tools/100%%/$bin/kinhin\" daemon\n"),
        "{unit}"
    );
}

/// A line break in the path would make the rest of it settings of the unit.
#[tokio::test]
async fn a_path_that_would_add_settings_is_refused_before_anything_runs() {
    for path in [
        "/opt/a\nExecStartPre=/tmp/evil\n/kinhin",
        "/opt/a\rb/kinhin",
        "/opt/a\u{1b}b/kinhin",
        "/opt/a\"b/kinhin",
        "/opt/a'b/kinhin",
        "/opt/a\\b/kinhin",
    ] {
        let world = linux();
        let error = world.install(path, TartHome::Unknown).await.unwrap_err();
        assert!(
            matches!(&error, ServiceError::UnusablePath(refused) if refused == path),
            "{error}"
        );
        assert_eq!(error.category(), ErrorCategory::Runtime);
        assert!(world.commands().is_empty() && !world.service().is_installed());
    }
}

#[tokio::test]
async fn a_step_that_fails_ends_the_install_and_says_why() {
    let world = linux();
    world
        .runner
        .on("enable", [Reply::fails(1, "Failed to connect to bus\n")]);
    let error = world.install(BINARY, TartHome::Unknown).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "launchctl bootstrapped the daemon but it is not healthy: systemctl --user enable kinhin.service: Failed to \
         connect to bus"
    );
    // Swift leaves the unit there, and the daemon looks installed.
    assert!(!world.service().is_installed());
    let expected = ["--user disable --now kinhin.service", "--user daemon-reload"];
    assert_eq!(world.commands()[2..], expected);
    assert!(world.logged("the service is as it was before"));

    let world = linux();
    world.runner.on("daemon-reload", [Reply::Missing]);
    let error = world.install(BINARY, TartHome::Unknown).await.unwrap_err();
    assert!(error.to_string().starts_with("Failed to launch process: "), "{error}");
    assert_eq!(error.category(), ErrorCategory::Runtime);
}

#[tokio::test]
async fn a_unit_that_cannot_be_written_or_removed_is_an_error() {
    let world = linux();
    world.os.fail(Call::Rename, 1, ErrorKind::StorageFull);
    let error = world.install(BINARY, TartHome::Unknown).await.unwrap_err();
    let file = world.file().display().to_string();
    assert!(
        error.to_string().starts_with(&format!("could not change {file}: ")),
        "{error}"
    );
    assert_eq!(error.category(), ErrorCategory::Other);
    assert!(world.commands().is_empty());

    world.install(BINARY, TartHome::Unknown).await.unwrap();
    world.os.fail(Call::RemoveFile, 1, ErrorKind::PermissionDenied);
    let error = world.uninstall().await.unwrap_err();
    assert!(matches!(error, ServiceError::File { .. }), "{error}");
    assert!(world.service().is_installed());
}

#[tokio::test]
async fn an_uninstall_stops_the_daemon_and_removes_the_unit() {
    let world = linux();
    world.install(BINARY, TartHome::Unknown).await.unwrap();
    world.uninstall().await.unwrap();
    assert!(!world.service().is_installed());
    let expected = ["--user disable --now kinhin.service", "--user daemon-reload"];
    assert_eq!(world.commands()[3..], expected);
    // There is nothing to remove, and nothing to stop.
    world.runner.on("disable", [Reply::fails(1, "not loaded")]);
    world.uninstall().await.unwrap();
    assert!(!world.logged("failed"));
}

/// The file goes even where no systemd answers.
#[tokio::test]
async fn an_uninstall_without_systemctl_still_removes_the_unit() {
    let world = linux();
    write(&world.file(), UNIT);
    world.runner.on("--user", [Reply::Missing]);
    world.uninstall().await.unwrap();
    assert!(!world.service().is_installed());
    assert!(world.logged("systemctl disable failed: ") && world.logged("systemctl daemon-reload failed: "));
}

#[tokio::test]
async fn a_cancelled_install_says_that_it_was_cancelled() {
    let world = linux();
    world.runner.on("restart", [Reply::Hangs]);
    let cancel = CancellationToken::new();
    cancel.cancel();
    let result = world.service().install(BINARY, TartHome::Unknown, &cancel).await;
    assert!(matches!(result, Err(ServiceError::Cancelled)));
    // Taking it back is not cancelled with it.
    assert!(!world.service().is_installed());
}

/// Someone upgrades, and the new program does not work.
#[tokio::test]
async fn a_failed_install_gives_the_old_unit_back() {
    let world = linux();
    world.install("/opt/old/kinhin", TartHome::Unknown).await.unwrap();
    let old = std::fs::read_to_string(world.file()).unwrap();
    world.runner.on("restart", [Reply::fails(1, "no such program")]);
    world.install(BINARY, TartHome::Unknown).await.unwrap_err();
    assert_eq!(std::fs::read_to_string(world.file()).unwrap(), old);
    let commands = world.commands();
    let expected = ["--user daemon-reload", "--user start kinhin.service"];
    assert_eq!(commands[commands.len() - 2..], expected);

    // The disk is full by then. The reason of the install is still what the user gets.
    world.runner.on("restart", [Reply::fails(1, "no such program")]);
    world.os.fail(Call::Rename, 2, ErrorKind::StorageFull);
    let error = world.install(BINARY, TartHome::Unknown).await.unwrap_err();
    assert!(error.to_string().contains("no such program"), "{error}");
    assert!(world.logged("could not be taken back: could not change "));
}

#[tokio::test]
async fn what_cannot_be_read_cannot_be_given_back() {
    let world = linux();
    // More than any unit has.
    write(&world.file(), &"#".repeat(2 * 1024 * 1024));
    world.runner.on("restart", [Reply::fails(1, "no such program")]);
    world.install(BINARY, TartHome::Unknown).await.unwrap_err();
    assert!(world.service().is_installed());
    assert!(world.logged("could not be read, so the new one stays"));
}

/// `SystemdUnitTests.testUnitPathFollowsXDGConfigHome`
#[test]
fn the_unit_follows_xdg_config_home() {
    let world = linux();
    let is_installed = |config: &Path| {
        let host = ServiceHost {
            xdg_config_home: Some(config.into()),
            ..world.host()
        };
        InstalledDaemon::new(host).unwrap().is_installed()
    };
    let config = world.folder.path().join("cfg");
    write(&config.join("systemd/user/kinhin.service"), UNIT);
    assert!(is_installed(&config));
    // A relative one does not count.
    assert!(!is_installed(Path::new("cfg")));
}

#[test]
fn windows_has_no_service_yet() {
    let refused = InstalledDaemon::new(World::new(Platform::Windows).host());
    let error = refused.err().unwrap();
    assert!(
        error
            .to_string()
            .starts_with("kinhin cannot run as a service on Windows yet")
    );
    assert_eq!(error.category(), ErrorCategory::Runtime);
}
