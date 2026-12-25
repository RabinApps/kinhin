//! `setup repair docker`, `container` and `tart`. `SetupRepairCommandTests` and `SetupRepairLinuxDockerTests`.

use std::sync::{Arc, Mutex};

use kinhin_domain::{HostArch, HostFacts, HostOs, OsVersion};
use kinhin_testkit::command::Reply;
use tokio::sync::mpsc::unbounded_channel;

use crate::world::{Outcome, World};

fn host(os: HostOs, major: u32) -> HostFacts {
    HostFacts {
        os,
        arch: HostArch::Arm64,
        memory_gb: 16,
        os_version: OsVersion {
            major,
            minor: 0,
            patch: 0,
        },
    }
}

/// Finds these programs, and those that a command installs.
fn find(world: &mut World, programs: &'static [&'static str], installs: &'static [&'static str]) {
    let runner = world.runner.clone();
    world.tools.find = Arc::new(move |name| {
        let is_there = programs.contains(&name) || installs.contains(&name) && !runner.calls().is_empty();
        is_there.then(|| format!("/opt/{name}").into())
    });
}

/// A Mac with Homebrew and `programs`.
fn mac(major: u32, programs: &'static [&'static str], installs: &'static [&'static str]) -> World {
    let mut world = World::new();
    world.tools.facts = host(HostOs::MacOs, major);
    find(&mut world, programs, installs);
    world
}

fn commands(world: &World) -> Vec<String> {
    world.runner.calls().iter().map(|call| call.join(" ")).collect()
}

async fn repair(world: &World, arguments: &[&str]) -> Outcome {
    world.run(&[&["setup", "repair"], arguments].concat()).await
}

#[tokio::test]
async fn docker_is_installed_unless_it_is_there() {
    let world = mac(27, &["brew"], &["docker"]);
    let done = repair(&world, &["docker", "--method", "orbstack"]).await;
    let text = "installing OrbStack: brew install --cask orbstack\nA faster, lighter Docker for Mac. Open OrbStack \
                once after installing.\ninstalled Docker\n";
    assert_eq!((done.code, done.stdout.as_str(), done.stderr.as_str()), (0, text, ""));
    assert_eq!(commands(&world), ["/opt/brew install --cask orbstack"]);
    let again = repair(&world, &["docker"]).await;
    assert_eq!(
        (again.code, again.stdout.as_str()),
        (0, "Docker is already installed\n")
    );
    assert_eq!(commands(&world).len(), 1);
}

/// `scripts/golden/expected/setup.txt`
#[tokio::test]
async fn a_method_that_there_is_not_is_a_wrong_command_line() {
    let world = mac(27, &["docker"], &[]);
    let wrong = repair(&world, &["docker", "--method", "nosuch"]).await;
    let text = "kinhin: 'nosuch' is not a way to install Docker. Use one of: desktop, orbstack, colima\n";
    assert_eq!((wrong.code, wrong.stderr.as_str()), (2, text));
    for arguments in [&["nosuch"][..], &["container", "--nope"], &["tart", "--yes"], &[]] {
        assert_eq!(repair(&world, arguments).await.code, 2, "{arguments:?}");
    }
}

#[tokio::test]
async fn tart_comes_with_softnet() {
    let world = mac(27, &["brew"], &["tart"]);
    let done = repair(&world, &["tart"]).await;
    assert_eq!(done.code, 0, "{done:?}");
    assert!(
        done.stdout
            .starts_with("installing tart via Homebrew: brew tap openai/tools && ")
    );
    assert!(
        done.stdout
            .contains("\ninstalled tart. Runs macOS jobs in virtual machines.")
    );
    assert_eq!(
        commands(&world).last().unwrap(),
        "/opt/brew install openai/tools/softnet"
    );

    let world = mac(27, &["brew", "tart"], &[]);
    let added = repair(&world, &["tart"]).await;
    let text = "tart is already installed\ninstalling Softnet: brew install openai/tools/softnet\ninstalled Softnet. \
                Give it root (one-time): sudo chown root ";
    assert!(added.code == 0 && added.stdout.starts_with(text), "{added:?}");
    assert_eq!(commands(&world), ["/opt/brew install openai/tools/softnet"]);

    let world = mac(27, &["tart", "softnet"], &[]);
    let kept = repair(&world, &["tart"]).await;
    let text = "tart is already installed\nSoftnet is installed. If strict VMs don't start, give it root (one-time): ";
    assert!(kept.code == 0 && kept.stdout.starts_with(text), "{kept:?}");
    let old = repair(&mac(15, &["tart"], &[]), &["tart"]).await;
    let text = "tart is already installed\nTart is installed, but Softnet can't be set up here: Tart needs macOS 26";
    assert!(old.code == 0 && old.stdout.starts_with(text), "{old:?}");
}

#[tokio::test]
async fn what_cannot_be_installed_is_a_failure_of_the_runtime() {
    let world = mac(27, &["brew", "container"], &[]);
    let there = repair(&world, &["container"]).await;
    assert_eq!(
        (there.code, there.stdout.as_str()),
        (0, "Apple container is already installed\n")
    );
    let old = repair(&mac(15, &["brew"], &[]), &["container"]).await;
    assert_eq!(old.code, 4);
    assert!(
        old.stderr.starts_with("kinhin: Apple container needs macOS 26"),
        "{old:?}"
    );
    let world = mac(27, &["brew", "tart"], &[]);
    world.runner.on("install", [Reply::fails(1, "Error: no network")]);
    let failed = repair(&world, &["tart"]).await;
    let text = "kinhin: brew install openai/tools/softnet failed: Error: no network\n";
    assert_eq!((failed.code, failed.stderr.as_str()), (4, text));
    let failed = repair(&world, &["docker"]).await;
    assert_eq!(failed.code, 4);
}

#[tokio::test]
async fn a_request_to_end_stops_the_install() {
    let mut world = mac(27, &["brew"], &[]);
    world.runner.on("install", [Reply::Hangs]);
    let (ask, asked) = unbounded_channel();
    ask.send(()).unwrap();
    *world.interrupts.lock().unwrap() = Some(asked);
    let ended = repair(&world, &["docker"]).await;
    assert_eq!(ended.code, 130);
    assert_eq!(ended.stderr, "cancelled — what was installed by then stays\n");
    world.redactor = || Err(regex::Error::Syntax("no such class".to_owned()));
    assert_eq!(repair(&world, &["docker"]).await.code, 1);
    world.redactor = kinhin_core::redact::LogRedactor::new;
    world.is_deaf = true;
    assert_eq!(repair(&world, &["docker"]).await.code, 1);
}

type Lines = Arc<Mutex<Vec<String>>>;

#[tokio::test]
async fn nobody_joins_a_group_who_is_not_known() {
    let (mut world, ran) = ubuntu();
    find(&mut world, &["sudo"], &[]);
    world.runner = Arc::default();
    let lost = repair(&world, &["docker", "--yes"]).await;
    assert_eq!(lost.code, 4);
    assert!(lost.stderr.contains("Could not read your user name"), "{lost:?}");
    let wrong = repair(&world, &["docker", "--method", "colima"]).await;
    let text = "kinhin: 'colima' is not a way to install Docker. Use one of: engine\n";
    assert_eq!((wrong.code, wrong.stderr.as_str()), (2, text));
    assert!(ran.lock().unwrap().is_empty());
}

/// Ubuntu, whose user is `me`, and what ran in the terminal.
fn ubuntu() -> (World, Lines) {
    let mut world = World::new();
    world.tools.facts = host(HostOs::Linux, 6);
    find(&mut world, &["id", "sudo"], &[]);
    let root = &world.tools.root;
    std::fs::create_dir_all(root.join("etc")).unwrap();
    std::fs::create_dir_all(root.join("run/systemd/system")).unwrap();
    std::fs::write(root.join("etc/os-release"), "ID=ubuntu\nVERSION_ID=24.04\n").unwrap();
    world.runner.on("-un", [Reply::says("me\n")]);
    world.runner.on("-nG", [Reply::says("me\n")]);
    (world.is_interactive, world.shows_in_terminal) = (true, true);
    let lines = Lines::default();
    let ran = lines.clone();
    world.tools.in_terminal = Arc::new(move |line| {
        ran.lock().unwrap().push(line.join(" "));
        Ok(())
    });
    (world, lines)
}

const SHOWN: &str = "To install Docker from Ubuntu's packages, kinhin would run:

  sudo apt-get update
  sudo apt-get install -y --no-remove docker.io docker-buildx
  sudo usermod -aG docker me

Anyone in the docker group can control this whole machine, like root. kinhin needs that access to run jobs.
";

#[tokio::test]
async fn nothing_runs_as_root_without_a_yes() {
    let (mut world, ran) = ubuntu();
    for answer in ["", "\n", "n\n", "no\n", "yep\n", "docker\n"] {
        world.answers = answer.to_owned();
        let kept = repair(&world, &["docker"]).await;
        let expected = format!("{SHOWN}Run these commands? [y/N]\nnothing was changed\n");
        assert_eq!((kept.code, kept.stdout), (0, expected), "{answer:?}");
    }
    world.answers = "y\n".to_owned();
    for (is_interactive, shows_in_terminal) in [(false, true), (true, false)] {
        (world.is_interactive, world.shows_in_terminal) = (is_interactive, shows_in_terminal);
        let refused = repair(&world, &["docker"]).await;
        assert_eq!((refused.code, refused.stdout.as_str()), (2, SHOWN));
        assert!(refused.stderr.contains("add --yes to run the commands"), "{refused:?}");
    }
    assert!(ran.lock().unwrap().is_empty());
}

#[tokio::test]
async fn a_yes_runs_the_commands_that_were_shown() {
    let (mut world, ran) = ubuntu();
    for answer in ["y\n", " YES \n"] {
        world.answers = answer.to_owned();
        let done = repair(&world, &["docker"]).await;
        assert_eq!(done.code, 0, "{done:?}");
        assert!(done.stdout.contains("\n\nDone. Log out of every session"), "{done:?}");
        let ran: Vec<_> = ran.lock().unwrap().drain(..).collect();
        assert_eq!(
            ran,
            [
                "/opt/sudo apt-get update",
                "/opt/sudo apt-get install -y --no-remove docker.io docker-buildx",
                "/opt/sudo usermod -aG docker me"
            ]
        );
    }
    // Nobody can type a password there.
    world.is_interactive = false;
    assert_eq!(repair(&world, &["docker", "--yes"]).await.code, 0);
    let lines = ran.lock().unwrap().clone();
    assert_eq!(lines.first().unwrap(), "/opt/sudo -n apt-get update");
}

#[tokio::test]
async fn a_command_that_fails_is_the_last_one() {
    let (mut world, ran) = ubuntu();
    let lines = ran.clone();
    world.tools.in_terminal = Arc::new(move |line| {
        lines.lock().unwrap().push(line.join(" "));
        Err("exit status: 100".to_owned())
    });
    let failed = repair(&world, &["docker", "--yes"]).await;
    let text = "kinhin: sudo apt-get update failed: exit status: 100\n";
    assert_eq!((failed.code, failed.stderr.as_str()), (4, text));
    assert_eq!(ran.lock().unwrap().len(), 1);
    world.tools.in_terminal = Arc::new(|_| panic!("a bug"));
    assert_eq!(repair(&world, &["docker", "--yes"]).await.code, 4);
    find(&mut world, &["id"], &[]);
    let missing = repair(&world, &["docker", "--yes"]).await;
    let text = "kinhin: sudo apt-get update failed: sudo was not found\n";
    assert_eq!((missing.code, missing.stderr.as_str()), (4, text));
}

#[tokio::test]
async fn a_docker_that_works_or_cannot_be_installed_is_left_alone() {
    let (mut world, ran) = ubuntu();
    world.set("SUDO_USER", "me");
    std::fs::write(world.tools.root.join("etc/os-release"), "ID=debian\n").unwrap();
    let stopped = repair(&world, &["docker", "--yes"]).await;
    assert_eq!(stopped.code, 4);
    assert!(
        stopped.stderr.contains("https://docs.docker.com/engine/install/"),
        "{stopped:?}"
    );
    find(&mut world, &["id", "docker"], &[]);
    world.runner.on("info", [Reply::says("29.1.3\n")]);
    let there = repair(&world, &["docker"]).await;
    let text = "Docker is already installed, and you can use it\n";
    assert_eq!((there.code, there.stdout.as_str()), (0, text));
    assert!(ran.lock().unwrap().is_empty());
}
