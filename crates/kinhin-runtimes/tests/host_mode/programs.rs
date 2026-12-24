//! The programs. A program that lives until it is ended holds a connection to the test, whose end shows its own.

use std::env::{self, consts::EXE_SUFFIX};
use std::fs;
use std::io::{self, Read, Write};
use std::net::TcpStream;
use std::path::Path;
use std::process::{Command, Stdio};
use std::thread::sleep;
use std::time::Duration;

use kinhin_runtimes::{HOST_SUPERVISOR_ARGUMENT, supervise_host_runner};

use crate::bench::Bench;

/// Does the work of the program this process was started as. False when it was started to test.
pub fn run() -> bool {
    let program = env::current_exe().unwrap();
    let name = program.file_name().unwrap().to_str().unwrap();
    let name = name.strip_suffix(EXE_SUFFIX).unwrap_or(name);
    let arguments: Vec<String> = env::args().skip(1).collect();
    let arguments: Vec<&str> = arguments.iter().map(String::as_str).collect();
    match (name, arguments.as_slice()) {
        ("gitea-runner", ["-c", "config.yaml", "register", rest @ ..]) => register(rest),
        ("gitea-runner", ["-c", "config.yaml", "daemon", address, manner]) => daemon(address, manner),
        (
            "Runner.Listener",
            [
                "configure",
                "--url",
                address,
                "--labels",
                "kinhin-host",
                "--name",
                name,
                ..,
            ],
        ) => {
            assert_eq!(env::var("ACTIONS_RUNNER_INPUT_TOKEN").unwrap(), "RT");
            fs::write(".runner", format!("{address} {name}")).unwrap();
        }
        ("Runner.Listener", ["run"]) => {
            assert_eq!(env::var("RUNNER_ALLOW_RUNASROOT").unwrap(), "1");
            let made = env::var("ACTIONS_RUNNER_INPUT_JITCONFIG");
            let settings = made.unwrap_or_else(|_| fs::read_to_string(".runner").unwrap());
            let (address, name) = settings.split_once(' ').unwrap();
            live(address, name);
        }
        ("gitlab-runner", ["run-single", rest @ ..]) => {
            assert_eq!(rest[..4], ["--description", "kinhin-1", "--executor", "shell"]);
            assert_eq!(env::var("CI_SERVER_TOKEN").unwrap(), "glrt-1");
            assert!(Path::new("builds").exists() && Path::new("cache").exists());
        }
        ("quits", _) => {}
        ("silent", _) => sleep(Duration::from_mins(1)),
        ("junk", _) => {
            io::stdout().write_all(b"hello\n\xff\n").unwrap();
            sleep(Duration::from_mins(1));
        }
        (_, [HOST_SUPERVISOR_ARGUMENT]) => supervise_host_runner(&mut io::stdin(), &mut io::stdout()),
        (_, ["job", address, name]) => live(address, name),
        #[cfg(unix)]
        (_, ["job-of-its-own", address, name]) => {
            rustix::process::setsid().unwrap();
            live(address, name);
        }
        (_, ["parent", kind, address, name]) => start(kind, address, name),
        (_, ["engine", disk, address, manner]) => engine(disk, address, manner),
        _ => return false,
    }
    true
}

/// The agent registers: well, or as the first argument says.
fn register(arguments: &[&str]) {
    let token = fs::read_to_string(".kinhin-token").unwrap();
    assert_eq!(token, "TOKEN");
    match arguments {
        ["fails"] => {
            eprintln!("the forge says no");
            std::process::exit(3);
        }
        ["says", words] => eprintln!("level=warning msg=\"{words}\""),
        ["makes-folder", name] => fs::create_dir(name).unwrap(),
        // Then it is not there to run. A program that runs can be renamed on every system, but not removed.
        ["moves-away"] => {
            let own = env::current_exe().unwrap();
            fs::rename(&own, own.with_file_name("elsewhere")).unwrap();
        }
        ["keeps-token"] => {
            fs::remove_file(".kinhin-token").unwrap();
            fs::create_dir(".kinhin-token").unwrap();
        }
        ["hangs", address] => live(address, "registration"),
        _ => {}
    }
    fs::write(".runner", token).unwrap();
}

/// The agent runs, with a job or two.
fn daemon(address: &str, manner: &str) {
    assert!(Path::new(".runner").exists(), "it did not register");
    println!("ready for jobs");
    match manner {
        "reads" => {
            let mut told = String::new();
            io::stdin().read_to_string(&mut told).unwrap();
            live(address, &told);
        }
        "is-done" => return,
        "fails" => {
            println!("no such account\nbye");
            std::process::exit(4);
        }
        "job" => start("job", address, "job"),
        "orphans" => {
            for kind in ["job", "job-of-its-own"] {
                let mut parent = Command::new(env::current_exe().unwrap());
                let status = parent.args(["parent", kind, address, kind]).status().unwrap();
                assert!(status.success());
            }
        }
        #[cfg(unix)]
        "stubborn" => {
            let runtime = tokio::runtime::Runtime::new().unwrap();
            let _guard = runtime.enter();
            let kind = tokio::signal::unix::SignalKind::terminate();
            let _ignored = tokio::signal::unix::signal(kind).unwrap();
            live(address, "agent");
        }
        _ => {}
    }
    live(address, "agent");
}

/// Starts a program that this one does not wait for.
#[allow(clippy::zombie_processes, reason = "whoever ends this process ends that one too")]
fn start(kind: &str, address: &str, name: &str) {
    let mut job = Command::new(env::current_exe().unwrap());
    job.args([kind, address, name]);
    job.stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .unwrap();
}

/// Tells the test `name`, with every variable that is for kinhin alone, and stays until it is ended.
fn live(address: &str, name: &str) {
    let private = env::vars()
        .map(|(name, _)| name)
        .filter(|name| name.starts_with("KINHIN_") || name.contains("CREDENTIALS"));
    let mut stream = TcpStream::connect(address).unwrap();
    writeln!(stream, "{name}{}", private.collect::<String>()).unwrap();
    let _ = stream.read(&mut [0]);
}

/// kinhin starts a runner and ends, or crashes.
fn engine(disk: &str, address: &str, manner: &str) {
    let bench = Bench::on(Path::new(disk), address.to_owned());
    let runtime = tokio::runtime::Runtime::new().unwrap();
    let result = runtime.block_on(bench.start(&["job"]));
    assert!(result.succeeded(), "{result:?}");
    if manner == "crashes" {
        std::process::abort();
    }
}
