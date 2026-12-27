//! The binary itself, on every system. `e2e.rs` has the rest, on Unix.

use std::path::Path;
use std::process::{Command, Stdio};
use std::thread::sleep;
use std::time::{Duration, Instant};

fn command(folder: &Path, arguments: &[&str]) -> Command {
    let mut command = Command::new(env!("CARGO_BIN_EXE_kinhin"));
    command
        .args(arguments)
        .env("KINHIN_SUPPORT_DIR", folder)
        .env("KINHIN_TOKEN_STORE", "env")
        // Nothing here may find the instances and services of whoever runs the tests.
        .env("KINHIN_INSTANCE_PREFIX", "clitest-")
        .env("KINHIN_LAUNCH_AGENTS_DIR", folder)
        .env("XDG_CONFIG_HOME", folder);
    command
}

fn kinhin(folder: &Path, arguments: &[&str]) -> (Option<i32>, String, String) {
    let output = command(folder, arguments).output().unwrap();
    let text = |bytes: Vec<u8>| String::from_utf8(bytes).unwrap();
    (output.status.code(), text(output.stdout), text(output.stderr))
}

#[test]
fn the_exit_code_and_the_streams_are_those_of_the_command() {
    let folder = tempfile::tempdir().unwrap();
    let (code, stdout, stderr) = kinhin(folder.path(), &["--version"]);
    assert_eq!(
        (code, stdout.starts_with("kinhin "), stderr.as_str()),
        (Some(0), true, "")
    );
    let (code, stdout, stderr) = kinhin(folder.path(), &["nope"]);
    assert_eq!(
        (code, stdout.as_str(), stderr.starts_with("kinhin: ")),
        (Some(2), "", true)
    );
    let (code, ..) = kinhin(folder.path(), &["status"]);
    assert_eq!(code, Some(1));
    // Without the helper of a Mac nothing is run in its place.
    #[cfg(unix)]
    for arguments in [&["sandbox", "detach", "/usr/bin/true"][..], &["sandbox", "detach"]] {
        let (code, _, stderr) = kinhin(folder.path(), arguments);
        assert_eq!((code, stderr.starts_with("kinhin: ")), (Some(98), true), "{stderr}");
    }
    // There is no service in this folder, so nothing is restarted.
    let (code, stdout, stderr) = kinhin(folder.path(), &["daemon", "restart"]);
    assert_eq!((code, stdout.as_str()), (Some(1), ""));
    assert!(stderr.starts_with("kinhin: no daemon is installed"), "{stderr}");
}

/// The daemon starts this program again beside each runner on the machine itself.
#[test]
fn it_is_also_what_looks_after_a_runner() {
    let folder = tempfile::tempdir().unwrap();
    // Standard input is empty, so there is no order in it.
    let (code, stdout, stderr) = kinhin(folder.path(), &["__host-runner"]);
    assert_eq!((code, stderr.as_str()), (Some(0), ""));
    assert!(stdout.starts_with("kinhin-host-runner: EOF"), "{stdout}");
}

/// The daemon starts this program again between itself and PowerShell. `task.rs` has a run that ends well.
#[cfg(windows)]
#[test]
fn it_is_also_what_looks_after_a_task() {
    let folder = tempfile::tempdir().unwrap();
    let mut command = command(folder.path(), &["__task"]);
    // There is no PowerShell.
    let output = command.env("SystemRoot", folder.path()).output().unwrap();
    let text = String::from_utf8(output.stdout).unwrap();
    assert!(text.starts_with("kinhin: PowerShell could not be started: "), "{text}");
    assert_eq!(output.status.code(), Some(1));
}

/// Also one that does not fit into a byte, as those of Windows itself.
#[cfg(windows)]
#[test]
fn a_task_ends_with_the_exit_code_of_its_script() {
    use std::io::Write;

    // `exit 3` and `exit 70000`, as the daemon hands a script over.
    for (script, expected) in [("ZXhpdCAz", 3), ("ZXhpdCA3MDAwMA==", 70_000)] {
        let folder = tempfile::tempdir().unwrap();
        let mut task = command(folder.path(), &["__task"]);
        let mut task = task.stdin(Stdio::piped()).stdout(Stdio::piped()).spawn().unwrap();
        task.stdin.take().unwrap().write_all(script.as_bytes()).unwrap();
        let output = task.wait_with_output().unwrap();
        assert_eq!(output.status.code(), Some(expected), "{output:?}");
    }
}

/// A client waits for each answer before it asks for more.
#[test]
fn an_mcp_client_is_answered_while_it_is_there() {
    use std::io::{BufRead, BufReader, Write};

    let folder = tempfile::tempdir().unwrap();
    let mut server = command(folder.path(), &["mcp"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .unwrap();
    let mut stdin = server.stdin.take().unwrap();
    let mut stdout = BufReader::new(server.stdout.take().unwrap()).lines();
    for id in [1, 2] {
        writeln!(stdin, r#"{{"id":{id},"method":"ping"}}"#).unwrap();
        let answer = stdout.next().unwrap().unwrap();
        assert_eq!(answer, format!(r#"{{"id":{id},"jsonrpc":"2.0","result":{{}}}}"#));
    }
    drop(stdin);
    assert!(stdout.next().is_none());
    assert_eq!(server.wait().unwrap().code(), Some(0));
}

/// The app starts this program on Windows to reach the daemon, before and while there is one.
#[test]
fn it_is_also_what_carries_the_calls_of_the_app() {
    use std::io::{BufRead, BufReader, Write};

    let folder = tempfile::tempdir().unwrap();
    let socket = folder.path().join("daemon.sock");
    let mut relay = command(folder.path(), &["__app-relay", socket.to_str().unwrap()])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut stdin = relay.stdin.take().unwrap();
    let mut stdout = BufReader::new(relay.stdout.take().unwrap()).lines();
    let mut ask = |number: u32| {
        writeln!(stdin, r#"{number} 30000 {{"id":7,"method":"ping"}}"#).unwrap();
        stdout.next().unwrap().unwrap()
    };
    assert_eq!(ask(1), "1 absent");

    let mut daemon = command(folder.path(), &["daemon"])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .unwrap();
    let start = Instant::now();
    let mut answer = ask(2);
    while answer == "2 absent" && start.elapsed() < Duration::from_secs(30) {
        sleep(Duration::from_millis(100));
        answer = ask(2);
    }
    daemon.kill().unwrap();
    daemon.wait().unwrap();
    assert!(answer.starts_with(r#"2 answer {"id":7,"ok":true,"#), "{answer}");
    assert_eq!(ask(3), "3 absent");

    // The app has gone.
    drop(stdin);
    assert!(stdout.next().is_none());
    assert_eq!(relay.wait().unwrap().code(), Some(0));
}

/// Without a path there is nothing to reach.
#[test]
fn a_relay_needs_a_socket() {
    let folder = tempfile::tempdir().unwrap();
    let (code, stdout, _) = kinhin(folder.path(), &["__app-relay"]);
    assert_eq!((code, stdout.as_str()), (Some(2), ""));
}

/// Over the socket, or the named pipe on Windows. `e2e.rs` has more, on Unix.
#[test]
fn a_daemon_and_its_clients_talk() {
    let folder = tempfile::tempdir().unwrap();
    let mut daemon = command(folder.path(), &["daemon"])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .unwrap();
    let start = Instant::now();
    while kinhin(folder.path(), &["status"]).1 == "daemon: not running\n" && start.elapsed() < Duration::from_secs(30) {
        sleep(Duration::from_millis(100));
    }
    let status = kinhin(folder.path(), &["status"]);
    let second = kinhin(folder.path(), &["daemon"]);
    daemon.kill().unwrap();
    daemon.wait().unwrap();
    assert!(status.1.starts_with("engine: "), "{status:?}");
    assert_eq!(second.0, Some(4));
    assert!(second.2.contains("a daemon is already running"), "{second:?}");
    let after = kinhin(folder.path(), &["status"]);
    assert_eq!((after.0, after.1.as_str()), (Some(1), "daemon: not running\n"));
}

/// Ctrl-C at the hidden prompt: the process ends although nobody typed anything, and the terminal shows what is typed.
#[cfg(unix)]
#[test]
fn an_interrupted_prompt_leaves_the_terminal_as_it_was() {
    use std::fs::File;
    use std::io::{BufRead, BufReader};

    use rustix::process::{Pid, Signal, kill_process};
    use rustix::pty::{OpenptFlags, grantpt, openpt, ptsname, unlockpt};
    use rustix::termios::{LocalModes, tcgetattr};

    let controller = openpt(OpenptFlags::RDWR | OpenptFlags::NOCTTY).unwrap();
    grantpt(&controller).unwrap();
    unlockpt(&controller).unwrap();
    let name = ptsname(&controller, Vec::new()).unwrap();
    let terminal = File::options()
        .read(true)
        .write(true)
        .open(name.to_str().unwrap())
        .unwrap();
    let shows = || tcgetattr(&terminal).unwrap().local_modes.contains(LocalModes::ECHO);

    let folder = tempfile::tempdir().unwrap();
    let mut asking = command(folder.path(), &["alerts", "set-token", "ops"])
        .stdin(terminal.try_clone().unwrap())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .unwrap();
    let mut prompt = String::new();
    let mut stdout = BufReader::new(asking.stdout.take().unwrap());
    stdout.read_line(&mut prompt).unwrap();
    assert!(prompt.starts_with("Paste the token for 'ops'"), "{prompt}");
    assert!(!shows());
    kill_process(Pid::from_child(&asking), Signal::INT).unwrap();
    assert_eq!(asking.wait().unwrap().code(), Some(130));
    assert!(shows());
}

/// The commands that kinhin runs itself for a runner outside its guests. `kinhin-outside` tests what they do.
#[cfg(unix)]
#[test]
fn it_is_also_what_looks_after_a_runner_outside_its_guests() {
    let folder = tempfile::tempdir().unwrap();
    let nowhere = folder.path().join("nowhere");
    let nowhere = nowhere.to_str().unwrap();
    let (code, stdout, stderr) = kinhin(folder.path(), &["__outside-runner-relay", nowhere, "tart", "list"]);
    assert_eq!((code, stdout.as_str()), (Some(1), ""));
    assert!(stderr.contains("cannot reach kinhin's helper"), "{stderr}");

    let (code, stdout, stderr) = kinhin(folder.path(), &["__outside-runner"]);
    assert_eq!((code, stdout.as_str()), (Some(1), ""));
    assert!(stderr.contains("a start by hand"), "{stderr}");
}

/// Only on Linux a program of kinhin's is in the sandbox of that runner.
#[cfg(target_os = "linux")]
#[test]
fn it_is_also_what_holds_a_runner_in() {
    let folder = tempfile::tempdir().unwrap();
    let (code, stdout, stderr) = kinhin(folder.path(), &["__outside-runner-exec", "--what"]);
    assert_eq!((code, stdout.as_str()), (Some(1), ""));
    assert!(stderr.starts_with("kinhin: "), "{stderr}");
}

/// Elsewhere there are no such runners.
#[cfg(not(unix))]
#[test]
fn it_looks_after_no_runner_outside_its_guests() {
    let folder = tempfile::tempdir().unwrap();
    for name in ["__outside-runner", "__outside-runner-relay", "__outside-runner-exec"] {
        assert_eq!(kinhin(folder.path(), &[name]).0, Some(2), "{name}");
    }
}
