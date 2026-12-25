//! The program that runs the daemon for the Task Scheduler of Windows. It works on every system, so the tests do, too.

use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

use kinhin_daemon::Client;
use kinhin_schema::rpc::RpcMethod;
use serde_json::json;

/// For the start of a real program.
const LIMIT: Duration = Duration::from_mins(1);

fn background(arguments: &[PathBuf]) -> Command {
    let mut command = Command::new(env!("CARGO_BIN_EXE_kinhin-background"));
    command.args(arguments);
    command
}

async fn until_there(client: &Client) {
    let start = Instant::now();
    while !client.is_alive().await {
        assert!(start.elapsed() < LIMIT, "no daemon answers");
        tokio::time::sleep(Duration::from_millis(50)).await;
    }
}

fn client(support: &Path) -> Client {
    Client::new(support.join("daemon.sock"))
}

#[test]
fn without_settings_it_ends() {
    let code = background(&[]).stderr(Stdio::null()).status().unwrap().code();
    assert_eq!(code, Some(2));
}

#[tokio::test]
async fn it_runs_the_daemon_until_that_is_asked_to_end() {
    let folder = tempfile::tempdir().unwrap();
    let support = folder.path().join("support");
    let settings = folder.path().join("daemon-service.json");
    let text = json!({"program": "", "environment": {"KINHIN_SUPPORT_DIR": support}});
    std::fs::write(&settings, text.to_string()).unwrap();
    let mut process = background(&[settings])
        .env("KINHIN_TOKEN_STORE", "env")
        .env_remove("KINHIN_SUPPORT_DIR")
        .spawn()
        .unwrap();
    let client = client(&support);
    until_there(&client).await;
    client.command(RpcMethod::Shutdown, None).await.unwrap();
    assert_eq!(process.wait().unwrap().code(), Some(0));
    assert!(!client.is_alive().await);
}

/// With the real Task Scheduler, and a task that no other kinhin has.
#[cfg(windows)]
#[tokio::test(flavor = "multi_thread")]
async fn the_task_scheduler_runs_the_daemon() {
    use std::collections::BTreeMap;
    use std::sync::Arc;

    use kinhin_core::clock::{Clock, SystemClock};
    use kinhin_core::command::{Reach, SystemRunner};
    use kinhin_core::log::{Log, LogOptions};
    use kinhin_core::os::SystemOs;
    use kinhin_core::paths::{Paths, Platform, Surroundings};
    use kinhin_core::redact::LogRedactor;
    use kinhin_daemon::{InstalledDaemon, Patience, ServiceHost, TartHome};
    use tokio_util::sync::CancellationToken;

    /// Leaves no task behind, also when the test fails.
    struct Removed(String);

    impl Drop for Removed {
        fn drop(&mut self) {
            for step in [&["/End"][..], &["/Delete", "/F"]] {
                let mut command = Command::new("schtasks.exe");
                command
                    .args(step)
                    .args(["/TN", &self.0])
                    .stdout(Stdio::null())
                    .stderr(Stdio::null());
                command.status().ok();
            }
        }
    }

    let folder = tempfile::tempdir().unwrap();
    let support = folder.path().join("support");
    let surroundings = Surroundings {
        home: folder.path().to_owned(),
        support_directory: Some(support.clone().into()),
        ..Surroundings::default()
    };
    let redactor = Arc::new(LogRedactor::new().unwrap());
    let clock: Arc<dyn Clock> = Arc::new(SystemClock::new());
    let sink = Box::new(std::io::sink());
    let (log, _) = Log::new(LogOptions::default(), redactor.clone(), clock.clone(), sink);
    let name = format!("kinhin-test-{}", std::process::id());
    let _removed = Removed(name.clone());
    let service = InstalledDaemon::new(ServiceHost {
        platform: Platform::Windows,
        paths: Paths::new(Platform::Windows, &surroundings),
        home: folder.path().to_owned(),
        xdg_config_home: None,
        launch_agents: None,
        path: None,
        system_root: std::env::var_os("SystemRoot"),
        environment: BTreeMap::from([("KINHIN_SUPPORT_DIR".to_owned(), support.display().to_string())]),
        task: Some(name.clone()),
        daemon: client(&support),
        os: Arc::new(SystemOs),
        clock,
        runner: Arc::new(SystemRunner::new(Reach::Process)),
        log: log.clone(),
        redactor,
    });
    let cancel = CancellationToken::new();
    let kinhin = env!("CARGO_BIN_EXE_kinhin");
    let installed = service.install(kinhin, TartHome::Unknown, &cancel).await;
    installed.unwrap_or_else(|error| panic!("{error}: {:?}", log.recent(100)));
    let client = client(&support);
    assert!(client.is_alive().await);
    let restarted = service.restart(&client, Patience::new(None), &cancel).await;
    restarted.unwrap_or_else(|error| panic!("{error}: {:?}", log.recent(100)));
    let removed = service.uninstall(&cancel).await;
    removed.unwrap_or_else(|error| panic!("{error}: {:?}", log.recent(100)));
    assert!(!client.is_alive().await && !service.is_installed());
    // It was asked, so nothing was cut short.
    let entries = log.recent(100);
    let was_ended = entries.iter().any(|entry| entry.message.contains("its task is ended"));
    assert!(!was_ended, "{entries:?}");
    let query = Command::new("schtasks.exe")
        .args(["/Query", "/TN", &name])
        .output()
        .unwrap();
    assert!(!query.status.success());
}
