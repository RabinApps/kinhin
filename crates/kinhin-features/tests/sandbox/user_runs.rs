//! A run as a user of its own. `EphemeralUserTaskExecutorTests` and `SandboxUserScriptsTests`.

use std::fs::{self, Permissions};
use std::os::unix::fs::PermissionsExt;
use std::process;
use std::sync::Arc;

use kinhin_config::SandboxProfile;
use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::os::Os;
use kinhin_domain::ShellResult;
use kinhin_features::tasks::{Attempt, Execution, Executor, LostError, SandboxUserExecutor, StartError};
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;

use crate::fake_mac::{ANN, FakeMac, Shell, result};
use crate::rig::{attempt, secret, text};

fn executor(mac: &FakeMac) -> SandboxUserExecutor {
    SandboxUserExecutor(mac.users())
}

/// With what the shells of the user do, one after the other.
async fn mac_with(shells: impl IntoIterator<Item = Shell>) -> Arc<FakeMac> {
    let mac = FakeMac::installed().await;
    mac.state().shells.extend(shells);
    mac.state().digits.extend(["0000000a", "0000000b", "0000000c"]);
    mac
}

async fn start(mac: &FakeMac, attempt: Attempt) -> Result<Box<dyn Execution>, StartError> {
    executor(mac).start(attempt, &CancellationToken::new()).await
}

async fn refusal(mac: &FakeMac, attempt: Attempt) -> String {
    match start(mac, attempt).await.err().unwrap() {
        StartError::Refused(problem) => problem.describe(),
        error => panic!("another try would be made: {error}"),
    }
}

async fn finish(execution: &dyn Execution, told: &mut String) -> Result<i32, LostError> {
    let mut on_text = |text: &str| told.push_str(text);
    execution.run(&CancellationToken::new(), &mut on_text).await
}

fn ends(code: i32, text: &str) -> Shell {
    Shell::Ends(code, text.to_owned())
}

#[tokio::test]
async fn a_run_has_a_user_of_its_own_that_goes_with_it() {
    let mac = mac_with([ends(3, "hello\n")]).await;
    let mut asked = attempt("echo decoy-script");
    asked.environment = secret("K", "decoy-variable");
    asked.secrets = secret("API_KEY", "decoy'secret");
    let execution = start(&mac, asked).await.unwrap();
    assert_eq!(mac.runs(), ["_kinhinrun0000000a", "slot-1"]);
    let mut told = String::new();
    assert_eq!(finish(&*execution, &mut told).await, Ok(3));
    assert_eq!(told, "hello\n");
    assert!(execution.destroy().await.is_ok());
    // Another run can have the slot now.
    mac.state().digits.push_front("0000000d");
    let next = start(&mac, attempt("true")).await.unwrap();
    assert!(execution.destroy().await.is_ok());
    assert_eq!(mac.runs(), ["_kinhinrun0000000d", "slot-1"]);
    assert!(next.destroy().await.is_ok() && mac.runs().is_empty() && !mac.rig.run_folder().exists());
    // Every user of the Mac can see the command lines.
    let state = mac.state();
    assert!(!state.calls.concat().contains("decoy"));
    let script = &state.scripts[0];
    for part in [
        "if /bin/launchctl managername >/dev/null 2>&1; then echo 'kinhin: the run can still reach launchd",
        "decoy-script",
        "decoy-variable",
        r"printf '%s' 'decoy'\''secret' > '/private/var/kinhin-sandbox/runs/_kinhinrun0000000a/run/secrets/API_KEY'",
        "exec '/private/var/kinhin-sandbox/bin/kinhin' 'sandbox' 'detach' '/bin/bash'",
        "KINHIN_TASK_RUN_ID",
    ] {
        assert!(script.contains(part), "{part}\n{script}");
    }
}

#[tokio::test]
async fn a_path_that_opens_a_home_stays_closed() {
    let mac = mac_with([ends(0, "")]).await;
    let mut asked = attempt("true");
    asked.task.allow_read = vec!["/opt/models".to_owned(), "~".to_owned()];
    asked.task.profile = SandboxProfile::Xcode;
    let execution = start(&mac, asked).await.unwrap();
    assert_eq!(finish(&*execution, &mut String::new()).await, Ok(0));
    let lines = mac.rig.lines();
    let home = text(&mac.rig.sandbox.home);
    assert_eq!(
        lines,
        [format!(
            "nightly: allow_read {home} would open a home folder or keys now"
        )]
    );
    let script = mac.state().scripts[0].clone();
    assert!(script.contains("[ -r '/opt/models' ] || {"), "{script}");
    assert!(!script.contains(&format!("[ -r '{home}' ]")), "{script}");
    assert!(script.contains("xcodebuild"), "{script}");
}

/// Runs a script that was written for the user of a run, with this user and in a folder of this test. Its programs are fakes.
fn play(mac: &FakeMac, script: &str, launchd: i32, srt: &str) -> (Option<i32>, String) {
    let folder = mac.at("played");
    fs::create_dir_all(folder.join("bin")).unwrap();
    let program = |name: &str, text: &str| {
        let path = folder.join("bin").join(name);
        fs::write(&path, format!("#!/bin/sh\n{text}\n")).unwrap();
        fs::set_permissions(&path, Permissions::from_mode(0o755)).unwrap();
        path.to_str().unwrap().to_owned()
    };
    fs::create_dir_all(folder.join("home")).unwrap();
    let home = "/private/var/kinhin-sandbox/runs/_kinhinrun0000000a";
    let script = script
        .replace(home, folder.join("home").to_str().unwrap())
        .replace(
            "/private/var/kinhin-sandbox/bin/kinhin",
            &program("kinhin", "shift 2; exec \"$@\""),
        )
        .replace("/usr/bin/id", &program("id", "echo 400"))
        .replace("/bin/launchctl", &program("launchctl", &format!("exit {launchd}")))
        .replace("/usr/bin/env '-i'", &program("srt", srt));
    let mut shell = process::Command::new("bash");
    shell
        .args(["--noprofile", "--norc", "-s"])
        .stdin(process::Stdio::piped());
    let mut shell = shell.stdout(process::Stdio::piped()).spawn().unwrap();
    std::io::Write::write_all(shell.stdin.as_mut().unwrap(), script.as_bytes()).unwrap();
    let ended = shell.wait_with_output().unwrap();
    (ended.status.code(), String::from_utf8(ended.stdout).unwrap())
}

/// Finds the last argument, which names the script to run in the sandbox.
const HOLDS: &str = "case \"$*\" in *check.sh*) echo 'kinhin: the sandbox holds';; *) echo ran; exit 7;; esac";

#[tokio::test]
async fn nothing_runs_until_the_sandbox_was_seen_to_hold() {
    let mac = mac_with([ends(0, "")]).await;
    let mut asked = attempt("echo it");
    asked.secrets = secret("API_KEY", "it's\nme");
    asked.task.allow_read = vec![text(&mac.at("opt"))];
    let execution = start(&mac, asked).await.unwrap();
    finish(&*execution, &mut String::new()).await.unwrap();
    let script = mac.state().scripts[0].clone();
    let home = mac.at("played/home");
    let again = || {
        let _ = fs::remove_dir_all(&home);
    };

    assert_eq!(play(&mac, &script, 1, HOLDS), (Some(7), "ran\n".to_owned()));
    assert_eq!(
        fs::read_to_string(home.join("run/secrets/API_KEY")).unwrap(),
        "it's\nme"
    );
    let mode = |path: &str| fs::metadata(home.join(path)).unwrap().permissions().mode() & 0o777;
    assert_eq!((mode("run/secrets/API_KEY"), mode("run")), (0o600, 0o700));
    let settings = fs::read_to_string(home.join("run/srt.json")).unwrap();
    assert!(
        serde_json::from_str::<serde_json::Value>(&settings).is_ok(),
        "{settings}"
    );
    // It never works on what is there already.
    assert_eq!(play(&mac, &script, 1, HOLDS).0, Some(125));

    again();
    let (code, told) = play(&mac, &script, 0, HOLDS);
    assert_eq!(
        (code, told.as_str()),
        (Some(98), "kinhin: the run can still reach launchd; nothing was run\n")
    );
    let (code, told) = play(&mac, &script, 1, "echo 'reads the keychain'");
    assert_eq!(code, Some(98));
    assert!(
        told.contains("reads the keychain\nkinhin: the sandbox does not hold, so nothing was run"),
        "{told}"
    );
    again();
    let other = script.replace("= 400 ]", "= 401 ]");
    assert_eq!(
        play(&mac, &other, 1, HOLDS),
        (Some(97), "kinhin: not the user of this run\n".to_owned())
    );
    let unreadable = script.replace(&text(&mac.at("opt")), "/nothing/here");
    let (code, told) = play(&mac, &unreadable, 1, HOLDS);
    assert_eq!(code, Some(125));
    assert!(
        told.contains("cannot read the allow_read path /nothing/here; it can read no home folder"),
        "{told}"
    );
}

#[tokio::test]
async fn a_task_is_refused_when_its_user_cannot_have_what_it_needs() {
    let mac = FakeMac::new();
    let install = "sandbox setup";
    let why = refusal(&mac, attempt("true")).await;
    assert!(why.contains(install), "{why}");
    let why = refusal(&mac, attempt("xcrun simctl list")).await;
    assert!(!why.contains(install), "{why}");

    let mac = mac_with([]).await;
    let mut other = mac.users();
    other.machine = mac.machine(ANN + 1);
    let refused = SandboxUserExecutor(other)
        .start(attempt("true"), &CancellationToken::new())
        .await;
    assert!(refused.err().unwrap().to_string().contains("ann"));
    fs::remove_file(mac.at("opt/homebrew/bin/rg")).unwrap();
    let why = refusal(&mac, attempt("true")).await;
    assert!(
        why.contains("need Node, ripgrep and srt installed system-wide") && why.contains("rg is not"),
        "{why}"
    );
    fs::remove_file(mac.at("private/var/kinhin-sandbox/bin/kinhin-macos-helper")).unwrap();
    let why = refusal(&mac, attempt("true")).await;
    assert!(why.contains(install), "{why}");
    fs::write(mac.at("private/var/kinhin-sandbox/manifest.json"), "x").unwrap();
    let why = refusal(&mac, attempt("true")).await;
    assert!(why.contains("holds values that kinhin does not write"), "{why}");

    let mac = mac_with([]).await;
    *mac.rig.helper.is_missing.lock().unwrap() = true;
    let why = refusal(&mac, attempt("true")).await;
    assert!(why.contains("kinhin-macos-helper: "), "{why}");
    *mac.rig.helper.is_missing.lock().unwrap() = false;
    for (answer, part) in [
        (
            result(1, "", "a password is required"),
            "could not make a user for this run: a password is required",
        ),
        (
            result(0, "0 root 0 0 /\n", ""),
            "sudo did not say which user it made for this run",
        ),
        (result(0, "x", ""), "sudo did not say"),
        (result(0, "x _kinhinrun0000000a 400 450 /", ""), "sudo did not say"),
    ] {
        mac.state().answers = vec![("ephemeral create", answer)];
        let why = refusal(&mac, attempt("true")).await;
        assert!(why.contains(part), "{why}");
    }
    // Only looking can fail as well.
    let calls = mac.tree.calls().len();
    drop(refusal(&mac, attempt("true")).await);
    for working in 0..mac.tree.calls().len() - calls {
        mac.tree.fail_after(working);
        assert!(start(&mac, attempt("true")).await.is_err());
    }
    assert!(!mac.rig.run_folder().exists());
}

#[tokio::test]
async fn a_start_that_fails_leaves_no_user() {
    let mac = mac_with([]).await;
    let cancel = CancellationToken::new();
    cancel.cancel();
    let cancelled = executor(&mac).start(attempt("true"), &cancel).await;
    assert_eq!(cancelled.err(), Some(StartError::Cancelled));
    assert!(mac.runs().is_empty() && !mac.rig.run_folder().exists());

    // The first file that is opened is of `srt`.
    for (call, nth) in [(Call::CreateDir, 1), (Call::Open, 2), (Call::Write, 1)] {
        let mac = mac_with([]).await;
        mac.rig.os.fail(call, nth, std::io::ErrorKind::PermissionDenied);
        let failed = start(&mac, attempt("true")).await;
        assert!(matches!(failed.err(), Some(StartError::Failed(_))), "{call:?}");
        assert!(mac.runs().is_empty(), "{call:?}");
    }
    // No path that a rule of the sandbox can hold.
    let mut users = mac.users();
    users.sandbox.support = "relative".into();
    let refused = SandboxUserExecutor(users)
        .start(attempt("true"), &CancellationToken::new())
        .await;
    assert!(
        refused
            .err()
            .unwrap()
            .to_string()
            .contains("sandbox paths must be absolute, got 'relative'")
    );
    // What an earlier try left does not get to this one.
    fs::create_dir_all(mac.rig.run_folder()).unwrap();
    mac.rig
        .os
        .fail(Call::RemoveDirAll, 1, std::io::ErrorKind::PermissionDenied);
    assert!(start(&mac, attempt("true")).await.is_err());
    assert!(mac.runs().is_empty());

    // And when even that cannot be undone, it is told.
    mac.state().answers = vec![("ephemeral remove", result(1, "", "it stays"))];
    mac.state().digits.push_back("0000000d");
    assert!(executor(&mac).start(attempt("true"), &cancel).await.is_err());
    let expected = "it stays";
    assert!(
        mac.rig.lines().iter().any(|line| line.contains(expected)),
        "{:?}",
        mac.rig.lines()
    );
}

#[tokio::test]
async fn a_stop_removes_the_user_first() {
    let mac = mac_with([Shell::GoesOn]).await;
    let execution = start(&mac, attempt("sleep 9")).await.unwrap();
    let cancel = CancellationToken::new();
    let mut nobody = |_: &str| {};
    let (ended, ()) = tokio::join!(execution.run(&cancel, &mut nobody), async {
        while mac.state().processes.is_empty() {
            tokio::task::yield_now().await;
        }
        cancel.cancel();
    });
    assert_eq!(ended, Err(LostError::Cancelled));
    assert!(mac.runs().is_empty() && execution.destroy().await.is_ok());

    // A folder that stays is told. By now another run can have the slot, and keeps its user.
    let mac = mac_with([]).await;
    let execution = start(&mac, attempt("true")).await.unwrap();
    mac.rig
        .os
        .fail(Call::RemoveDirAll, 1, std::io::ErrorKind::PermissionDenied);
    assert!(execution.destroy().await.is_err() && mac.runs().is_empty());
    let mut other = attempt("true");
    other.run = "r4".to_owned();
    let next = start(&mac, other).await.unwrap();
    assert!(execution.destroy().await.is_ok() && !mac.rig.run_folder().exists());
    assert!(!mac.runs().is_empty());
    assert!(next.destroy().await.is_ok());

    // Root does not remove it, and the run goes on.
    let mac = mac_with([Shell::Hangs]).await;
    let execution = start(&mac, attempt("sleep 9")).await.unwrap();
    mac.state().answers = vec![("ephemeral remove", result(1, "", "it stays"))];
    let ended = execution.run(&cancel, &mut nobody).await;
    let Err(LostError::Lost(why)) = ended else {
        panic!("{ended:?}")
    };
    assert!(why.contains("_kinhinrun0000000a") && why.contains("it stays"), "{why}");
    assert!(execution.destroy().await.is_err());
    // The note about it stays for a sweep.
    assert!(mac.rig.run_folder().join("user").exists());
}

#[tokio::test]
async fn a_shell_that_does_not_start_is_told() {
    let mac = mac_with([]).await;
    let execution = start(&mac, attempt("true")).await.unwrap();
    let mut told = String::new();
    mac.state().answers = vec![("ephemeral run", result(1, "", "sudo: no rule"))];
    assert_eq!(finish(&*execution, &mut told).await, Ok(1));
    assert_eq!(told, "sudo: no rule");
    mac.state().failure = Some(0);
    assert!(matches!(finish(&*execution, &mut told).await, Err(LostError::Lost(_))));
}

/// Answers a shell of the user as its script asks, with the files of a task.
fn listing(mac: &FakeMac, files: &[(&str, &str)]) -> ShellResult {
    let script = mac.state().scripts.last().unwrap().clone();
    let start = script.find("kinhin-artifact-").unwrap();
    let marker = &script[start..start + "kinhin-artifact-".len() + 32];
    let files: Vec<_> = files
        .iter()
        .map(|(name, text)| format!("{} ./{name}\0", text.len()))
        .collect();
    result(0, &format!("{marker}{}", files.concat()), "")
}

#[tokio::test]
async fn artifacts_are_asked_of_the_user() {
    let mac = mac_with([ends(1, "broken")]).await;
    let execution = start(&mac, attempt("true")).await.unwrap();
    let (patterns, target) = (["*.txt".to_owned()], mac.at("artifacts"));
    let failed = execution.collect(&patterns, &target).await.unwrap_err();
    assert!(
        failed.starts_with("reading artifacts from the sandbox user failed: "),
        "{failed}"
    );
    let script = mac.state().scripts[0].clone();
    assert!(
        script.contains("cd '/private/var/kinhin-sandbox/runs/_kinhinrun0000000a/run/work' || exit 1"),
        "{script}"
    );
    assert!(
        script.starts_with("{\n[ \"$(/usr/bin/id -u)\" = 400 ] || {"),
        "{script}"
    );
    // It lists nothing that this run asked for.
    assert_eq!(listing(&mac, &[("a.txt", "x")]).stdout.matches("./a.txt").count(), 1);
    mac.state().shells.push_back(ends(0, "no marker"));
    assert_eq!(execution.collect(&patterns, &target).await, Ok(Vec::new()));
    mac.state().failure = Some(0);
    let failed = execution.collect(&patterns, &target).await.unwrap_err();
    assert!(
        failed.starts_with("reading artifacts from the sandbox user failed: Failed to wait"),
        "{failed}"
    );
}

#[tokio::test]
async fn the_users_of_dead_processes_are_removed() {
    let mac = mac_with([]).await;
    let execution = start(&mac, attempt("true")).await.unwrap();
    let folder = mac.rig.run_folder();
    let sweep = async || executor(&mac).sweep().await;
    // Somebody still has it.
    sweep().await;
    assert_eq!(mac.runs().len(), 2);
    let user = fs::read(folder.join("user")).unwrap();
    drop(execution);
    mac.state().answers = vec![("ephemeral remove", result(1, "", "it stays"))];
    sweep().await;
    assert!(folder.exists());
    mac.state().answers.clear();
    sweep().await;
    assert!(!folder.exists() && mac.runs().is_empty());
    let lines = mac.rig.lines();
    let text = format!(
        "removing {}, left behind by a run whose process ended",
        folder.display()
    );
    assert_eq!((lines[0].as_str(), lines.len()), (text.as_str(), 3));

    // Its slot belongs to another run by now. And a note that nobody can read is only removed.
    mac.state().digits.push_front("0000000d");
    let mut next = attempt("true");
    next.run = "r2".to_owned();
    let next = start(&mac, next).await.unwrap();
    for note in [user, b"nonsense".to_vec()] {
        fs::create_dir_all(&folder).unwrap();
        fs::write(folder.join("user"), note).unwrap();
        drop(FileLock::acquire(&*mac.rig.os, &folder.join("owner.lock"), IfHeld::Fail).unwrap());
        mac.rig
            .os
            .fail(Call::RemoveDirAll, 1, std::io::ErrorKind::PermissionDenied);
        sweep().await;
        sweep().await;
        assert!(!folder.exists());
        assert_eq!(mac.runs(), ["_kinhinrun0000000d", "slot-1"]);
    }
    assert!(next.destroy().await.is_ok());
    // A folder of another kind of run.
    let other = mac.rig.sandbox.work.join("r3");
    fs::create_dir(&other).unwrap();
    sweep().await;
    fs::remove_dir(&other).unwrap();
    assert!(mac.rig.os.read_dir(&mac.rig.sandbox.work).unwrap().is_empty());
    fs::remove_dir_all(&mac.rig.sandbox.work).unwrap();
    sweep().await;
}
