//! One run from its start to its end. `SandboxTaskExecutorTests`, `SrtLauncherTests` and `SandboxReaperTests`.

use std::io;
use std::path::Path;

use kinhin_config::SandboxProfile;
use kinhin_core::os::Os;
use kinhin_features::tasks::{Execution, Executor, LostError, SandboxExecutor, StartError};
use kinhin_testkit::command::{FakeRunner, Reply};
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;

use crate::rig::{HOLDS, NAMESPACES, Rig, attempt, says, secret, text};

async fn finish(execution: &dyn Execution) -> (Result<i32, LostError>, String) {
    let mut output = String::new();
    let mut keep = |piece: &str| output.push_str(piece);
    let ended = execution.run(&CancellationToken::new(), &mut keep).await;
    (ended, output)
}

#[tokio::test]
async fn a_run_gets_its_settings_and_goes_without_a_trace() {
    let rig = Rig::running([Reply::says("out\n")]);
    let mut asked = attempt("echo hi");
    asked.task.network = vec!["example.com".to_owned()];
    asked.task.inspect_tls = true;
    asked.environment = secret("K", "it's");
    let execution = rig.start(asked).await.unwrap();
    assert_eq!(finish(&*execution).await, (Ok(0), "out\n".to_owned()));

    let script = rig.read("run.sh");
    for line in [
        "exec 2>&1\n",
        "export K='it'\\''s'\n",
        "export KINHIN_TASK='nightly'\n",
        "export KINHIN_TASK_RUN_ID='r1'\n",
        "export KINHIN_TASK_ATTEMPT='2'\n",
    ] {
        assert!(script.contains(line), "{script}");
    }
    assert!(
        script.ends_with("\necho hi\n") && !script.contains("KINHIN_SECRETS_DIR"),
        "{script}"
    );
    let settings: serde_json::Value = serde_json::from_str(&rig.read("srt.json")).unwrap();
    assert_eq!(
        settings["network"]["allowedDomains"],
        serde_json::json!(["example.com"])
    );
    assert_eq!(settings["network"]["requireHostMatch"], true);
    // Bubblewrap starts through a program that closes the shared memory, and that the run cannot change.
    let shim = format!("{}/bin/bwrap", text(&rig.run_folder()));
    assert_eq!(settings["bwrapPath"], shim.as_str());
    let bubblewrap = text(&rig.at("programs").join("bwrap"));
    let expected = format!("#!/bin/sh\nexec '{bubblewrap}' --unshare-ipc \"$@\"\n");
    assert_eq!(rig.read("bin/bwrap"), expected);
    rig.os.check_executable(Path::new(&shim)).unwrap();

    execution.destroy().await.unwrap();
    assert!(!rig.run_folder().exists());
    assert_eq!(std::fs::read_dir(rig.at("sockets")).unwrap().count(), 0);
}

#[tokio::test]
async fn nothing_of_the_task_or_of_kinhin_is_an_argument() {
    let mut rig = Rig::running([Reply::says("")]);
    rig.sandbox
        .environment
        .insert("GITHUB_TOKEN".to_owned(), "decoy-forge".to_owned());
    let mut asked = attempt("echo decoy-script");
    asked.environment = secret("NODE_OPTIONS", "decoy-variable");
    asked.secrets = secret("API_KEY", "decoy-secret");
    let execution = rig.start(asked).await.unwrap();
    finish(&*execution).await.0.unwrap();
    let calls = rig.runner.calls();
    assert!(!calls.concat().iter().any(|argument| argument.contains("decoy")));
    let runs: Vec<_> = calls
        .iter()
        .filter(|call| call.contains(&"--settings".to_owned()))
        .collect();
    let [check, run] = runs[..] else { panic!("{runs:?}") };
    // The look from the inside runs as the task does, but for the script.
    let (last, start) = run.split_last().unwrap();
    assert_eq!(start, &check[..check.len() - 1]);
    let folder = text(&rig.run_folder());
    assert_eq!(
        start[..3],
        [
            "/usr/bin/env".to_owned(),
            "-i".to_owned(),
            format!("HOME={folder}/home")
        ]
    );
    let path = format!("PATH={}", text(&rig.at("programs")));
    assert!(start[3].starts_with(&path), "{}", start[3]);
    assert_eq!(start[4], "LANG=C.UTF-8");
    assert!(start[5].starts_with(&format!("TMPDIR={}/kinhin-", text(&rig.at("sockets")))));
    assert_eq!(
        start[7..],
        ["--settings".to_owned(), format!("{folder}/srt.json"), "-c".to_owned()]
    );
    let command = format!("export TMPDIR='{folder}/tmp'; cd '{folder}/work' && exec /bin/sh '{folder}/run.sh'");
    assert_eq!(*last, command);
    execution.destroy().await.unwrap();
}

#[tokio::test]
async fn secrets_are_files_that_the_script_does_not_quote() {
    let rig = Rig::running([]);
    let mut asked = attempt("true");
    asked.secrets = secret("API_KEY", "decoy-secret");
    asked.environment = secret("KINHIN_SECRETS_DIR", "/evil");
    let execution = rig.start(asked).await.unwrap();
    let folder = text(&rig.run_folder());
    assert_eq!(rig.read("secrets/API_KEY"), "decoy-secret");
    let script = rig.read("run.sh");
    assert!(
        script.contains(&format!("export KINHIN_SECRETS_DIR='{folder}/secrets'\n")),
        "{script}"
    );
    assert!(
        !script.contains("decoy-secret") && !script.contains("/evil"),
        "{script}"
    );
    let settings: serde_json::Value = serde_json::from_str(&rig.read("srt.json")).unwrap();
    let writable = settings["filesystem"]["allowWrite"].to_string();
    assert!(!writable.contains("secrets"), "{writable}");
    execution.destroy().await.unwrap();
    assert!(!rig.run_folder().exists());
}

#[tokio::test]
async fn the_template_of_git_is_empty_and_the_task_may_set_another() {
    let rig = Rig::running([]);
    let mut asked = attempt("true");
    asked.environment = secret("GIT_TEMPLATE_DIR", "/mine");
    let execution = rig.start(asked).await.unwrap();
    assert_eq!(
        std::fs::read_dir(rig.run_folder().join("git-template"))
            .unwrap()
            .count(),
        0
    );
    let script = rig.read("run.sh");
    let ours = script.find("export GIT_TEMPLATE_DIR='").unwrap();
    let theirs = script.find("export GIT_TEMPLATE_DIR='/mine'").unwrap();
    assert!(ours < theirs, "{script}");
    execution.destroy().await.unwrap();
}

#[tokio::test]
async fn a_failure_shows_the_errors_of_srt_and_the_blocked_simulator() {
    let output = "not connected to CoreSimulatorService\n";
    let rig = Rig::running([says(65, output, "srt broke\n"), says(1, "", "")]);
    let execution = rig.start(attempt("make test")).await.unwrap();
    let (ended, told) = finish(&*execution).await;
    assert_eq!(ended, Ok(65));
    let note = "kinhin: note: the iOS Simulator is not available";
    assert!(told.starts_with(&format!("{output}srt broke\n{note}")), "{told}");
    assert_eq!(finish(&*execution).await, (Ok(1), String::new()));
}

#[tokio::test]
async fn a_run_that_is_cancelled_or_lost_says_so() {
    let rig = Rig::running([Reply::Hangs, Reply::Missing]);
    let execution = rig.start(attempt("true")).await.unwrap();
    let cancel = CancellationToken::new();
    cancel.cancel();
    assert_eq!(execution.run(&cancel, &mut |_| {}).await, Err(LostError::Cancelled));
    let (ended, _) = finish(&*execution).await;
    let error = ended.unwrap_err().to_string();
    assert!(error.contains("Failed to launch process"), "{error}");
}

#[tokio::test]
async fn what_the_sandbox_does_not_have_is_refused_before_anything_starts() {
    let rig = Rig::new();
    let why = rig.refusal(attempt("xcrun simctl list")).await;
    assert!(
        why.starts_with("the iOS Simulator is not available in the sandbox"),
        "{why}"
    );
    let mut asked = attempt("true");
    asked.task.profile = SandboxProfile::Xcode;
    let why = rig.refusal(asked).await;
    assert!(why.starts_with("Xcode is not available in the sandbox"), "{why}");
    assert!(rig.runner.calls().is_empty());
}

#[tokio::test]
async fn a_sandbox_that_does_not_hold_runs_nothing() {
    for (reply, expected) in [
        (
            says(1, "", "it shares the net namespace of this machine\n"),
            "self-check: it shares the net namespace",
        ),
        (says(0, "", ""), "self-check: no error output (exit 0)"),
        (says(3, HOLDS, ""), "self-check: no error output (exit 3)"),
        (Reply::Missing, "self-check: Failed to launch process"),
    ] {
        let rig = Rig::new();
        rig.runner.on("--settings", [reply]);
        let mut asked = attempt("true");
        asked.secrets = secret("API_KEY", "decoy-secret");
        let why = rig.refusal(asked).await;
        assert!(why.contains(expected), "{why}");
    }
}

#[tokio::test]
async fn a_file_that_got_out_is_found_on_the_outside() {
    let rig = Rig::running([]);
    let written = rig.run_folder().join("written");
    // The last look at the disk before the run is for this file.
    let looks = {
        let clean = Rig::running([]);
        clean.start(attempt("true")).await.unwrap();
        let calls = clean.os.calls();
        let is_look = |call: &&kinhin_testkit::os::Recorded| call.call == Call::SymlinkMetadata;
        let position = calls.iter().filter(is_look).position(|call| {
            let path = call.path.as_deref();
            path.is_some_and(|path| path.ends_with("written"))
        });
        position.unwrap() + 1
    };
    rig.os.before(Call::SymlinkMetadata, looks, move || {
        std::fs::write(written, "").unwrap();
    });
    let why = rig.refusal(attempt("true")).await;
    assert!(
        why.contains("self-check: a run can write outside of its folders"),
        "{why}"
    );
}

#[tokio::test]
async fn the_look_from_the_inside_compares_with_the_outside() {
    let rig = Rig::running([]);
    rig.start(attempt("true")).await.unwrap();
    let script = rig.read("check.sh");
    for line in NAMESPACES.lines() {
        assert!(
            script.contains(&format!("[ \"$inside\" != '{line}' ] || fail")),
            "{script}"
        );
    }
    let marker = rig.sandbox.work.join(".outside-marker");
    assert_eq!(std::fs::read_to_string(&marker).unwrap(), "kinhin");
    assert!(script.contains(".outside-marker'"), "{script}");
    // Without a way to compare nobody knows.
    for listed in ["", "ipc:[1]\n", "a\nb\nc\nd\ne\n"] {
        let rig = Rig::with(FakeRunner::new());
        rig.runner.on("--version", [Reply::says("24.1.0")]);
        rig.runner.on("-V", [Reply::says("1.8")]);
        rig.runner.on("/proc/self/ns/ipc", [Reply::says(listed)]);
        let why = rig.refusal(attempt("true")).await;
        assert!(
            why.contains("self-check: the namespaces of this process cannot be read"),
            "{why}"
        );
    }
    let rig = Rig::with(FakeRunner::new());
    rig.runner.on("--version", [Reply::says("24.1.0")]);
    rig.runner.on("-V", [Reply::says("1.8")]);
    rig.runner.on("/proc/self/ns/ipc", [Reply::Missing]);
    let why = rig.refusal(attempt("true")).await;
    assert!(why.contains("cannot be read"), "{why}");
}

#[tokio::test]
async fn a_start_that_is_cancelled_leaves_nothing() {
    let cancel = CancellationToken::new();
    cancel.cancel();
    let slow = Rig::new();
    slow.runner.on("--settings", [Reply::Hangs]);
    let slower = Rig::with(FakeRunner::new());
    slower.runner.on("--version", [Reply::says("24.1.0")]);
    slower.runner.on("-V", [Reply::says("1.8")]);
    slower.runner.on("/proc/self/ns/ipc", [Reply::Hangs]);
    for rig in [slow, slower] {
        let started = rig.start_until(attempt("true"), &cancel).await;
        assert_eq!(started.err(), Some(StartError::Cancelled));
        rig.assert_nothing_is_left();
    }
}

#[tokio::test]
async fn an_entry_of_allow_read_that_leads_to_keys_now_stays_closed() {
    let rig = Rig::running([]);
    let mut asked = attempt("true");
    asked.task.allow_read = ["/home", "~/.ssh", "~/site"].map(str::to_owned).to_vec();
    rig.start(asked).await.unwrap();
    let settings: serde_json::Value = serde_json::from_str(&rig.read("srt.json")).unwrap();
    let readable = settings["filesystem"]["allowRead"].to_string();
    assert!(
        readable.contains("site") && !readable.contains("\"/home\""),
        "{readable}"
    );
    // The home folder of this machine is one of the paths, and the rules do not know those of Windows.
    let closed = if cfg!(windows) {
        &["/home"][..]
    } else {
        &["/home", ".ssh"]
    };
    let lines = rig.lines();
    for path in closed {
        let told = format!("{path} would open a home folder or keys now");
        assert!(lines.iter().any(|line| line.contains(&told)), "{lines:?}");
        assert!(!readable.contains(&format!("{path}\"")), "{readable}");
    }
}

#[tokio::test]
async fn a_folder_that_cannot_be_named_is_refused() {
    let mut rig = Rig::running([]);
    rig.sandbox.support = "relative".into();
    let why = rig.refusal(attempt("true")).await;
    assert_eq!(why, "sandbox paths must be absolute, got 'relative'");
}

/// Whatever the disk refuses, a run either has all of its sandbox or does not start, and can be tried again.
#[tokio::test]
async fn a_disk_that_fails_never_gives_a_run_with_less() {
    let clean = Rig::running([]);
    let mut asked = attempt("true");
    asked.secrets = secret("API_KEY", "decoy-secret");
    let execution = clean.start(asked).await.unwrap();
    let (settings, shim) = (clean.read("srt.json").len(), clean.read("bin/bwrap").len());
    for call in [
        Call::RemoveDirAll,
        Call::CreateDir,
        Call::Open,
        Call::Write,
        Call::Rename,
        Call::SetMode,
        Call::SetFileMode,
        Call::LockExclusive,
        Call::Random,
    ] {
        for nth in 1..=clean.os.count(call) {
            let rig = Rig::running([]);
            rig.os.fail(call, nth, io::ErrorKind::PermissionDenied);
            let mut asked = attempt("true");
            asked.secrets = secret("API_KEY", "decoy-secret");
            match rig.start(asked).await {
                Ok(_) => assert_eq!(
                    (rig.read("srt.json").len(), rig.read("bin/bwrap").len()),
                    (settings, shim),
                    "{call:?} {nth}"
                ),
                Err(_) => rig.assert_nothing_is_left(),
            }
        }
    }
    execution.destroy().await.unwrap();
}

#[tokio::test]
async fn files_that_cannot_be_removed_are_told() {
    let rig = Rig::running([]);
    let execution = rig.start(attempt("true")).await.unwrap();
    rig.os.fail(Call::RemoveDirAll, 1, io::ErrorKind::PermissionDenied);
    assert!(execution.destroy().await.is_err());
    execution.destroy().await.unwrap();

    let rig = Rig::new();
    rig.runner.on("--settings", [says(1, "", "no")]);
    let clean = Rig::running([]);
    clean.start(attempt("true")).await.unwrap();
    // The next one after those of a start is in the way of the cleaning up.
    let next = clean.os.count(Call::RemoveDirAll) + 1;
    rig.os.fail(Call::RemoveDirAll, next, io::ErrorKind::PermissionDenied);
    assert!(rig.start(attempt("true")).await.is_err());
    let lines = rig.lines();
    assert!(
        lines
            .iter()
            .any(|line| line.contains("removing the folder of run r1 failed")),
        "{lines:?}"
    );
}

#[tokio::test]
async fn files_that_match_are_kept() {
    let rig = Rig::running([]);
    let execution = rig.start(attempt("true")).await.unwrap();
    std::fs::write(rig.run_folder().join("work/report.txt"), "R").unwrap();
    let copied = execution.collect(&["*.txt".to_owned()], &rig.at("kept")).await;
    assert_eq!(copied, Ok(vec!["report.txt".to_owned()]));
    assert_eq!(std::fs::read_to_string(rig.at("kept/report.txt")).unwrap(), "R");
}

/// Everything around a run, as it is listed, and things that only look like it.
fn list_processes(rig: &Rig) {
    let folder = text(&rig.run_folder());
    let settings: serde_json::Value = serde_json::from_str(&rig.read("srt.json")).unwrap();
    let readable = settings["filesystem"]["allowRead"].to_string();
    let start = readable.find("kinhin-").unwrap();
    let sockets = format!("{}/{}", text(&rig.at("sockets")), &readable[start..start + 23]);
    let (work, file) = (format!("{folder}/work"), format!("{folder}/srt.json"));
    rig.list_process("11", &["/usr/bin/bwrap", "--bind", &work, &work]);
    rig.list_process("12", &["node", "/usr/bin/srt", "--settings", &file, "-c", "true"]);
    rig.list_process(
        "13",
        &["socat", &format!("UNIX-LISTEN:{sockets}/claude-http-1.sock,fork")],
    );
    rig.list_process("14", &["/usr/bin/bwrap", "--bind", "/other/work", "/other/work"]);
    rig.list_process("15", &["ls", &work]);
    rig.list_process("16", &["cat", &file]);
    rig.list_process("17", &["node", "--settings", "/other/srt.json"]);
    rig.list_process("self", &["/usr/bin/bwrap", &work]);
    std::fs::create_dir(rig.at("proc/18")).unwrap();
}

fn killed(rig: &Rig) -> Vec<Vec<String>> {
    let calls = rig.runner.calls().into_iter();
    let kills = calls.filter(|call| call.get(2).is_some_and(|script| script.starts_with("kill")));
    kills
        .map(|mut call| {
            let mut ids = call.split_off(4);
            ids.sort();
            ids
        })
        .collect()
}

#[tokio::test(start_paused = true)]
async fn what_a_run_leaves_around_it_is_ended() {
    let rig = Rig::running([Reply::says("")]);
    let execution = rig.start(attempt("true")).await.unwrap();
    list_processes(&rig);
    // They are gone when they are looked for again.
    let processes = rig.at("proc");
    rig.os.before(Call::ReadDir, 2, move || {
        for id in ["11", "12", "13"] {
            std::fs::remove_dir_all(processes.join(id)).unwrap();
        }
    });
    assert_eq!(finish(&*execution).await.0, Ok(0));
    assert_eq!(killed(&rig), [["11", "12", "13"]]);
    assert!(
        rig.lines()
            .contains(&"ended 3 process(es) that a task left behind".to_owned())
    );
}

#[tokio::test(start_paused = true)]
async fn a_process_that_does_not_go_is_told() {
    let rig = Rig::running([Reply::says("")]);
    let execution = rig.start(attempt("true")).await.unwrap();
    list_processes(&rig);
    assert_eq!(finish(&*execution).await.0, Ok(0));
    let lines = rig.lines();
    assert!(
        lines
            .iter()
            .any(|line| line.ends_with("go on although they were killed")),
        "{lines:?}"
    );
}

#[tokio::test]
async fn processes_of_other_users_are_left_alone() {
    let rig = Rig::running([Reply::says("")]);
    let execution = rig.start(attempt("true")).await.unwrap();
    list_processes(&rig);
    rig.os.report_owner(4_242);
    assert_eq!(finish(&*execution).await.0, Ok(0));
    assert!(killed(&rig).is_empty());
}

#[tokio::test]
async fn a_sweep_removes_only_the_runs_of_dead_processes() {
    let rig = Rig::running([]);
    let execution = rig.start(attempt("true")).await.unwrap();
    let other = rig.sandbox.work.join("other/work");
    std::fs::create_dir_all(&other).unwrap();
    let executor = SandboxExecutor(rig.sandbox.clone());
    executor.sweep().await;
    assert!(rig.run_folder().exists());
    // Its process ends without a word.
    drop(execution);
    rig.os.fail(Call::RemoveDirAll, 1, io::ErrorKind::PermissionDenied);
    executor.sweep().await;
    assert!(rig.run_folder().exists());
    let lines = rig.lines();
    assert!(
        lines
            .iter()
            .any(|line| line.contains("left behind by a run whose process ended")),
        "{lines:?}"
    );
    assert!(lines.iter().any(|line| line.contains("r1 failed: ")), "{lines:?}");
    executor.sweep().await;
    assert!(!rig.run_folder().exists() && other.exists());
}
