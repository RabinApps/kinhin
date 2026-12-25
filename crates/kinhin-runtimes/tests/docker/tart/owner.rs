//! Scripts for the user of the image, in VMs that have runners: `ToolchainAddSharedGuestTests`.

use std::fs;
use std::time::Duration;

use kinhin_domain::{IsolationMode, RuntimeError, ShellResult};
use kinhin_runtimes::{OwnerExecError, TartRuntime};
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;

use super::{Mac, provision, ready};
use crate::fake::{Answer, failure, ok};
use crate::{id, route};

const ADDRESS: &str = "192.168.64.3";
const OWNER: &str = "sudo -H -u admin /bin/bash -ls";
const SCRIPT: &str = "brew install php";
const MINUTE: Duration = Duration::from_mins(1);

async fn exec(runtime: &TartRuntime, ip: Option<&str>, is_shared: bool) -> Result<ShellResult, OwnerExecError> {
    let (vm, cancel) = (id("kinhin-a"), CancellationToken::new());
    let ran = runtime.exec_as_owner(&vm, ip, is_shared, SCRIPT, MINUTE, &cancel);
    ran.await
}

/// A VM that kinhin started, whose key is pinned.
async fn started(mac: &Mac) -> TartRuntime {
    let runtime = mac.runtime();
    let route = route(IsolationMode::Shared);
    provision(&runtime, "kinhin-a", &route).await.unwrap();
    ready(&runtime, "kinhin-a").await.unwrap();
    runtime
}

fn connections(mac: &Mac) -> usize {
    let calls = mac.tool().calls();
    calls.iter().filter(|call| call.program == "/usr/bin/ssh").count()
}

#[tokio::test(start_paused = true)]
async fn the_guest_agent_runs_it_in_a_vm_with_one_runner() {
    let mac = Mac::new();
    mac.tool()
        .next("exec -i", [Answer::Result(ok("done")), Answer::Missing]);
    let result = exec(&mac.runtime(), None, false).await.unwrap();
    assert_eq!(result.stdout, "done");
    let calls = mac.tool().calls();
    let last = calls.last().unwrap();
    assert_eq!(last.arguments.join(" "), format!("exec -i kinhin-a {OWNER}"));
    assert_eq!(last.input.as_deref(), Some(SCRIPT));

    let error = exec(&mac.runtime(), None, false).await.unwrap_err();
    assert!(matches!(error, OwnerExecError::Runtime(_)), "{error}");

    let mut uninstalled = Mac::new();
    uninstalled.settings.binary = Some(uninstalled.bench.disk.path().join("nothing-here"));
    let error = exec(&uninstalled.runtime(), None, false).await.unwrap_err();
    assert!(matches!(error, OwnerExecError::Runtime(_)), "{error}");
}

#[tokio::test(start_paused = true)]
async fn a_shared_vm_is_reached_over_ssh_with_the_key_it_had_at_its_start() {
    let mac = Mac::new();
    let runtime = started(&mac).await;
    let pin = fs::read_to_string(mac.pin("kinhin-a")).unwrap();
    // The command has not started the VM itself.
    assert!(exec(&mac.runtime(), Some(ADDRESS), true).await.unwrap().succeeded());
    assert_eq!(fs::read_to_string(mac.pin("kinhin-a")).unwrap(), pin);
    let calls = mac.tool().calls();
    let ssh = calls.last().unwrap();
    assert_eq!(ssh.input.as_deref(), Some(SCRIPT));
    assert_eq!(ssh.arguments.last().unwrap(), OWNER);
    for option in [
        "StrictHostKeyChecking=yes",
        "HostKeyAlias=kinhin-a",
        "ServerAliveInterval=30",
        "ServerAliveCountMax=10",
    ] {
        assert!(ssh.arguments.iter().any(|argument| argument == option), "{option}");
    }

    let refused = ShellResult {
        exit_code: 255,
        ..failure("Host key verification failed.")
    };
    let answers = [
        Answer::Result(refused),
        Answer::Result(failure("no php")),
        Answer::Missing,
    ];
    mac.tool().next(OWNER, answers);
    let error = exec(&runtime, Some(ADDRESS), true).await.unwrap_err();
    assert_eq!(error.to_string(), "SSH failed (Host key verification failed.)");
    assert_eq!(exec(&runtime, Some(ADDRESS), true).await.unwrap().stderr, "no php");
    let error = exec(&runtime, Some(ADDRESS), true).await.unwrap_err();
    assert!(error.to_string().starts_with("SSH failed ("), "{error}");

    let cancel = CancellationToken::new();
    cancel.cancel();
    let vm = id("kinhin-a");
    let ran = runtime.exec_as_owner(&vm, Some(ADDRESS), true, SCRIPT, MINUTE, &cancel);
    let error = ran.await.unwrap_err();
    assert!(
        matches!(error, OwnerExecError::Runtime(RuntimeError::Cancelled)),
        "{error}"
    );
}

#[tokio::test(start_paused = true)]
async fn nothing_connects_to_a_shared_vm_that_cannot_be_verified() {
    let mac = Mac::new();
    let runtime = started(&mac).await;
    for ip in [None, Some("")] {
        let error = exec(&runtime, ip, true).await.unwrap_err();
        assert_eq!(error.to_string(), "its IP address is not known");
    }
    let file = mac.pin("kinhin-a");
    let key = fs::read(&file).unwrap();
    fs::write(&file, "kinhin-a ssh-rsa AAAA\n").unwrap();
    let error = exec(&runtime, Some(ADDRESS), true).await.unwrap_err();
    assert_eq!(error.to_string(), "SSH failed (not a line that kinhin wrote)");
    fs::write(&file, key).unwrap();

    // It goes away between the look at it and the connection.
    let pin = file.clone();
    let remove = move || fs::remove_file(pin).unwrap();
    mac.bench.files.before_for(&file, Call::SymlinkMetadata, 2, remove);
    let error = exec(&runtime, Some(ADDRESS), true).await.unwrap_err();
    assert!(error.to_string().starts_with("SSH failed ("), "{error}");
    assert!(!file.exists());
    let error = exec(&runtime, Some(ADDRESS), true).await.unwrap_err();
    let expected = "its SSH host key was never verified, so kinhin does not connect";
    assert_eq!(error.to_string(), expected);
    assert_eq!(connections(&mac), 0);
}
