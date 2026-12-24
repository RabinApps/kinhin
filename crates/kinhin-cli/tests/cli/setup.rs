//! `setup repair host-agent`, with a server that has a release.

use std::fs;

use kinhin_daemon::HostAgentSource;
use kinhin_domain::{HostArch, HostOs};
use wiremock::matchers::path;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::world::{Outcome, World};

const COMMAND: [&str; 3] = ["setup", "repair", "host-agent"];
/// The SHA-256 of `abc`, from FIPS 180-2.
const DIGEST: &str = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";

async fn world(checksums: &str) -> (World, MockServer) {
    let server = MockServer::start().await;
    let folder = "/gitea/runner/releases/download/v9.9.9";
    for (at, body) in [
        (
            "/api/v1/repos/gitea/runner/releases/latest".to_owned(),
            r#"{"tag_name": "v9.9.9"}"#,
        ),
        (format!("{folder}/checksums.txt"), checksums),
        (format!("{folder}/gitea-runner-9.9.9-linux-amd64"), "abc"),
    ] {
        let answer = ResponseTemplate::new(200).set_body_string(body);
        Mock::given(path(at)).respond_with(answer).mount(&server).await;
    }
    let mut world = World::new();
    world.agent_source = HostAgentSource {
        releases: server.uri(),
        os: HostOs::Linux,
        arch: HostArch::X86_64,
        ..HostAgentSource::default()
    };
    (world, server)
}

fn printed(stdout: &str) -> Outcome {
    Outcome {
        code: 0,
        stdout: stdout.to_owned(),
        stderr: String::new(),
    }
}

#[tokio::test]
async fn the_agent_is_installed_once() {
    let (world, _server) = world(&format!("{DIGEST}  gitea-runner-9.9.9-linux-amd64\n")).await;
    let text = "installing the runner agent for host runs…\ninstalled gitea-runner 9.9.9\n";
    assert_eq!(world.run(&COMMAND).await, printed(text));
    let agent = format!("host-runner/gitea-runner{}", std::env::consts::EXE_SUFFIX);
    assert_eq!(fs::read(world.support().join(agent)).unwrap(), b"abc");
    let again = world.run(&COMMAND).await;
    assert_eq!(again, printed("host runner agent already installed\n"));
}

#[tokio::test]
async fn a_program_nobody_vouches_for_is_a_failure_of_the_runtime() {
    let (mut world, _server) = world("").await;
    let failed = world.run(&COMMAND).await;
    assert_eq!(failed.code, 4);
    let text = "kinhin: host runner agent install failed: could not determine the published SHA-256 for \
                gitea-runner-9.9.9-linux-amd64; refusing to install\n";
    assert_eq!(failed.stderr, text);

    // No system can say what is at such a path.
    world.set("KINHIN_SUPPORT_DIR", "a\0b");
    let failed = world.run(&COMMAND).await;
    assert_eq!((failed.code, failed.stdout.as_str()), (4, ""));
}
