//! The task on Windows, with a `schtasks` and a `whoami` that a test scripts. The clock is paused, so no wait takes real
//! time.

use std::io::ErrorKind;
use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_core::paths::Platform;
use kinhin_daemon::{
    Client, Connect, DaemonLock, Error, InstalledDaemon, Patience, ServiceError, ServiceHost, Stream, TartHome,
    lock_path, service_variables,
};
use kinhin_domain::{CategorizedError, ErrorCategory, ShellResult};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::Call;
use serde_json::{Value, json};
use tokio_util::sync::CancellationToken;

use crate::daemon::{Address, FakeDaemon, Nobody, client, fleet, with_tasks};
use crate::restart::FarFuture;
use crate::world::{World, write};

const USER: &str = "S-1-5-21-1-2-1001";
const TASK: &str = "kinhin-daemon-S-1-5-21-1-2-1001";
const DRAIN: Duration = Duration::from_secs(30);

/// A user with kinhin and its launcher.
fn windows() -> World {
    let world = World::new(Platform::Windows);
    let who = Reply::says(format!("\"pc\\me\",\"{USER}\"\r\n"));
    world.runner.on("/user", [who]);
    write(&launcher(&world), "");
    world
}

fn program(world: &World) -> String {
    let program = world.folder.path().join("program").join("kinhin.exe");
    program.to_str().unwrap().to_owned()
}

fn launcher(world: &World) -> PathBuf {
    world.folder.path().join("program").join("kinhin-background.exe")
}

/// The same, with the task of an earlier install.
fn installed() -> World {
    let world = windows();
    let settings = json!({"program": program(&world), "environment": {"DOCKER_HOST": "tcp://own", "PATH": "no"}});
    write(&world.file(), &settings.to_string());
    world
}

/// What `schtasks` says about a task: that it runs, or how it ended.
fn row(result: i64) -> Reply {
    Reply::says(format!(
        "\r\n\"PC\",\"\\kinhin\",\"N/A\",\"Bereit\",\"Nur interaktiv\",\"24.12.\",\"{result}\",\"me\"\r\n"
    ))
}

fn running(times: usize) -> impl Iterator<Item = Reply> {
    std::iter::repeat_with(|| row(267_009)).take(times)
}

/// What was done, without the questions.
fn steps(world: &World) -> Vec<String> {
    let calls = world.runner.calls();
    let is_step = |call: &&Vec<String>| !["/user", "/Query"].contains(&call[1].as_str());
    calls.iter().filter(is_step).map(|call| call[1..].join(" ")).collect()
}

fn create(world: &World) -> String {
    let file = world.file().with_file_name("daemon-task.xml");
    format!("/Create /TN {TASK} /XML {} /F", file.display())
}

fn of_task(step: &str) -> String {
    format!("{step} /TN {TASK}")
}

async fn install(world: &World) -> Result<(), ServiceError> {
    world.install(&program(world), TartHome::Unknown).await
}

/// A daemon that starts to listen after this many attempts to reach it.
struct Later(AtomicUsize, Arc<FakeDaemon>);

#[async_trait]
impl Connect for Later {
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        let left = self
            .0
            .fetch_update(Ordering::Relaxed, Ordering::Relaxed, |left| left.checked_sub(1));
        if left.is_ok() {
            return Nobody.connect().await;
        }
        Address(self.1.clone()).connect().await
    }
}

/// One that is new: nobody answers before the install, when it is asked to end, and at the first look at it.
fn starting() -> Client {
    Client::over(Arc::new(Later(3.into(), Arc::new(FakeDaemon::new([])))))
}

#[tokio::test(start_paused = true)]
async fn an_install_registers_the_task_and_starts_it() {
    let mut world = windows();
    world.daemon = starting();
    assert!(!world.service().is_installed() && !world.service().carries_tart_home());
    // So that the file can be read here.
    let file = world.file().with_file_name("daemon-task.xml");
    world
        .os
        .fail_for(&file, Call::RemoveFile, 1, ErrorKind::PermissionDenied);

    install(&world).await.unwrap();

    assert!(world.service().is_installed());
    assert_eq!(steps(&world), [of_task("/End"), create(&world), of_task("/Run")]);
    // Never one that lies in the PATH.
    let folder = PathBuf::from("windows").join("System32");
    for call in world.runner.calls() {
        let program = PathBuf::from(&call[0]);
        assert_eq!(program.parent(), Some(folder.as_path()));
    }
    let settings: Value = serde_json::from_slice(&std::fs::read(world.file()).unwrap()).unwrap();
    assert_eq!(settings, json!({"program": program(&world), "environment": {}}));

    assert!(world.logged("could not remove "));
    let bytes = std::fs::read(&file).unwrap();
    let units: Vec<_> = bytes
        .chunks(2)
        .map(|pair| u16::from_le_bytes([pair[0], pair[1]]))
        .collect();
    let text = String::from_utf16(&units).unwrap();
    assert!(text.starts_with("\u{feff}<?xml version=\"1.0\" encoding=\"UTF-16\"?>"));
    for part in [
        format!("<LogonTrigger>\n      <Enabled>true</Enabled>\n      <UserId>{USER}</UserId>"),
        "<LogonType>InteractiveToken</LogonType>".to_owned(),
        "<RunLevel>LeastPrivilege</RunLevel>".to_owned(),
        "<ExecutionTimeLimit>PT0S</ExecutionTimeLimit>".to_owned(),
        "<DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>".to_owned(),
        "<StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>".to_owned(),
        format!("<Command>{}</Command>", launcher(&world).display()),
        format!("<Arguments>\"{}\"</Arguments>", world.file().display()),
    ] {
        assert!(text.contains(&part), "{part} is not in {text}");
    }
}

#[tokio::test(start_paused = true)]
async fn special_characters_survive_in_the_task() {
    let mut world = windows();
    world.daemon = starting();
    let folder = world.folder.path().join("R&D 'x'");
    write(&folder.join("kinhin-background.exe"), "");
    let file = world.file().with_file_name("daemon-task.xml");
    world
        .os
        .fail_for(&file, Call::RemoveFile, 1, ErrorKind::PermissionDenied);
    let program = folder.join("kinhin.exe");
    world
        .install(program.to_str().unwrap(), TartHome::Unknown)
        .await
        .unwrap();
    let bytes = std::fs::read(&file).unwrap();
    let text: String = bytes
        .iter()
        .filter(|byte| **byte != 0)
        .map(|byte| char::from(*byte))
        .collect();
    assert!(text.contains("R&amp;D &apos;x&apos;"), "{text}");
}

#[tokio::test(start_paused = true)]
async fn installing_again_asks_the_old_daemon_to_end_and_keeps_its_variables() {
    let mut world = installed();
    let daemon = Arc::new(FakeDaemon::new([]));
    world.daemon = client(&daemon);
    world.runner.on("/V", running(2).chain([row(0)]));
    let variables = [
        ("Http_Proxy", "http://proxy:8080"),
        ("HTTPS_PROXY", "http://me:secret@proxy:8080/"),
        ("KINHIN_SUPPORT_DIR", "relative"),
        ("KINHIN_GITHUB_TOKEN", "secret"),
        ("NO_PROXY", ""),
        ("DOCKER_CONTEXT", "two\nlines"),
    ];
    world.environment = variables
        .map(|(name, value)| (name.to_owned(), value.to_owned()))
        .into();

    install(&world).await.unwrap();

    assert_eq!(daemon.sent(), ["shutdown"]);
    assert_eq!(steps(&world), [create(&world), of_task("/Run")], "nothing is cut short");
    assert!(!world.file().with_file_name("daemon-task.xml").exists());
    let expected = [
        ("DOCKER_HOST", "tcp://own".to_owned()),
        ("HTTP_PROXY", "http://proxy:8080".to_owned()),
        (
            "KINHIN_SUPPORT_DIR",
            world.paths().support().to_str().unwrap().to_owned(),
        ),
    ];
    let expected = expected.map(|(name, value)| (name.to_owned(), value));
    assert_eq!(service_variables(&world.file()).unwrap(), expected.into());
    assert!(world.logged("HTTPS_PROXY holds a credential, so the daemon does not get it"));
    write(&world.file(), "{");
    service_variables(&world.file()).unwrap_err();
    std::fs::remove_file(world.file()).unwrap();
    service_variables(&world.file()).unwrap_err();
}

#[tokio::test(start_paused = true)]
async fn what_cannot_work_is_refused_before_anything_changes() {
    let mut world = windows();
    let text = |refused: Result<(), ServiceError>| {
        let error = refused.unwrap_err();
        assert_eq!(error.category(), ErrorCategory::Runtime);
        error.to_string()
    };
    for name in ["50%", "$(Arg0)"] {
        let folder = world.folder.path().join(name);
        write(&folder.join("kinhin-background.exe"), "");
        let program = folder.join("kinhin.exe");
        let refused = world.install(program.to_str().unwrap(), TartHome::Unknown).await;
        assert!(text(refused).starts_with("the Task Scheduler cannot use a path with quotes"));
    }
    let refused = world.install("nowhere/kinhin.exe", TartHome::Unknown).await;
    let missing = PathBuf::from("nowhere")
        .join("kinhin-background.exe")
        .display()
        .to_string();
    assert!(text(refused).starts_with(&format!("{missing} is missing")));
    // One in a terminal.
    world.daemon = client(&Arc::new(FakeDaemon::new([])));
    assert!(text(install(&world).await).starts_with("a daemon runs already that is not installed"));
    assert!(world.runner.calls().is_empty());

    let nameless = World::new(Platform::Windows);
    write(&launcher(&nameless), "");
    assert!(text(install(&nameless).await).starts_with("Windows did not say who you are"));
    for world in [world, nameless] {
        assert_eq!((steps(&world), world.service().is_installed()), (vec![], false));
    }
}

/// Without a daemon that listens, `/End` is all there is.
#[tokio::test(start_paused = true)]
async fn a_step_that_fails_takes_the_install_back() {
    for step in ["/Create", "/Run"] {
        let world = windows();
        world.runner.on(step, [Reply::fails(1, "ERROR: Access is denied.")]);
        let error = install(&world).await.unwrap_err();
        let expected = format!("the Task Scheduler does not run the daemon: schtasks {step}: ERROR: Access is denied.");
        assert_eq!(error.to_string(), expected);
        assert!(!world.service().is_installed());
        assert_eq!(steps(&world).last(), Some(&format!("/Delete /TN {TASK} /F")));
        assert!(world.logged("the install failed, and the service is as it was before"));
    }
    let world = windows();
    let file = world.file().with_file_name("daemon-task.xml");
    // It is written beside its place first.
    let folder = world.paths().support().to_owned();
    let blocked = file.clone();
    world.os.before_for(&world.file(), Call::Metadata, 2, move || {
        std::fs::create_dir_all(blocked).unwrap();
    });
    let error = install(&world).await.unwrap_err();
    assert!(
        error
            .to_string()
            .starts_with(&format!("could not change {}: ", file.display())),
        "{error}"
    );
    assert!(!world.service().is_installed() && folder.exists());
}

#[tokio::test(start_paused = true)]
async fn a_failed_install_gives_the_old_task_back() {
    let world = installed();
    let before = std::fs::read(world.file()).unwrap();
    world.runner.on("/Create", [Reply::fails(1, "no"), Reply::says("")]);
    install(&world).await.unwrap_err();
    assert_eq!(std::fs::read(world.file()).unwrap(), before);
    assert_eq!(steps(&world).last(), Some(&of_task("/Run")));

    // Such a file was no settings, so there is nothing to start.
    write(&world.file(), "{");
    world.runner.on("/Run", [Reply::Missing]);
    let error = install(&world).await.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Runtime);
    assert_eq!(std::fs::read(world.file()).unwrap(), b"{");
    assert!(world.logged("the old daemon could not be started again: could not change "));
}

#[tokio::test(start_paused = true)]
async fn a_daemon_that_does_not_come_up_fails_the_install() {
    let world = windows();
    let error = install(&world).await.unwrap_err();
    let expected = "the Task Scheduler does not run the daemon: the task was started, but no daemon answers";
    assert_eq!(error.to_string(), expected);
    let log = world.paths().logs().join("kinhin.log");
    write(&log, "2026-12-24T00:00:00Z [error] [daemon] no space\n");
    let error = install(&world).await.unwrap_err();
    assert_eq!(
        error.to_string(),
        format!("{expected}. The last daemon error: [daemon] no space")
    );
    assert!(!world.service().is_installed());

    // One that waits for a forge has its lock.
    let _lock = DaemonLock::acquire(&*world.os, &lock_path(&world.paths())).unwrap();
    install(&world).await.unwrap();
    assert!(world.logged("the daemon runs, but does not answer yet"));
}

#[tokio::test(start_paused = true)]
async fn an_install_can_be_cancelled_while_it_waits() {
    let world = windows();
    let cancel = CancellationToken::new();
    let service = world.service();
    let program = program(&world);
    let install = service.install(&program, TartHome::Unknown, &cancel);
    let give_up = async {
        tokio::time::sleep(Duration::from_secs(5)).await;
        cancel.cancel();
    };
    let (done, ()) = tokio::join!(install, give_up);
    assert_eq!(done.unwrap_err().to_string(), "cancelled");
    assert!(!world.service().is_installed());
}

#[tokio::test(start_paused = true)]
async fn an_uninstall_ends_the_daemon_and_removes_the_task() {
    let mut world = installed();
    let daemon = Arc::new(FakeDaemon::new([]));
    world.daemon = client(&daemon);
    // More than half a minute.
    world.runner.on("/V", running(61).chain([row(1)]));
    world.uninstall().await.unwrap();
    assert_eq!(daemon.sent(), ["shutdown"]);
    assert_eq!(steps(&world), [of_task("/End"), format!("/Delete /TN {TASK} /F")]);
    assert!(world.logged("the daemon did not end within 30s, so its task is ended"));
    assert!(!world.service().is_installed());
    // There is nothing left, which is fine. The daemon of a terminal is left alone.
    world.runner.on("/Delete", [Reply::fails(1, "ERROR: no such task")]);
    let gone = windows();
    gone.runner.on("/Query", [Reply::fails(1, "")]);
    gone.runner.on("/Delete", [Reply::fails(1, "ERROR: no such task")]);
    gone.uninstall().await.unwrap();
}

#[tokio::test(start_paused = true)]
async fn a_task_that_stays_is_still_installed() {
    let world = installed();
    world
        .runner
        .on("/Delete", [Reply::fails(1, "ERROR: Access is denied.")]);
    let error = world.uninstall().await.unwrap_err();
    let expected = "the Task Scheduler did not remove the task of the daemon: ERROR: Access is denied.";
    assert_eq!(
        (error.to_string().as_str(), error.category()),
        (expected, ErrorCategory::Runtime)
    );
    assert!(world.service().is_installed());

    // A daemon that nothing ends.
    let mut world = installed();
    world.daemon = client(&Arc::new(FakeDaemon::new([]).rejecting(&["shutdown"])));
    world.runner.on("/V", running(1));
    let error = world.uninstall().await.unwrap_err().to_string();
    let expected = "could not restart the daemon for this build (schtasks /End failed: the old daemon still runs. ";
    assert!(error.starts_with(expected), "{error}");
    assert!(world.logged("the daemon could not be asked to end: undecodable request"));
    assert!(world.service().is_installed());

    let world = installed();
    world.runner.on("/End", [Reply::Missing]);
    let error = world.uninstall().await.unwrap_err();
    assert!(error.to_string().starts_with("Failed to launch process: "), "{error}");
}

/// A daemon that takes the question and is gone before it answers.
#[tokio::test(start_paused = true)]
async fn a_daemon_that_ends_too_fast_to_answer_is_gone_all_the_same() {
    let mut world = installed();
    let cancel = CancellationToken::new();
    world.daemon = client(&Arc::new(FakeDaemon::new([]).giving_up_at(1, &cancel)));
    world.uninstall().await.unwrap();
    assert!(world.logged("the daemon could not be asked to end: "));
}

fn handoff(world: &World) -> Value {
    let file = world.paths().support().join("restart-handoff.json");
    serde_json::from_slice(&std::fs::read(file).unwrap()).unwrap()
}

#[tokio::test(start_paused = true)]
async fn a_restart_drains_and_hands_over() {
    let mut world = installed();
    let daemon = Arc::new(FakeDaemon::new([
        Some(with_tasks(1)),
        Some(with_tasks(1)),
        Some(fleet(true, true, &[])),
    ]));
    world.daemon = client(&daemon);
    let cancel = CancellationToken::new();
    let patience = Patience::new(Some(DRAIN));
    let version = world.service().restart(&world.daemon, patience, &cancel).await.unwrap();
    assert_eq!(version.as_deref(), Some("9.9.9"));
    assert_eq!(daemon.sent(), ["drain", "drain", "shutdown"]);
    assert_eq!(steps(&world), [of_task("/Run")]);
    assert_eq!(handoff(&world)["paused"], true);

    world.runner.on("/Run", [Reply::fails(1, "no")]);
    let failed = world.service().restart(&world.daemon, patience, &cancel).await;
    assert_eq!(failed.unwrap_err().category(), ErrorCategory::Runtime);
    assert_eq!(daemon.sent().last().map(String::as_str), Some("undrain"));
}

#[tokio::test(start_paused = true)]
async fn an_update_has_the_program_for_itself() {
    let mut world = installed();
    let daemon = Arc::new(FakeDaemon::new([Some(fleet(true, true, &[]))]));
    world.daemon = client(&daemon);
    let service = world.service();
    let in_use = service.program_in_use().unwrap();
    let patience = Patience::new(Some(DRAIN));
    in_use
        .stop(&world.daemon, patience, &CancellationToken::new())
        .await
        .unwrap();
    assert_eq!(
        (daemon.sent(), steps(&world)),
        (vec!["drain".to_owned(), "shutdown".to_owned()], vec![])
    );
    // The question of Windows took an hour.
    let file = world.paths().support().join("restart-handoff.json");
    write(&file, r#"{"paused":true,"stopped":false,"writtenAt":5.0}"#);
    let version = in_use.start(&world.daemon, patience).await.unwrap();
    assert_eq!(
        (version.as_deref(), steps(&world)),
        (Some("9.9.9"), vec![of_task("/Run")])
    );
    let renewed = handoff(&world);
    assert_eq!((&renewed["paused"], &renewed["stopped"]), (&json!(true), &json!(false)));
    assert!(renewed["writtenAt"].as_f64().unwrap() > 5.0);
    // Without one the new daemon decides for itself.
    std::fs::remove_file(&file).unwrap();
    in_use.start(&world.daemon, patience).await.unwrap();
    assert!(!file.exists());

    let busy = client(&Arc::new(FakeDaemon::new([Some(with_tasks(2))])));
    let refused = in_use.stop(&busy, patience, &CancellationToken::new()).await;
    assert!(
        refused
            .unwrap_err()
            .to_string()
            .starts_with("2 task runs are still going")
    );

    // Only Windows locks a program that runs, and only a service is known to come back.
    assert!(windows().service().program_in_use().is_none());
    let linux = World::new(Platform::Linux);
    write(&linux.file(), "installed");
    assert!(linux.service().program_in_use().is_none());
}

/// Runs what `World` runs, but not the command with this number.
struct Stopping(Arc<FakeRunner>, AtomicUsize);

#[async_trait]
impl CommandRunner for Stopping {
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        if self.1.fetch_sub(1, Ordering::Relaxed) == 1 {
            return Err(CommandError::Cancelled);
        }
        self.0.stream(command, cancel, on_stdout).await
    }
}

/// Whichever command it is that does not run, nobody is told that all is well.
#[tokio::test(start_paused = true)]
async fn every_command_counts() {
    const OPERATIONS: [&str; 4] = ["install", "restart", "uninstall", "update"];
    for (operation, has_daemon) in OPERATIONS.into_iter().flat_map(|name| [(name, true), (name, false)]) {
        let mut stopped = 0;
        loop {
            let world = installed();
            world.runner.on("/Delete", [Reply::fails(1, "no")]);
            world.runner.on("/V", [Reply::fails(1, "no")]);
            let _lock = DaemonLock::acquire(&*world.os, &lock_path(&world.paths())).unwrap();
            let daemon = if has_daemon {
                client(&Arc::new(FakeDaemon::new([Some(fleet(true, false, &[]))])))
            } else {
                Client::over(Arc::new(Nobody))
            };
            let service = InstalledDaemon::new(ServiceHost {
                runner: Arc::new(Stopping(world.runner.clone(), (stopped + 1).into())),
                daemon: daemon.clone(),
                ..world.host()
            });
            let (patience, cancel) = (Patience::new(None), CancellationToken::new());
            let done = match operation {
                "install" => service.install(&program(&world), TartHome::Unknown, &cancel).await,
                "restart" => service.restart(&daemon, patience, &cancel).await.map(drop),
                "uninstall" => service.uninstall(&cancel).await,
                _ => {
                    let in_use = service.program_in_use().unwrap();
                    let stopped = in_use.stop(&daemon, patience, &cancel).await;
                    match stopped {
                        Ok(()) => in_use.start(&daemon, patience).await.map(drop),
                        error => error,
                    }
                }
            };
            if !matches!(done, Err(ServiceError::Cancelled)) {
                break;
            }
            stopped += 1;
        }
        assert!(stopped >= 4, "{operation}: {stopped}");
    }
}

/// The new daemon could start a fleet that the user stopped.
#[tokio::test(start_paused = true)]
async fn an_update_starts_no_daemon_without_its_handoff() {
    let mut world = installed();
    let daemon = client(&Arc::new(FakeDaemon::new([])));
    let file = world.paths().support().join("restart-handoff.json");
    write(&file, r#"{"paused":true,"stopped":false,"writtenAt":5.0}"#);
    world.os.fail(Call::Rename, 1, ErrorKind::StorageFull);
    let patience = Patience::new(None);
    let service = world.service();
    let refused = service.program_in_use().unwrap().start(&daemon, patience).await;
    assert_eq!(refused.unwrap_err().category(), ErrorCategory::Other);
    world.clock = Arc::new(FarFuture);
    let service = world.service();
    let refused = service.program_in_use().unwrap().start(&daemon, patience).await;
    assert_eq!(refused.unwrap_err().category(), ErrorCategory::Other);
    assert!(world.runner.calls().is_empty());
}

/// Without `SystemRoot` Windows is where it usually is.
#[tokio::test(start_paused = true)]
async fn a_test_can_name_its_own_task() {
    let world = installed();
    let host = ServiceHost {
        task: Some("own".to_owned()),
        system_root: None,
        ..world.host()
    };
    let service = InstalledDaemon::new(host);
    service.uninstall(&CancellationToken::new()).await.unwrap();
    assert_eq!(steps(&world), ["/End /TN own", "/Delete /TN own /F"]);
    assert!(world.runner.calls()[0][0].starts_with("C:\\Windows"));
}
