//! `daemon install`, `restart` and `uninstall`, with a scripted `launchctl` and `systemctl` and a home of their own.

use std::io;
use std::path::PathBuf;
use std::sync::Arc;

use kinhin_core::paths::Platform;
use kinhin_domain::BuildKind;
use kinhin_testkit::command::Reply as Ran;
use serde_json::{Value, json};
use tokio::sync::mpsc::unbounded_channel;

use crate::start::{ACCOUNT, DOCKER, status};
use crate::world::{Outcome, Reply, Script, World, give_task_scheduler, task};

/// A user with a release build.
fn user(platform: Platform) -> World {
    World {
        platform,
        build: BuildKind::Release,
        ..World::new()
    }
}

/// One whose daemon answers.
fn with_a_daemon(platform: Platform, daemon: &Arc<Script>) -> World {
    let world = World {
        daemon: Some(daemon.clone()),
        ..user(platform)
    };
    std::fs::create_dir_all(world.support()).unwrap();
    let file = unit(&world);
    std::fs::create_dir_all(file.parent().unwrap()).unwrap();
    std::fs::write(file, "installed").unwrap();
    world
}

fn answers(version: Option<&str>) -> Arc<Script> {
    Script::new(&[
        ("status", Ok(Some(status(true, false)))),
        ("ping", Ok(Some(json!({"pong": true, "version": version})))),
    ])
}

fn unit(world: &World) -> PathBuf {
    world.folder.path().join("home/.config/systemd/user/kinhin.service")
}

fn agent(world: &World) -> PathBuf {
    let folder = world.folder.path().join("home/Library/LaunchAgents");
    folder.join("com.kinhin.daemon.plist")
}

fn outcome(code: u8, stdout: &str, stderr: &str) -> Outcome {
    Outcome {
        code,
        stdout: stdout.to_owned(),
        stderr: stderr.to_owned(),
    }
}

#[tokio::test]
async fn linux_gets_a_unit() {
    let world = user(Platform::Linux);
    let installed = world.run(&["daemon", "install"]).await;
    let text = "daemon installed and started\nto keep it running after you log out: loginctl enable-linger\n";
    assert_eq!(installed, outcome(0, text, ""));
    let written = std::fs::read_to_string(unit(&world)).unwrap();
    assert!(
        written.contains("ExecStart=\"/usr/local/bin/kinhin\" daemon\n"),
        "{written}"
    );
    // The log is in the terminal, not in the file of the daemon.
    assert!(world.log.text().contains(" [info] [daemon] systemd unit written to "));
    assert!(!world.support().join("logs").exists());

    let uninstalled = world.run(&["daemon", "uninstall"]).await;
    assert_eq!(uninstalled, outcome(0, "daemon uninstalled\n", ""));
    assert!(!unit(&world).exists());
}

#[tokio::test]
async fn a_mac_gets_an_agent_with_the_tart_home_of_the_config() {
    let world = user(Platform::MacOs);
    world.runner.on("print", [Ran::says("state = running")]);
    world.write(
        "config.yaml",
        &format!("{ACCOUNT}{DOCKER}tart_home: /Volumes/Storage/tart\n"),
    );
    let installed = world.run(&["daemon", "install"]).await;
    assert_eq!(installed, outcome(0, "daemon installed and started\n", ""));
    let has_tart_home = || {
        std::fs::read_to_string(agent(&world))
            .unwrap()
            .contains("/Volumes/Storage/tart")
    };
    assert!(has_tart_home());

    // A config that is wrong says nothing about it.
    world.write("config.yaml", "tart_home: [\n");
    let installed = world.run(&["daemon", "install"]).await;
    assert_eq!((installed.code, has_tart_home()), (0, true));
    let warning = "warning: config not read for the LaunchAgent environment (";
    assert!(installed.stderr.starts_with(warning), "{installed:?}");
    assert!(
        installed.stderr.ends_with("); keeping its variables\n"),
        "{installed:?}"
    );

    let uninstalled = world.run(&["daemon", "uninstall"]).await;
    assert_eq!((uninstalled.code, agent(&world).exists()), (0, false));
}

#[tokio::test]
async fn windows_gets_a_task() {
    let refused: Reply = Err("not ready");
    let ready: Reply = Ok(Some(json!({"pong": true, "version": "9.9.9"})));
    let daemon = Script::new(&[
        ("ping", refused),
        ("ping", ready),
        ("status", Ok(Some(status(true, false)))),
    ]);
    let mut world = World {
        daemon: Some(daemon.clone()),
        ..user(Platform::Windows)
    };
    give_task_scheduler(&mut world);
    world.set("NO_PROXY", "localhost");

    let installed = world.run(&["daemon", "install"]).await;
    assert_eq!(installed, outcome(0, "daemon installed and started\n", ""));
    let settings: Value = serde_json::from_slice(&std::fs::read(task(&world)).unwrap()).unwrap();
    let environment = json!({"KINHIN_SUPPORT_DIR": world.support(), "NO_PROXY": "localhost"});
    assert_eq!(settings["environment"], environment);

    let restarted = world.run(&["daemon", "restart"]).await;
    assert_eq!(restarted, outcome(0, "daemon restarted (version 9.9.9)\n", ""));
    let uninstalled = world.run(&["daemon", "uninstall"]).await;
    assert_eq!(uninstalled, outcome(0, "daemon uninstalled\n", ""));
    assert!(!task(&world).exists());
    assert_eq!(
        daemon.calls(),
        [
            "shutdown", "status", "drain", "status", "status", "shutdown", "shutdown"
        ]
    );
}

#[tokio::test]
async fn a_program_that_must_not_be_a_service_is_a_wrong_command_line() {
    let mut world = World {
        build: BuildKind::Debug,
        ..user(Platform::Linux)
    };
    let refused = world.run(&["daemon", "install"]).await;
    let text = "kinhin: refusing to install a systemd user unit for a debug build (/usr/local/bin/kinhin); \
                install a release build\n";
    assert_eq!(refused, outcome(2, "", text));

    world.executable = Arc::new(|| Err(io::ErrorKind::NotFound.into()));
    let unknown = world.run(&["daemon", "install"]).await;
    let text = "kinhin: could not determine the kinhin executable path; reinstall using an absolute binary path\n";
    assert_eq!(unknown, outcome(4, "", text));
    assert!(world.runner.calls().is_empty() && !unit(&world).exists());
}

#[tokio::test]
async fn a_service_that_does_not_start_is_a_failure_of_the_runtime() {
    let world = user(Platform::Linux);
    world.runner.on("restart", [Ran::fails(1, "Unit not found.")]);
    let failed = world.run(&["daemon", "install"]).await;
    let text = "kinhin: systemd did not start the daemon: systemctl --user restart kinhin.service: Unit not \
                found.\n";
    assert_eq!(failed, outcome(4, "", text));
}

#[tokio::test]
async fn a_unit_that_cannot_be_removed_is_a_failure() {
    let world = user(Platform::Linux);
    // A folder in its place.
    std::fs::create_dir_all(unit(&world)).unwrap();
    let failed = world.run(&["daemon", "uninstall"]).await;
    assert_eq!(failed.code, 1);
    assert!(failed.stderr.starts_with("kinhin: could not change "), "{failed:?}");
}

#[tokio::test]
async fn a_restart_says_which_version_runs_now() {
    for (version, text) in [
        (Some("2.0.0"), "daemon restarted (version 2.0.0)\n"),
        (None, "daemon restarted\n"),
    ] {
        let daemon = answers(version);
        let world = with_a_daemon(Platform::Linux, &daemon);
        assert_eq!(world.run(&["daemon", "restart"]).await, outcome(0, text, ""));
        assert_eq!(daemon.calls(), ["status", "drain", "status", "status"]);
    }
    let daemon = answers(None);
    let world = with_a_daemon(Platform::Linux, &daemon);
    let forced = world.run(&["daemon", "restart", "--force"]).await;
    assert_eq!(forced.code, 0);
    assert_eq!(daemon.calls(), ["status", "status"], "it does not wait");
}

#[tokio::test]
async fn without_a_service_a_restart_needs_attention() {
    let failed = user(Platform::Linux).run(&["daemon", "restart"]).await;
    let text = "kinhin: no daemon is installed — run `kinhin daemon install`\n";
    assert_eq!(failed, outcome(1, "", text));
}

/// Ctrl-C, `kill` and a terminal that is closed lift the drain.
#[tokio::test]
async fn a_restart_that_is_interrupted_puts_the_fleet_back_to_work() {
    let mut starting = status(true, false);
    starting["records"] = json!([{"id": "kinhin-1", "phase": "booting", "createdAt": 0.0, "updatedAt": 0.0}]);
    let daemon = Script::new(&[("status", Ok(Some(starting)))]);
    let world = with_a_daemon(Platform::Linux, &daemon);
    let (interrupt, interrupts) = unbounded_channel();
    *world.interrupts.lock().unwrap() = Some(interrupts);
    let (outcome_, ()) = tokio::join!(world.run(&["daemon", "restart"]), async {
        while !daemon.calls().contains(&"drain".to_owned()) {
            tokio::task::yield_now().await;
        }
        interrupt.send(()).unwrap();
    });
    let text = "cancelled — in-progress work was cleaned up\n";
    assert_eq!(outcome_, outcome(130, "", text));
    assert_eq!(daemon.calls().last().unwrap(), "undrain");
    assert!(world.runner.calls().is_empty());
}

#[tokio::test]
async fn a_second_interrupt_does_not_wait() {
    let world = with_a_daemon(Platform::Linux, &answers(None));
    world.runner.on("restart", [Ran::Hangs]);
    let (interrupt, interrupts) = unbounded_channel();
    *world.interrupts.lock().unwrap() = Some(interrupts);
    let (abandoned, ()) = tokio::join!(world.run(&["daemon", "restart"]), async {
        while world.runner.calls().is_empty() {
            tokio::task::yield_now().await;
        }
        interrupt.send(()).unwrap();
        interrupt.send(()).unwrap();
    });
    assert_eq!(abandoned, outcome(130, "", ""));
}
