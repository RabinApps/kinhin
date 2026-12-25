//! A run on a Mac, as the user themselves. `SrtLauncherTests`, `SandboxTaskExecutorTests` and `SandboxReaperTests`.

use std::fs;
use std::io;
use std::path::Path;

use kinhin_config::SandboxProfile;
use kinhin_core::os::Os;
use kinhin_domain::HostOs;
use kinhin_features::sandbox::{ConsentError, HelperError};
use kinhin_features::tasks::{Attempt, Execution, Executor, LostError, SandboxExecutor, StartError};
use kinhin_testkit::command::Reply;
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;

use crate::rig::{Rig, attempt, secret, text};

fn xcode(script: &str) -> Attempt {
    let mut asked = attempt(script);
    asked.task.profile = SandboxProfile::Xcode;
    asked
}

async fn finish(execution: &dyn Execution) -> Result<i32, LostError> {
    execution.run(&CancellationToken::new(), &mut |_| {}).await
}

/// The command lines that start `srt`.
fn starts(rig: &Rig) -> Vec<Vec<String>> {
    let calls = rig.runner.calls().into_iter();
    calls.filter(|call| call.contains(&"--settings".to_owned())).collect()
}

#[tokio::test]
async fn a_run_starts_without_launchd_and_with_the_rule_about_shared_memory() {
    let rig = Rig::mac([]);
    let mut asked = attempt("echo decoy-script");
    asked.environment = secret("K", "decoy-variable");
    asked.secrets = secret("API_KEY", "decoy-secret");
    let execution = rig.start(asked).await.unwrap();
    assert_eq!(finish(&*execution).await, Ok(0));
    let calls = rig.runner.calls();
    assert!(!calls.concat().iter().any(|argument| argument.contains("decoy")));
    let starts = starts(&rig);
    let [check, run] = &starts[..] else {
        panic!("{starts:?}")
    };
    // The look from the inside runs as the task does, but for the script.
    let (last, start) = run.split_last().unwrap();
    assert_eq!(start, &check[..check.len() - 1]);
    let (folder, programs) = (text(&rig.run_folder()), rig.at("programs"));
    let kinhin = text(&rig.at("programs/kinhin"));
    assert_eq!(start[..5], [kinhin.as_str(), "sandbox", "detach", "/bin/sh", "-c"]);
    assert!(start[5].contains("/bin/launchctl managername") && start[5].ends_with("exit 98; fi; exec \"$@\""));
    let home = format!("HOME={folder}/home");
    assert_eq!(start[6..10], ["sh", "/usr/bin/env", "-i", &home]);
    assert!(
        start[10].starts_with(&format!("PATH={}:", text(&programs))),
        "{}",
        start[10]
    );
    let (node, launcher) = (text(&programs.join("node")), format!("{folder}/launch.mjs"));
    assert_eq!(start[11..14], ["LANG=C.UTF-8", &node, &launcher]);
    let settings = format!("{folder}/srt.json");
    assert_eq!(start[15..], ["--settings", &settings, "-c"]);
    let command = format!(
        "export TMPDIR='{folder}/tmp'; cd '{folder}/work' && exec /bin/sh '{folder}/supervise.sh' '{folder}/run.sh'"
    );
    assert_eq!(*last, command);

    // No program can look the account up without launchd.
    assert!(rig.read("home/.gitconfig").contains("email = \"ann@mac\""));
    let script = rig.read("run.sh");
    let user = script.find("export USER='ann'\n").unwrap();
    assert!(user < script.find("export K=").unwrap(), "{script}");
    assert!(!script.contains("CFFIXED_USER_HOME"), "{script}");
    let look = rig.read("check.sh");
    assert!(
        look.contains("fail 'it reaches launchd'") && !look.contains("/proc/"),
        "{look}"
    );
    let settings: serde_json::Value = serde_json::from_str(&rig.read("srt.json")).unwrap();
    assert!(settings.get("bwrapPath").is_none());
    assert_eq!(fs::read_dir(rig.at("sockets")).unwrap().count(), 0);

    execution.destroy().await.unwrap();
    assert!(!rig.run_folder().exists());
}

const BEFORE: &str = "services = {\n 0 - com.kept\n}\n";
const DISABLED: &str = "\"com.kept\" => disabled\n";

#[tokio::test]
async fn a_run_of_xcode_keeps_launchd_which_is_put_back_after_it() {
    let rig = Rig::mac([]);
    rig.runner.on("print", [Reply::says(BEFORE)]);
    rig.runner
        .on("print-disabled", [Reply::says(""), Reply::says(DISABLED)]);
    let execution = rig.start(xcode("xcodebuild test")).await.unwrap();
    let folder = text(&rig.run_folder());
    let start = starts(&rig).pop().unwrap();
    assert_eq!(start[..2], ["/usr/bin/env", "-i"]);
    // What stands in for its programs is found first.
    assert!(start[3].starts_with(&format!("PATH={folder}/bin:")), "{}", start[3]);
    rig.os
        .check_executable(&rig.run_folder().join("bin/xcodebuild"))
        .unwrap();
    assert!(rig.run_folder().join("dd").is_dir() && !rig.run_folder().join("home/.gitconfig").exists());
    assert!(!rig.read("check.sh").contains("launchctl"));
    let script = rig.read("run.sh");
    assert!(
        script.contains("export CFFIXED_USER_HOME=") && !script.contains("USER='"),
        "{script}"
    );

    let before = rig.runner.calls().len();
    assert_eq!(finish(&*execution).await, Ok(0));
    let calls = rig.runner.calls();
    let put_back = calls
        .iter()
        .position(|call| call.contains(&"enable".to_owned()))
        .unwrap();
    assert_eq!(calls[put_back].last().unwrap(), "gui/1000/com.kept");
    // Only when nothing of the run was left.
    let ended = rig.helper.ended.lock().unwrap()[0].2;
    assert!(before < ended && ended < put_back, "{before} {ended} {put_back}");
}

#[tokio::test]
async fn nothing_is_put_back_where_launchd_did_not_answer() {
    let rig = Rig::mac([]);
    rig.runner.on("print-disabled", [Reply::fails(1, "")]);
    let execution = rig.start(xcode("true")).await.unwrap();
    assert_eq!(finish(&*execution).await, Ok(0));
    let asked = rig
        .runner
        .calls()
        .iter()
        .filter(|call| call.contains(&"print-disabled".to_owned()))
        .count();
    assert_eq!(asked, 1);
}

#[tokio::test]
async fn the_administrator_decides_whether_a_task_runs_as_the_user() {
    let rig = Rig::mac([]);
    fs::remove_file(rig.at("own-user")).unwrap();
    let why = rig.refusal(attempt("xcrun simctl list")).await;
    assert!(
        why.starts_with("sandboxed tasks that run as your own user are off on this Mac"),
        "{why}"
    );
    assert!(why.ends_with("sandbox allow-own-user"), "{why}");
    assert!(rig.runner.calls().is_empty());
}

#[tokio::test]
async fn without_the_helper_or_a_name_nothing_runs() {
    let rig = Rig::mac([]);
    *rig.helper.is_missing.lock().unwrap() = true;
    let why = rig.refusal(attempt("true")).await;
    assert!(
        why.contains("kinhin-macos-helper: the helper of kinhin for macOS cannot be used"),
        "{why}"
    );
    let mut rig = Rig::mac([]);
    rig.sandbox.mac.exposed.push("KINHIN_TOKEN_MAIN".to_owned());
    let why = rig.refusal(attempt("true")).await;
    assert!(
        why.contains("could read what kinhin was started with: KINHIN_TOKEN_MAIN; "),
        "{why}"
    );
    let rig = Rig::mac_of("", []);
    let why = rig.refusal(attempt("true")).await;
    assert!(why.contains("does not tell who runs kinhin"), "{why}");
}

#[tokio::test]
async fn what_a_run_left_behind_is_told_by_its_two_files() {
    let rig = Rig::mac([]);
    let execution = rig.start(attempt("true")).await.unwrap();
    *rig.helper.finds.lock().unwrap() = 2;
    assert_eq!(finish(&*execution).await, Ok(0));
    let (inside, outside, _) = rig.helper.ended.lock().unwrap()[0].clone();
    assert_eq!(inside, rig.run_folder().join("marker"));
    assert_eq!(outside, rig.sandbox.work.join(".outside-marker"));
    assert!(inside.is_file() && outside.is_file());
    let lines = rig.lines();
    assert!(
        lines.contains(&"ended 2 process(es) that a task left behind".to_owned()),
        "{lines:?}"
    );
}

/// The files are what its processes are found by, so they stay until it worked.
#[tokio::test]
async fn a_run_that_cannot_be_ended_is_lost_and_tried_again_by_the_sweep() {
    let rig = Rig::mac([]);
    let mut asked = attempt("true");
    asked.secrets = secret("API_KEY", "decoy-secret");
    let execution = rig.start(asked).await.unwrap();
    *rig.helper.is_missing.lock().unwrap() = true;
    let why = finish(&*execution).await.unwrap_err().to_string();
    assert!(why.contains("what a run left behind may go on: "), "{why}");
    let why = execution.destroy().await.unwrap_err();
    assert!(
        why.contains(&HelperError::Unusable("not there".to_owned()).to_string()),
        "{why}"
    );
    let folder = rig.run_folder();
    let is_there = |name: &str| Path::exists(&folder.join(name));
    assert!(is_there("marker") && !is_there("secrets"));
    drop(execution);
    let executor = SandboxExecutor(rig.sandbox.clone());
    executor.sweep().await;
    assert!(is_there("marker"));
    *rig.helper.is_missing.lock().unwrap() = false;
    executor.sweep().await;
    assert!(!folder.exists());
}

#[tokio::test]
async fn a_disk_that_fails_never_gives_a_run_with_less() {
    let clean = Rig::mac([]);
    let execution = clean.start(xcode("true")).await.unwrap();
    execution.destroy().await.unwrap();
    for call in [
        Call::RemoveDirAll,
        Call::CreateDir,
        Call::Open,
        Call::Write,
        Call::Rename,
        Call::SetMode,
        Call::SetFileMode,
        Call::SymlinkMetadata,
    ] {
        for nth in 1..=clean.os.count(call) {
            for asked in [xcode("true"), attempt("true")] {
                let rig = Rig::mac([]);
                rig.os.fail(call, nth, io::ErrorKind::PermissionDenied);
                match rig.start(asked).await {
                    Ok(_) => assert!(rig.run_folder().join("supervise.sh").is_file(), "{call:?} {nth}"),
                    Err(StartError::NotPossible(why)) => panic!("{why}"),
                    Err(_) => {
                        // What it wrote for the task is gone, whatever else could not be.
                        assert!(!rig.run_folder().join("run.sh").exists(), "{call:?} {nth}");
                    }
                }
            }
        }
    }
}

#[tokio::test]
async fn macos_asks_an_administrator_each_time() {
    let rig = Rig::mac([]);
    rig.sandbox.choose_own_user(true).await.unwrap();
    rig.sandbox.choose_own_user(false).await.unwrap();
    let kinhin = text(&rig.at("programs/kinhin"));
    let calls = rig.runner.calls();
    for (call, word) in calls.iter().zip(["allow-own-user", "refuse-own-user"]) {
        assert_eq!(call[0], "/usr/bin/osascript");
        assert_eq!(
            call[4],
            "do shell script (item 1 of argv) with administrator privileges"
        );
        assert_eq!(*call.last().unwrap(), format!("'{kinhin}' sandbox {word}"));
    }
    assert_eq!(calls.len(), 2);
}

#[tokio::test]
async fn an_administrator_who_does_not_agree_changes_nothing() {
    for (reply, expected) in [
        (
            Reply::fails(1, "0:62: execution error: User canceled. (-128)"),
            "cancelled: ",
        ),
        (
            Reply::fails(1, "not a folder only root can write"),
            "setting: not a folder",
        ),
        (Reply::Missing, "setting: Failed to launch process"),
    ] {
        let rig = Rig::mac([]);
        rig.runner.on("on run argv", [reply]);
        let why = rig.sandbox.choose_own_user(true).await.unwrap_err().to_string();
        assert!(why.contains(expected), "{why}");
    }
    for system in [HostOs::Linux, HostOs::Windows] {
        let mut rig = Rig::mac([]);
        rig.sandbox.system = system;
        let refused = rig.sandbox.choose_own_user(true).await;
        assert!(matches!(refused, Err(ConsentError::NoChoice(_))));
        assert!(rig.runner.calls().is_empty());
    }
}
