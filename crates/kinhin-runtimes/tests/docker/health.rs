//! What Docker's health says to do about a missing or unusable Docker, on each host: `DockerHealthTests` in Swift.

use std::env::consts::EXE_SUFFIX;
use std::io::ErrorKind;

use kinhin_core::executable::TRUSTED_DIRECTORIES;
use kinhin_domain::{HostOs, Runtime, RuntimeHealth};
use kinhin_runtimes::DockerVersions;
use kinhin_testkit::os::Call;

use crate::fake::{Answer, failure, ok};
use crate::{Bench, make_executable};

const DOWN: &str = "Cannot connect to the Docker daemon";
const MAC_DOWN: &str = "the Docker daemon is not reachable — start Docker Desktop (or: colima start)";
const LINUX_DOWN: &str = "the Docker daemon is not reachable — start it with: sudo systemctl start docker";
const WINDOWS_DOWN: &str = "the Docker daemon is not reachable — start Docker Desktop";
const HOSTS: [HostOs; 3] = [HostOs::MacOs, HostOs::Linux, HostOs::Windows];

async fn broken(bench: &Bench) -> String {
    let RuntimeHealth::Broken(why) = bench.runtime().health().await else {
        panic!("not broken");
    };
    why
}

// DockerRuntimeTests.testHealthReadyWhenInfoSucceeds
#[tokio::test]
async fn a_daemon_that_answers_is_ready() {
    for os in HOSTS {
        let bench = Bench::new(os);
        assert_eq!(bench.runtime().health().await, RuntimeHealth::Ready);
        let lines: Vec<_> = bench.docker.calls().iter().map(crate::fake::Call::line).collect();
        assert_eq!(lines[0], "info --format {{.ServerVersion}}");
        assert_eq!(lines.len() == 2, os == HostOs::Windows, "{lines:?}");
    }
}

#[tokio::test]
async fn a_missing_docker_names_what_to_install() {
    for (os, fix) in [
        (
            HostOs::MacOs,
            "install Docker Desktop (or colima: brew install colima && colima start)",
        ),
        (HostOs::Linux, "kinhin setup repair docker"),
        (HostOs::Windows, "install Docker Desktop"),
    ] {
        let mut bench = Bench::new(os);
        bench.settings.binary = Some("/nonexistent/docker".into());
        let missing = RuntimeHealth::Missing {
            tool: "docker".to_owned(),
            fix: fix.to_owned(),
        };
        assert_eq!(bench.runtime().health().await, missing);
        assert_eq!(bench.docker.calls().len(), 0);
    }
}

// testOnLinuxEachProblemNamesItsOwnFix and testOnAMacTheAdviceIsDockerDesktopOrColima
#[tokio::test]
async fn an_unusable_docker_names_the_fix_for_this_host() {
    let refused =
        "Docker refuses this user — run `kinhin setup repair docker`, then log out of every session and back in";
    let podman = "the docker command here is Podman's stand-in, which kinhin does not support";
    let denied = "permission denied while trying to connect to the docker API at unix:///var/run/docker.sock";
    let ssh_denied = "ssh: git@example.com: Permission denied (publickey)";
    let (docker_says, podman_says) = ("Docker version 29.1.3, build 1\n", "podman version 4.9.3\n");
    for (os, info, version, expected) in [
        (HostOs::Linux, failure(DOWN), docker_says, LINUX_DOWN),
        (HostOs::Linux, failure(denied), docker_says, refused),
        (
            HostOs::Linux,
            failure("PERMISSION DENIED: /run/docker.sock"),
            docker_says,
            refused,
        ),
        (HostOs::Linux, failure(ssh_denied), docker_says, LINUX_DOWN),
        (HostOs::Linux, failure(DOWN), podman_says, podman),
        // The command succeeded and named no server.
        (HostOs::Linux, ok(" \n"), docker_says, LINUX_DOWN),
        (HostOs::MacOs, failure(denied), podman_says, MAC_DOWN),
        (HostOs::Windows, failure(DOWN), docker_says, WINDOWS_DOWN),
    ] {
        let bench = Bench::new(os);
        bench.docker.always("info", info);
        bench.docker.always("--version", ok(version));
        assert_eq!(broken(&bench).await, expected, "{os:?} {version}");
        let asks_for_the_version = bench.docker.verbs().contains(&"--version".to_owned());
        assert_eq!(asks_for_the_version, os == HostOs::Linux && expected != refused);
    }
}

#[tokio::test]
async fn a_docker_that_does_not_run_at_all_is_logged() {
    let bench = Bench::new(HostOs::Linux);
    bench.docker.next("", [Answer::Missing, Answer::Missing]);
    assert_eq!(broken(&bench).await, LINUX_DOWN);
    let logged = bench.logged();
    assert_eq!(logged.len(), 2, "{logged:?}");
    assert!(logged[0].starts_with("docker: daemon probe failed: Failed to launch process: "));
    assert!(logged[1].starts_with("docker: could not read the docker command's version: Failed to launch process: "));
}

// testADaemonThatStaysDownIsAskedForItsVersionOnce
#[tokio::test]
async fn a_daemon_that_stays_down_is_asked_for_its_version_once() {
    let mut bench = Bench::new(HostOs::Linux);
    bench.settings.binary = None;
    let directory = bench.disk.path().join("bin");
    std::fs::create_dir(&directory).unwrap();
    make_executable(&directory.join(format!("docker{EXE_SUFFIX}")));
    bench.host.path = Some(directory.into_os_string());
    let installed = bench.disk.path().join("home/.docker/bin");
    std::fs::create_dir_all(&installed).unwrap();
    make_executable(&installed.join(format!("docker{EXE_SUFFIX}")));
    bench.docker.always("info", failure(DOWN));
    // One that fails is not remembered.
    bench.docker.next("--version", [Answer::Result(failure(""))]);
    bench.docker.always("--version", ok("Docker version 29.1.3\n"));

    let runtime = bench.runtime();
    let versions_asked = || bench.docker.verbs().iter().filter(|verb| *verb == "--version").count();
    // This machine may have a Docker of its own, which is not the one to find.
    let hide = |also_on_path: usize| {
        for nth in 1..=TRUSTED_DIRECTORIES.len() + also_on_path {
            bench.files.fail(Call::CheckExecutable, nth, ErrorKind::NotFound);
        }
    };
    for expected in [1, 2, 2, 2] {
        hide(0);
        let health = runtime.health().await;
        assert_eq!(health, RuntimeHealth::Broken(LINUX_DOWN.to_owned()));
        assert_eq!(versions_asked(), expected);
    }
    // Another command at another path is asked again.
    hide(1);
    runtime.health().await;
    assert_eq!(versions_asked(), 3);
    assert_ne!(
        bench.docker.calls()[0].program,
        bench.docker.calls().last().unwrap().program
    );
}

// Step 7 of the Windows plan; Swift has no Windows host.
#[tokio::test]
async fn windows_containers_are_refused_with_the_way_out() {
    let switch = "Docker runs Windows containers, and kinhin needs Linux ones — choose \"Switch to Linux containers\" in \
                  Docker Desktop's menu";
    for (answer, expected) in [
        (Answer::Result(ok("windows\r\n")), switch),
        (Answer::Result(failure(DOWN)), WINDOWS_DOWN),
        (Answer::Missing, WINDOWS_DOWN),
    ] {
        let bench = Bench::new(HostOs::Windows);
        bench.docker.next("OSType", [answer]);
        assert_eq!(broken(&bench).await, expected);
    }
}

// DockerVersionsTests, "Probe"
#[tokio::test]
async fn the_daemon_is_asked_for_its_versions() {
    let bench = Bench::new(HostOs::Linux);
    let runtime = bench.runtime();
    let runc = r#"{"Components":[{"Name":"runc","Version":"1.3.2"}]}"#;
    let answers = [ok(runc), ok("<no value>"), failure(DOWN)].map(Answer::Result);
    bench
        .docker
        .next("version", answers.into_iter().chain([Answer::Missing]));

    let versions = DockerVersions {
        desktop: None,
        runc: Some("1.3.2".to_owned()),
    };
    assert_eq!(runtime.versions().await.unwrap(), Some(versions));
    assert_eq!(
        bench.docker.calls()[0].arguments,
        ["version", "--format", "{{json .Server}}"]
    );
    assert_eq!(runtime.versions().await.unwrap(), None);
    assert_eq!(
        runtime.versions().await.unwrap_err().to_string(),
        "docker: reading the daemon's versions failed: Cannot connect to the Docker daemon"
    );
    assert!(runtime.versions().await.is_err());
    bench
        .settings
        .binary
        .as_ref()
        .map(std::fs::remove_file)
        .unwrap()
        .unwrap();
    assert!(runtime.versions().await.is_err(), "not installed");
}
