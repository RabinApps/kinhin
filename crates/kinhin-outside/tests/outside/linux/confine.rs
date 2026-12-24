//! Landlock holds the thread that asked for it, so each of these has one of its own.

use std::fs;
use std::net::TcpStream;
use std::process::Command;
use std::thread;

use kinhin_outside::confinement::Confinement;
use kinhin_outside::linux::confine::{become_confined, enforce, is_available};

/// Names the folder that the program below may read.
const FOLDER: &str = "KINHIN_TEST_CONFINED";

#[test]
fn a_confined_thread_does_only_what_the_rules_say() {
    assert!(is_available());
    let folder = tempfile::tempdir().unwrap();
    let path = folder.path().to_str().unwrap().to_owned();
    let place = move |name: &str| format!("{path}/{name}");
    for name in ["read", "write", "other"] {
        fs::create_dir(place(name)).unwrap();
        fs::write(place(&format!("{name}/file")), "text").unwrap();
    }
    let rules = Confinement {
        execute: vec!["/bin/sh".to_owned()],
        write: vec![place("write"), "/dev/null".to_owned()],
        read: vec![place("read"), "/lib".to_owned(), "/usr/lib".to_owned()],
        ports: vec![1],
    };
    let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
    let address = listener.local_addr().unwrap();
    let is_done = move || {
        enforce(&rules).unwrap();
        let write = |path: String| fs::write(path, "new").is_ok();
        [
            fs::read(place("read/file")).is_ok(),
            fs::read_dir(place("read")).is_ok(),
            write(place("write/new")) && fs::remove_file(place("write/new")).is_ok(),
            write("/dev/null".to_owned()),
            fs::read(place("other/file")).is_ok(),
            fs::read_dir(place("other")).is_ok(),
            write(place("read/file")),
            write(place("other/file")),
            // Its own memory and secrets.
            fs::read("/proc/self/environ").is_ok(),
            // What may be read may not be run.
            Command::new(place("read/file")).status().is_ok(),
            Command::new("/usr/bin/env").status().is_ok(),
            TcpStream::connect(address).is_ok(),
        ]
    };
    let [yes, no] = [true, false];
    let expected = [yes, yes, yes, yes, no, no, no, no, no, no, no, no];
    assert_eq!(thread::spawn(is_done).join().unwrap(), expected);
}

#[test]
fn a_rule_that_cannot_be_made_starts_nothing() {
    let refused = |words: &'static str| {
        let run = move || {
            let words: Vec<_> = words.split(' ').map(str::to_owned).collect();
            become_confined(&words)
        };
        thread::spawn(run).join().unwrap()
    };
    let (status, why) = refused("--read /missing -- /bin/true");
    assert_eq!(status, 1);
    assert!(why.starts_with("Landlock cannot confine Atlassian's runner: "), "{why}");
    assert!(why.contains("/missing"), "{why}");
    let (status, why) = refused("--read /");
    assert_eq!(
        (status, why.as_str()),
        (
            1,
            "kinhin refuses this: a command that is not an absolute path after -- for __outside-runner-exec"
        )
    );
    let (status, why) = refused("--read / -- /missing/program x");
    assert_eq!(status, 127);
    assert!(why.starts_with("cannot run /missing/program: "), "{why}");
}

/// Runs itself again as the program that confines itself.
#[test]
fn the_program_takes_the_place_of_this_one() {
    if let Ok(folder) = std::env::var(FOLDER) {
        let script = "cat \"$1/a\"; cat \"$1/../b\" || echo refused; exit 7";
        let mut words: Vec<String> = Vec::new();
        for (flag, path) in [
            ("--exec", "/usr/bin"),
            ("--exec", "/bin"),
            ("--exec", "/usr/lib"),
            ("--exec", "/lib"),
        ] {
            words.extend([flag.to_owned(), path.to_owned()]);
        }
        words.extend(["--read", &folder, "--", "/bin/sh", "-c", script, "sh", &folder].map(str::to_owned));
        let (status, why) = become_confined(&words);
        panic!("{status}: {why}");
    }
    let folder = tempfile::tempdir().unwrap();
    let inner = folder.path().join("inner");
    fs::create_dir(&inner).unwrap();
    fs::write(inner.join("a"), "seen").unwrap();
    fs::write(folder.path().join("b"), "hidden").unwrap();
    let mut again = Command::new(std::env::current_exe().unwrap());
    let name = "linux::confine::the_program_takes_the_place_of_this_one";
    let done = again
        .args([name, "--exact", "--nocapture"])
        .env(FOLDER, &inner)
        .output()
        .unwrap();
    let said = String::from_utf8(done.stdout).unwrap();
    assert!(said.contains("seenrefused\n"), "{said}");
    assert!(!said.contains("hidden"), "{said}");
    assert_eq!(done.status.code(), Some(7));
}
