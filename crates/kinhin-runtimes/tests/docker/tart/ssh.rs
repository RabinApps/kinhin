//! How scripts get into a VM: `GuestHostKeyPinningTests`, `SSHExecutorTests` and `TartRegistrationRetryTests`.

use std::fs;
use std::io::ErrorKind;
use std::time::Duration;

use kinhin_bootstrap::vm::remove_runner_script;
use kinhin_domain::{IsolationMode, Runtime, RuntimeError, Secret, ShellResult};
use kinhin_runtimes::{Error, TartRuntime};
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;

use super::{HOST_KEY, Mac, provision, ready};
use crate::fake::{Answer, failure, ok};
use crate::{id, provider, route};

const ADDRESS: &str = "192.168.64.3";
const SCRIPT: &str = "register --token s3cret";

/// `ssh` that did not get through.
fn unreachable(why: &str) -> Answer {
    let stderr = format!("ssh: connect to host {ADDRESS} port 22: {why}");
    Answer::Result(ShellResult {
        exit_code: 255,
        ..failure(&stderr)
    })
}

async fn register(runtime: &TartRuntime, ip: Option<&str>) -> Result<ShellResult, RuntimeError> {
    let (script, minute) = (Secret::new(SCRIPT.to_owned()), Duration::from_mins(1));
    let cancel = CancellationToken::new();
    runtime
        .exec_registration(&id("kinhin-a"), ip, script, minute, &cancel)
        .await
}

/// The options of every `ssh` that ran.
fn connections(mac: &Mac) -> Vec<Vec<String>> {
    let calls = mac.tool().calls();
    let ssh = calls.into_iter().filter(|call| call.program == "/usr/bin/ssh");
    ssh.map(|call| call.arguments).collect()
}

fn options(options: &[&str]) -> Vec<String> {
    let usual = [
        "ForwardAgent=no",
        "ForwardX11=no",
        "ClearAllForwardings=yes",
        "ControlMaster=no",
        "ControlPath=none",
        "BatchMode=yes",
        "LogLevel=ERROR",
        "ConnectTimeout=10",
    ];
    let options = options.iter().chain(&usual).flat_map(|option| ["-o", option]);
    let all = ["-F", "/dev/null"].into_iter().chain(options);
    all.map(str::to_owned).collect()
}

#[tokio::test(start_paused = true)]
async fn a_script_goes_over_standard_input_to_the_vm_whose_key_is_known() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    let folder = mac.bench.host.home.join(".tart/ssh");
    fs::create_dir_all(&folder).unwrap();
    let key = folder.join("id_rsa");
    fs::write(&key, "").unwrap();
    provision(&runtime, "kinhin-a", &route(IsolationMode::Strict))
        .await
        .unwrap();
    // The doctor must not show an old problem.
    fs::write(mac.state("ssh-hostkey-unpinned"), "kinhin-0: no\n").unwrap();
    ready(&runtime, "kinhin-a").await.unwrap();
    assert!(!mac.state("ssh-hostkey-unpinned").exists());
    register(&runtime, Some(ADDRESS)).await.unwrap();

    let pin = mac.pin("kinhin-a");
    assert_eq!(fs::read_to_string(&pin).unwrap(), format!("kinhin-a {HOST_KEY}\n"));
    let file = format!("UserKnownHostsFile=\"{}\"", pin.display());
    let mut expected = options(&[
        "StrictHostKeyChecking=yes",
        "HostKeyAlias=kinhin-a",
        &file,
        "GlobalKnownHostsFile=/dev/null",
        "HostKeyAlgorithms=ssh-ed25519",
        "UpdateHostKeys=no",
    ]);
    let key = key.display().to_string();
    expected.extend(["-i", &key, "admin@192.168.64.3", "bash -s"].map(str::to_owned));
    assert_eq!(connections(&mac), [expected]);
    let calls = mac.tool().calls();
    assert_eq!(calls.last().unwrap().input.as_deref(), Some(SCRIPT));
    assert!(calls.iter().all(|call| !call.line().contains("s3cret")));
    let arguments: Vec<_> = mac.started().into_iter().flat_map(|run| run.arguments).collect();
    assert!(!arguments.join(" ").contains("s3cret"));
}

#[tokio::test(start_paused = true)]
async fn a_shared_vm_without_an_agent_is_used_and_that_is_noted() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    provision(&runtime, "kinhin-a", &route(IsolationMode::Shared))
        .await
        .unwrap();
    mac.tool().always("ssh-keygen", ok("no key here"));
    ready(&runtime, "kinhin-a").await.unwrap();
    register(&runtime, Some(ADDRESS)).await.unwrap();
    let mut expected = options(&["StrictHostKeyChecking=no", "UserKnownHostsFile=/dev/null"]);
    expected.extend(["admin@192.168.64.3", "bash -s"].map(str::to_owned));
    assert_eq!(connections(&mac), [expected]);
    let why = "pinning the SSH host key of VM 'kinhin-a' failed: the guest returned no ssh-ed25519 host key";
    let marker = fs::read_to_string(mac.state("ssh-hostkey-unpinned")).unwrap();
    assert_eq!(marker, format!("kinhin-a: {why}\n"));
    let logged = mac.bench.logged();
    let warning = format!("kinhin-a: could not pin the guest's SSH host key ({why}); connecting without");
    assert!(logged[1].starts_with(&warning), "{logged:?}");
    // It was asked for 90 seconds, every two.
    let asked = mac.lines().iter().filter(|line| line.starts_with("exec")).count();
    assert_eq!(asked, 46);
    mac.bench.files.fail(Call::Rename, 1, ErrorKind::StorageFull);
    ready(&runtime, "kinhin-a").await.unwrap();
    let logged = mac.bench.logged();
    assert!(
        logged[3].starts_with("ssh: recording the unpinned host key failed: "),
        "{logged:?}"
    );
}

#[tokio::test(start_paused = true)]
async fn a_strict_vm_without_a_key_is_never_connected_to() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    provision(&runtime, "kinhin-a", &route(IsolationMode::Strict))
        .await
        .unwrap();
    mac.tool().always("ssh-keygen", failure("no agent"));
    let error = ready(&runtime, "kinhin-a").await.unwrap_err();
    assert!(
        error
            .to_string()
            .contains("no agent; isolation: strict never connects without"),
        "{error}"
    );
    let error = register(&runtime, Some(ADDRESS)).await.unwrap_err();
    assert!(matches!(provider(&error), Error::HostKeyNotPinned(_)), "{error}");
    let (minute, cancel) = (Duration::from_mins(1), CancellationToken::new());
    let vm = id("kinhin-a");
    let streamed = runtime.stream_exec(&vm, Some(ADDRESS), "tail", minute, &cancel, &|_: &str| {});
    assert!(streamed.await.is_err());
    // Not when it is gone either: someone else may have its address.
    runtime.teardown(&vm).await.unwrap();
    assert!(register(&runtime, Some(ADDRESS)).await.is_err());
    assert_eq!(connections(&mac), [[""; 0]; 0]);
}

#[tokio::test(start_paused = true)]
async fn waiting_for_the_agent_can_be_cancelled() {
    for hangs in [true, false] {
        let mac = Mac::new();
        let runtime = mac.runtime();
        provision(&runtime, "kinhin-a", &route(IsolationMode::Shared))
            .await
            .unwrap();
        let answer = if hangs {
            Answer::Hangs
        } else {
            Answer::Result(failure("no agent"))
        };
        mac.tool().next("ssh-keygen", [answer]);
        let (vm, minute, cancel) = (id("kinhin-a"), Duration::from_mins(1), CancellationToken::new());
        let (result, ()) = tokio::join!(runtime.await_ready(&vm, minute, &cancel), async {
            tokio::time::sleep(Duration::from_secs(1)).await;
            cancel.cancel();
        });
        assert!(matches!(result, Err(RuntimeError::Cancelled)), "{result:?}");
    }
}

/// Someone who can change the file could otherwise make kinhin connect without a check.
#[tokio::test(start_paused = true)]
async fn a_key_file_that_kinhin_did_not_write_stops_the_connection() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    provision(&runtime, "kinhin-a", &route(IsolationMode::Shared))
        .await
        .unwrap();
    ready(&runtime, "kinhin-a").await.unwrap();
    let (pin, good) = (mac.pin("kinhin-a"), format!("kinhin-a {HOST_KEY}\n"));
    for text in [
        String::new(),
        "kinhin-a".to_owned(),
        format!("kinhin-b {HOST_KEY}\n"),
        format!("{good}{good}"),
        format!("* {HOST_KEY}\n"),
        good.repeat(100),
    ] {
        fs::write(&pin, &text).unwrap();
        let error = register(&runtime, Some(ADDRESS)).await.unwrap_err().to_string();
        assert!(error.contains("the stored key cannot be used: "), "{text}: {error}");
    }
    fs::write(&pin, &good).unwrap();
    register(&runtime, Some(ADDRESS)).await.unwrap();
    for call in [Call::SymlinkMetadata, Call::Metadata] {
        // The first `Metadata` is that of the folder.
        mac.bench.files.fail(call, 1, ErrorKind::PermissionDenied);
        assert!(register(&runtime, Some(ADDRESS)).await.is_err(), "{call:?}");
    }
    mac.bench.files.act_as(4242);
    mac.bench.files.report_owner(4243);
    let error = register(&runtime, Some(ADDRESS)).await.unwrap_err().to_string();
    assert!(error.ends_with("not a private file of this user"), "{error}");
}

#[tokio::test(start_paused = true)]
async fn a_key_that_cannot_be_kept_is_not_used() {
    for call in [Call::CreateDir, Call::Rename] {
        let mac = Mac::new();
        let runtime = mac.runtime();
        provision(&runtime, "kinhin-a", &route(IsolationMode::Strict))
            .await
            .unwrap();
        for nth in 1..=100 {
            mac.bench.files.fail(call, nth, ErrorKind::StorageFull);
        }
        assert!(ready(&runtime, "kinhin-a").await.is_err(), "{call:?}");
    }
    // The note about an older problem stays: that is all.
    let mac = Mac::new();
    let runtime = mac.runtime();
    provision(&runtime, "kinhin-a", &route(IsolationMode::Strict))
        .await
        .unwrap();
    mac.bench.files.fail(Call::RemoveFile, 1, ErrorKind::PermissionDenied);
    ready(&runtime, "kinhin-a").await.unwrap();
    let logged = mac.bench.logged();
    assert!(
        logged[1].starts_with("ssh: clearing the unpinned-host-key marker failed: "),
        "{logged:?}"
    );
}

#[tokio::test(start_paused = true)]
async fn a_registration_waits_for_sshd_and_runs_once() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    let answers = ["Connection refused", "Host is down", "Operation timed out"].map(unreachable);
    mac.tool().next("bash -s", answers);
    assert!(register(&runtime, Some(ADDRESS)).await.unwrap().succeeded());
    assert_eq!(connections(&mac).len(), 4);
    assert_eq!(mac.bench.logged(), ["kinhin-a: SSH not up yet; retrying"]);

    // The script ran, and could not reach its server. In Swift it runs again and again.
    let script_failed = failure("curl: (7) Failed to connect: Connection refused");
    mac.tool().next(
        "bash -s",
        [Answer::Result(script_failed.clone()), unreachable("Permission denied")],
    );
    assert_eq!(register(&runtime, Some(ADDRESS)).await.unwrap(), script_failed);
    assert_eq!(register(&runtime, Some(ADDRESS)).await.unwrap().exit_code, 255);
    assert_eq!(connections(&mac).len(), 6);
}

#[tokio::test(start_paused = true)]
async fn a_runner_is_removed_by_a_script_in_its_vm() {
    let mac = Mac::new();
    let (vm, cancel) = (id("kinhin-a"), CancellationToken::new());
    let removed = mac
        .runtime()
        .remove_runner(&vm, Some(ADDRESS), 2, Duration::from_mins(2), &cancel)
        .await;
    assert!(removed.unwrap().succeeded());
    let calls = mac.tool().calls();
    let sent: Vec<_> = calls.iter().filter_map(|call| call.input.clone()).collect();
    assert_eq!(sent, [remove_runner_script(2)]);
}

#[tokio::test(start_paused = true)]
async fn a_registration_waits_no_longer_than_a_boot_may_take() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    mac.tool()
        .next("bash -s", (0..1000).map(|_| unreachable("No route to host")));
    let started = tokio::time::Instant::now();
    assert_eq!(register(&runtime, Some(ADDRESS)).await.unwrap().exit_code, 255);
    assert_eq!(started.elapsed().as_secs(), 300);
    let (vm, minute, cancel) = (id("kinhin-a"), Duration::from_mins(1), CancellationToken::new());
    let script = Secret::new(SCRIPT.to_owned());
    let (result, ()) = tokio::join!(
        runtime.exec_registration(&vm, Some(ADDRESS), script, minute, &cancel),
        async {
            tokio::time::sleep(Duration::from_millis(500)).await;
            cancel.cancel();
        }
    );
    assert!(matches!(result, Err(RuntimeError::Cancelled)), "{result:?}");
    for ip in [None, Some("")] {
        let error = register(&runtime, ip).await.unwrap_err();
        assert!(matches!(provider(&error), Error::NoAddress(_)), "{error}");
    }
    mac.tool().next("bash -s", [Answer::Missing]);
    let streamed = runtime.stream_exec(&vm, Some(ADDRESS), "tail", minute, &cancel, &|_: &str| {});
    assert!(streamed.await.is_err());
}

#[cfg(unix)]
#[tokio::test(start_paused = true)]
async fn a_key_file_that_others_can_change_or_that_is_a_link_is_refused() {
    use std::os::unix::fs::{PermissionsExt, symlink};

    let mac = Mac::new();
    let runtime = mac.runtime();
    provision(&runtime, "kinhin-a", &route(IsolationMode::Shared))
        .await
        .unwrap();
    ready(&runtime, "kinhin-a").await.unwrap();
    let pin = mac.pin("kinhin-a");
    fs::set_permissions(&pin, fs::Permissions::from_mode(0o644)).unwrap();
    assert!(register(&runtime, Some(ADDRESS)).await.is_err());
    let real = mac.state("real");
    fs::set_permissions(&pin, fs::Permissions::from_mode(0o600)).unwrap();
    fs::rename(&pin, &real).unwrap();
    symlink(&real, &pin).unwrap();
    assert!(register(&runtime, Some(ADDRESS)).await.is_err());
}
