//! `update`: `SelfUpdateTests`, with a server that has a signed release. `kinhin-core` tests how one is installed, so here
//! Windows Installer does it, which a test can script on every system.

use std::fmt::Write;
use std::fs;
use std::io::{self, BufReader, Read};
use std::path::PathBuf;
use std::sync::Arc;
use std::sync::mpsc::{Receiver, channel};

use aws_lc_rs::signature::{Ed25519KeyPair, KeyPair};
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use kinhin_core::paths::Platform;
use kinhin_core::update::ReleaseSource;
use kinhin_domain::BuildKind;
use kinhin_testkit::command::Reply;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use tokio::sync::mpsc::{UnboundedSender, unbounded_channel};
use wiremock::matchers::{path, path_regex};
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::world::{Outcome, Script, World, task};

/// The version of this program in a test, which no release has.
const CURRENT: &str = env!("CARGO_PKG_VERSION");
/// What a newer release has for each system, as far as these tests need it.
const FILES: [&str; 4] = [
    "kinhin_9.9.9_amd64.deb",
    "kinhin_9.9.9_arm64.deb",
    "kinhin-app-9.9.9-windows-x64.msi",
    "kinhin-app-9.9.9-windows-arm64.msi",
];

async fn publish(files: &[&str]) -> (MockServer, ReleaseSource) {
    let server = MockServer::start().await;
    let key = Ed25519KeyPair::generate().unwrap();
    let digest = Sha256::digest(b"package");
    let digest = digest
        .iter()
        .fold(String::new(), |text, byte| format!("{text}{byte:02x}"));
    let mut list = String::new();
    let serve = async |at: String, body: String| {
        let answer = ResponseTemplate::new(200).set_body_string(body);
        Mock::given(path(at)).respond_with(answer).mount(&server).await;
    };
    for name in files {
        writeln!(list, "{digest}  {name}").unwrap();
        serve(format!("/download/v9.9.9/{name}"), "package".to_owned()).await;
    }
    let signature = STANDARD.encode(key.sign(list.as_bytes()));
    serve("/latest/download/checksums.txt".to_owned(), list).await;
    serve("/latest/download/checksums.txt.sig".to_owned(), signature).await;
    let source = ReleaseSource::new(&server.uri(), &STANDARD.encode(key.public_key()));
    (server, source)
}

/// A release build that was installed in the way that `method` says, and a newer release.
async fn world(method: &str) -> (World, MockServer) {
    let (server, releases) = publish(&FILES).await;
    let world = World {
        build: BuildKind::Release,
        releases,
        ..installed(method)
    };
    (world, server)
}

fn installed(method: &str) -> World {
    let mut world = World::new();
    let folder = world.folder.path().join("program");
    fs::create_dir_all(&folder).unwrap();
    fs::write(folder.join("install-method"), method).unwrap();
    world.executable = Arc::new(move || Ok(folder.join("kinhin")));
    world
}

/// With a daemon of this user's, on Linux.
fn give_service(world: &mut World) -> PathBuf {
    world.platform = Platform::Linux;
    let unit = world.folder.path().join("home/.config/systemd/user/kinhin.service");
    fs::create_dir_all(unit.parent().unwrap()).unwrap();
    fs::write(&unit, "installed").unwrap();
    unit
}

fn lines(outcome: &Outcome) -> Vec<Value> {
    assert_eq!(outcome.stderr, "");
    let lines = outcome.stdout.lines();
    lines.map(|line| serde_json::from_str(line).unwrap()).collect()
}

fn printed(code: u8, stdout: &str) -> Outcome {
    Outcome {
        code,
        stdout: stdout.to_owned(),
        stderr: String::new(),
    }
}

fn failed(code: u8, why: &str) -> Outcome {
    Outcome {
        code,
        stdout: String::new(),
        stderr: format!("kinhin: {why}\n"),
    }
}

#[tokio::test]
async fn a_check_says_who_can_install_the_newer_version() {
    let debian = if cfg!(target_arch = "aarch64") {
        "arm64"
    } else {
        "amd64"
    };
    let command = format!("sudo apt install ./kinhin_9.9.9_{debian}.deb");
    let (world, server) = world("deb\n").await;
    let check = world.run(&["update", "--check", "--json"]).await;
    let expected = json!({
        "current": CURRENT, "latest": "9.9.9", "available": true, "source": "deb", "canApply": false,
        "command": command,
    });
    assert_eq!((check.code, check.json()), (1, expected));
    let text = format!(
        "kinhin 9.9.9 is available (this is {CURRENT}) — a package manager installed this kinhin; run: {command}\n"
    );
    assert_eq!(world.run(&["update", "--check"]).await, printed(1, &text));
    // It is left to the package manager.
    let why = format!("a package manager installed this kinhin; run: {command}");
    assert_eq!(world.run(&["update"]).await, failed(1, &why));
    let refused = world.run(&["update", "--yes", "--json"]).await;
    assert_eq!(
        (refused.code, lines(&refused)),
        (1, vec![json!({"code": 1, "error": why})])
    );
    assert!(world.runner.calls().is_empty());
    // Nothing but the names of files went to the server.
    for request in server.received_requests().await.unwrap() {
        assert!(request.body.is_empty() && !request.headers.contains_key("authorization"));
        assert_eq!(request.headers["user-agent"], "Kinhin/1.0");
    }

    let (world, _server) = self::world("msi").await;
    let check = world.run(&["update", "--check"]).await;
    let text = format!("kinhin 9.9.9 is available (this is {CURRENT}) — run: kinhin update\n");
    assert_eq!(check, printed(1, &text));
}

/// A release that a developer built, and one that nobody knows the origin of.
#[tokio::test]
async fn an_unknown_copy_is_told_where_the_new_version_is() {
    let (mut world, server) = world("snap").await;
    let page = format!("the new version is at {}/tag/v9.9.9\n", server.uri());
    for word in ["snap", "msi"] {
        fs::write(world.folder.path().join("program/install-method"), word).unwrap();
        let told = world.run(&["update", "--yes"]).await;
        assert_eq!((told.code, told.stdout.as_str()), (1, ""));
        assert!(told.stderr.ends_with(&page), "{told:?}");
        world.build = BuildKind::Debug;
    }
    let check = world.run(&["update", "--check", "--json"]).await.json();
    assert_eq!(
        (&check["source"], &check["canApply"]),
        (&json!("unmanaged"), &json!(false))
    );
    assert_eq!(check["command"], Value::Null);
}

#[tokio::test]
async fn the_newest_version_stays() {
    let name = format!("kinhin-{CURRENT}-arm64.dmg");
    let (_server, releases) = publish(&[&name]).await;
    let world = World {
        build: BuildKind::Release,
        releases,
        ..installed("msi")
    };
    let text = format!("kinhin {CURRENT} is up to date\n");
    for arguments in [&["update", "--check"][..], &["update"], &["update", "--yes"]] {
        assert_eq!(world.run(arguments).await, printed(0, &text));
    }
    let check = world.run(&["update", "--check", "--json"]).await;
    let expected = json!({
        "current": CURRENT, "latest": null, "available": false, "source": "msi", "canApply": false, "command": null,
    });
    assert_eq!((check.code, check.json()), (0, expected));
    let done = world.run(&["update", "--yes", "--json"]).await;
    let nothing = json!({"installed": null, "restartApp": false});
    assert_eq!((done.code, lines(&done)), (0, vec![nothing]));
}

#[tokio::test]
async fn the_app_for_macos_updates_itself() {
    let (world, server) = world("app").await;
    let why = "this kinhin is part of the app, which updates itself: open the app, and look for updates there";
    assert_eq!(world.run(&["update", "--check"]).await, printed(0, &format!("{why}\n")));
    assert_eq!(world.run(&["update", "--yes"]).await, failed(1, why));
    let check = world.run(&["update", "--check", "--json"]).await;
    assert_eq!((check.code, &check.json()["source"]), (0, &json!("app")));
    assert!(server.received_requests().await.unwrap().is_empty());
}

#[tokio::test]
async fn a_failure_is_one_document() {
    let mut world = installed("deb");
    // Nobody is there.
    let failed_check = world.run(&["update", "--check", "--json"]).await;
    let document = failed_check.json();
    assert_eq!((failed_check.code, &document["code"]), (4, &json!(4)));
    let why = document["error"].as_str().unwrap();
    assert!(
        why.starts_with("could not download http://127.0.0.1:1/latest/download/checksums.txt: "),
        "{why}"
    );
    world.releases = ReleaseSource::new("http://127.0.0.1:1", "");
    let unstamped = world.run(&["update"]).await;
    assert_eq!(unstamped.code, 4);
    assert!(
        unstamped.stderr.contains("this build has no update key"),
        "{unstamped:?}"
    );

    let needed = world.run(&["update", "--json"]).await;
    assert_eq!(
        (needed.code, &needed.json()["error"]),
        (2, &json!("--json needs --check or --yes"))
    );
    world.is_deaf = true;
    assert_eq!(world.run(&["update"]).await.code, 1);
    world.executable = Arc::new(|| Err(io::ErrorKind::NotFound.into()));
    assert_eq!(world.run(&["update"]).await.code, 4);
}

#[tokio::test]
async fn an_update_without_a_terminal_reports_each_step() {
    let (mut world, _server) = world("msi\r\n").await;
    give_service(&mut world);
    let done = world.run(&["update", "--yes", "--json"]).await;
    let steps = [
        json!({"step": "download", "fraction": 0.0}),
        json!({"step": "download", "fraction": 1.0}),
        json!({"step": "verify"}),
        json!({"step": "install"}),
        json!({"installed": "9.9.9", "restartApp": true}),
    ];
    assert_eq!((done.code, lines(&done)), (0, steps.to_vec()));
    let calls = world.runner.calls();
    // The daemon is left alone, because nobody asked.
    assert_eq!((calls.len(), calls[0][1].as_str()), (1, "/i"));

    world.runner.on("/i", [Reply::fails(1602, "")]);
    let refused = world.run(&["update", "--yes", "--json"]).await;
    let why = json!({"code": 4, "error": "the installation was cancelled; nothing was changed"});
    assert_eq!((refused.code, lines(&refused).pop()), (4, Some(why)));
}

#[tokio::test]
async fn a_person_is_asked_first() {
    let (mut world, _server) = world("msi").await;
    let needs = world.run(&["update"]).await;
    assert_eq!(
        needs,
        failed(2, "kinhin update needs --yes when stdin is not a terminal")
    );

    world.is_interactive = true;
    let question = format!("Install kinhin 9.9.9 in the place of {CURRENT}? [y/N]: ");
    for answer in ["", "n\n", "\n"] {
        world.answers = answer.to_owned();
        let text = format!("{question}cancelled — nothing was changed\n");
        assert_eq!(world.run(&["update"]).await, printed(0, &text));
    }
    assert!(world.runner.calls().is_empty());

    world.answers = "Yes\n".to_owned();
    let steps = "downloading kinhin 9.9.9\nchecking it\ninstalling it\nkinhin 9.9.9 is installed\n";
    let text = format!("{question}{steps}");
    assert_eq!(world.run(&["update"]).await, printed(0, &text));
    give_service(&mut world);
    let hint = "the daemon that runs is still the old version until: kinhin daemon restart\n";
    let text = format!("{question}{steps}{hint}");
    assert_eq!(world.run(&["update"]).await, printed(0, &text));
}

/// The new program does it, with its drain and without `--force`, so that no job is cut short.
#[tokio::test]
async fn the_daemon_is_restarted_when_that_is_asked_for() {
    let (mut world, _server) = world("msi").await;
    let restart = ["update", "--yes", "--restart-daemon"];
    let steps = "downloading kinhin 9.9.9\nchecking it\ninstalling it\n";
    // There is none.
    let text = format!("{steps}kinhin 9.9.9 is installed\n");
    assert_eq!(world.run(&restart).await, printed(0, &text));
    let in_json = [&restart[..], &["--json"]].concat();
    let done = world.run(&in_json).await;
    let last = json!({"installed": "9.9.9", "restartApp": true, "daemonRestarted": false});
    assert_eq!((done.code, lines(&done).pop()), (0, Some(last)));

    give_service(&mut world);
    let said = "daemon restarted (version 9.9.9)\n";
    world.runner.on(
        "restart",
        [
            Reply::says(said),
            Reply::says(said),
            Reply::fails(4, "a line\nkinhin: 2 task run(s)\n"),
            Reply::Missing,
        ],
    );
    let text = format!("{steps}restarting the daemon\nkinhin 9.9.9 is installed\n{said}");
    assert_eq!(world.run(&restart).await, printed(0, &text));
    let program = world.folder.path().join("program").join("kinhin").display().to_string();
    assert_eq!(
        *world.runner.calls().last().unwrap(),
        [program.as_str(), "daemon", "restart"]
    );
    let done = world.run(&in_json).await;
    let expected = [
        json!({"step": "restart"}),
        json!({"installed": "9.9.9", "restartApp": true, "daemonRestarted": true}),
    ];
    let documents = lines(&done);
    assert_eq!((done.code, &documents[documents.len() - 2..]), (0, &expected[..]));

    // The new version is installed all the same.
    let done = world.run(&in_json).await;
    let expected = json!({
        "installed": "9.9.9", "restartApp": true, "daemonRestarted": false, "daemonError": "2 task run(s)",
    });
    assert_eq!((done.code, lines(&done).pop()), (4, Some(expected)));
    let done = world.run(&restart).await;
    assert_eq!(done.code, 4);
    assert!(done.stdout.ends_with("kinhin 9.9.9 is installed\n"), "{done:?}");
    let note = "kinhin: the daemon was not restarted: Failed to launch process: ";
    assert!(done.stderr.starts_with(note), "{done:?}");
    assert!(done.stderr.ends_with("\nrun: kinhin daemon restart\n"), "{done:?}");
}

/// Nor is a daemon needed whose settings make sense.
#[tokio::test]
async fn a_package_that_cannot_be_downloaded_changes_nothing() {
    let (mut world, server) = world("msi").await;
    give_service(&mut world);
    world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    assert_eq!(world.run(&["update", "--yes"]).await.code, 0);
    let calls = world.runner.calls();
    let gone = Mock::given(path_regex("msi$")).respond_with(ResponseTemplate::new(404));
    gone.with_priority(1).mount(&server).await;
    let failed = world.run(&["update", "--yes", "--restart-daemon"]).await;
    assert_eq!((failed.code, failed.stdout.as_str()), (4, "downloading kinhin 9.9.9\n"));
    assert!(failed.stderr.starts_with("kinhin: could not download "), "{failed:?}");
    assert_eq!(world.runner.calls(), calls);
}

/// Windows does not replace a program that runs. So the daemon ends first, and this program starts it again.
#[tokio::test]
async fn on_windows_the_daemon_ends_before_its_program_is_replaced() {
    let (mut world, _server) = world("msi").await;
    let fleet = |tasks: i64| {
        let mut fleet = crate::start::status(true, false);
        fleet["runningTasks"] = json!(tasks);
        Ok(Some(fleet))
    };
    let pong = Ok(Some(json!({"pong": true, "version": "9.9.9"})));
    let daemon = Script::new(&[("status", fleet(0)), ("ping", pong)]);
    world.platform = Platform::Windows;
    world.daemon = Some(daemon.clone());
    let who = || Reply::says("\"pc\\me\",\"S-1-5-21-1\"\r\n");
    world.runner.on("/user", [who()]);
    world.write("daemon-service.json", "{}");
    assert!(task(&world).exists());
    let restart = ["update", "--yes", "--restart-daemon"];
    let steps = |world: &World| -> Vec<String> {
        let calls = world.runner.calls().into_iter().map(|call| call[1].clone());
        calls.filter(|step| step == "/i" || step == "/Run").collect()
    };

    let done = world.run(&restart).await;
    let text = "downloading kinhin 9.9.9\nchecking it\nstopping the daemon\ninstalling it\nrestarting the daemon\n\
                kinhin 9.9.9 is installed\ndaemon restarted (version 9.9.9)\n";
    assert_eq!(done, printed(0, text));
    assert_eq!(steps(&world), ["/i", "/Run"]);
    assert_eq!(daemon.calls(), ["status", "drain", "status", "status", "shutdown"]);

    // The old one runs again when nothing was installed, or it is said why not.
    world.runner.on("/i", [Reply::fails(1602, "")]);
    world.runner.on("/Run", [Reply::says(""), Reply::fails(1, "no")]);
    let in_json = [&restart[..], &["--json"]].concat();
    let refused = world.run(&in_json).await;
    let why = "the installation was cancelled; nothing was changed";
    let last = [
        json!({"step": "install"}),
        json!({"step": "restart"}),
        json!({"code": 4, "error": why}),
    ];
    let documents = lines(&refused);
    assert_eq!((refused.code, &documents[documents.len() - 3..]), (4, &last[..]));
    assert_eq!(steps(&world), ["/i", "/Run", "/i", "/Run"]);
    let refused = world.run(&restart).await;
    let warning = "the daemon was stopped for the update and does not run: ";
    assert!(
        refused.stderr.contains(warning) && refused.stderr.ends_with(&format!("kinhin: {why}\n")),
        "{refused:?}"
    );

    // Without the wish, the daemon is left alone.
    let calls = daemon.calls().len();
    world.run(&["update", "--yes"]).await;
    assert_eq!(daemon.calls().len(), calls);

    // Nothing is installed over a daemon that does not end, or after a Ctrl-C.
    world.runner.on("/V", [Reply::Missing]);
    let installed = steps(&world).len();
    assert_eq!(world.run(&restart).await.code, 4);
    world.daemon = Some(Script::new(&[("status", fleet(1))]));
    let (interrupt, interrupts) = unbounded_channel();
    *world.interrupts.lock().unwrap() = Some(interrupts);
    let ask = async {
        // Once the daemon waits for its task.
        while !world.daemon.as_ref().unwrap().calls().contains(&"drain".to_owned()) {
            tokio::task::yield_now().await;
        }
        interrupt.send(()).unwrap();
    };
    let (stopped, ()) = tokio::join!(world.run(&restart), ask);
    assert_eq!(
        (stopped.code, stopped.stderr.as_str()),
        (130, "kinhin: cancelled; nothing was changed\n")
    );
    assert_eq!(steps(&world).len(), installed);
}

/// A terminal where Ctrl-C is pressed in the place of an answer.
pub struct Interrupted {
    pub interrupt: UnboundedSender<()>,
    /// Ends when the test does.
    pub is_open: Receiver<()>,
}

impl Read for Interrupted {
    fn read(&mut self, _: &mut [u8]) -> io::Result<usize> {
        self.interrupt.send(()).unwrap();
        self.is_open.recv().unwrap_err();
        Ok(0)
    }
}

/// Ctrl-C while it looks, and while it waits for an answer.
#[tokio::test]
async fn an_update_can_be_interrupted() {
    let (mut world, _server) = world("msi").await;
    let interrupted = async |world: &World, arguments: &[&str]| {
        let (interrupt, interrupts) = unbounded_channel();
        interrupt.send(()).unwrap();
        *world.interrupts.lock().unwrap() = Some(interrupts);
        world.run(arguments).await
    };
    let why = "cancelled; nothing was changed";
    assert_eq!(interrupted(&world, &["update", "--check"]).await, failed(130, why));
    let document = interrupted(&world, &["update", "--yes", "--json"]).await;
    assert_eq!(
        (document.code, lines(&document)),
        (130, vec![json!({"code": 130, "error": why})])
    );
    let (interrupt, interrupts) = unbounded_channel();
    *world.interrupts.lock().unwrap() = Some(interrupts);
    world.is_interactive = true;
    let (_open, is_open) = channel();
    *world.stdin.lock().unwrap() = Some(Box::new(BufReader::new(Interrupted { interrupt, is_open })));
    let asked = world.run(&["update"]).await;
    let question = format!("Install kinhin 9.9.9 in the place of {CURRENT}? [y/N]: ");
    assert!(asked.stdout.contains(&question) || asked.stderr.contains(&question));
    assert_eq!(
        (asked.code, asked.stderr.ends_with(&format!("kinhin: {why}\n"))),
        (130, true)
    );
    assert!(world.runner.calls().is_empty());
}
