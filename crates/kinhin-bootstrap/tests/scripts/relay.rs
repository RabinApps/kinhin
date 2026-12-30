//! The runner of a job from Kinhin Relay: what its scripts say. `shell/relay.rs` runs them.

use std::collections::BTreeMap;

use kinhin_bootstrap::{BootstrapError, PushedForge, PushedRunner, runner_process_from_output};
use kinhin_domain::{ForgeId, RegistrationGuest, RunnerProcess};

use crate::request::Case;

/// The runner of one job, which starts like one of a scale set.
pub fn relay() -> Case {
    Case {
        forge: ForgeId::KinhinRelay,
        ..Case::scale_set()
    }
}

/// A runner that Relay registered for the job `r1`.
pub fn pushed(forge: PushedForge) -> PushedRunner {
    PushedRunner {
        forge,
        server: "https://git.example.com/sub".to_owned(),
        id: "7".to_owned(),
        uuid: Some("u-1".to_owned()),
        token: "it's-a-token".to_owned(),
        name: "relay \"$HOME\"".to_owned(),
        label: "rr-r1".to_owned(),
    }
}

type BreakIt = fn(&mut PushedRunner);

/// The one runner of a job that is not GitHub's.
pub fn relay_of(forge: PushedForge) -> Case {
    Case {
        runner_tokens: BTreeMap::from([("kinhin-1".to_owned(), pushed(forge).to_config())]),
        ..relay()
    }
}

#[test]
fn a_runner_has_its_status_written_down() {
    for (guest, state) in [
        (RegistrationGuest::LinuxContainer, "/var/run/kinhin-relay"),
        (RegistrationGuest::TartVm, "\"$HOME/.kinhin-relay\""),
    ] {
        let script = relay().build(guest).unwrap();
        let script = script.expose();
        for part in [
            format!("\nrm -f {state}/exit {state}/pid\n"),
            format!("; echo \"$?\" > {state}/exit) >/dev/null 2>&1 </dev/null &\n"),
        ] {
            assert!(script.contains(&part), "{part}\n{script}");
        }
        assert!(
            script.ends_with(&format!("\necho \"$runner_pid\" > {state}/pid")),
            "{script}"
        );
        // The server of a scale set tells when a runner is done.
        let other = Case::scale_set().build(guest).unwrap();
        assert!(!other.expose().contains("kinhin-relay"));
    }
}

#[test]
fn only_what_the_script_prints_is_understood() {
    for (output, expected) in [
        ("running\n", Some(RunnerProcess::Running)),
        ("exited 143\n", Some(RunnerProcess::Exited(Some(143)))),
        // The disk was full, or it is being written.
        ("exited \n", Some(RunnerProcess::Exited(None))),
        ("gone", Some(RunnerProcess::Gone)),
        ("", None),
        ("command not found", None),
    ] {
        assert_eq!(runner_process_from_output(output), expected, "{output:?}");
    }
}

#[test]
fn a_runner_without_a_config_is_refused() {
    let case = Case { runners: 2, ..relay() };
    let missing = BootstrapError::MissingJitConfig("kinhin-1-r1".to_owned());
    assert_eq!(case.build(RegistrationGuest::LinuxContainer).err(), Some(missing));
}

#[test]
fn a_runner_of_another_server_is_for_its_job_only() {
    for forge in [PushedForge::Gitea, PushedForge::GitLab] {
        assert_eq!(pushed(forge).check("r1"), Ok(()));
        let broken: [(BreakIt, &str); 5] = [
            (|runner| runner.token.clear(), "empty or has control characters"),
            (
                |runner| runner.name = "a\nb".to_owned(),
                "empty or has control characters",
            ),
            (|runner| runner.label = "rr-r2".to_owned(), "not for this job"),
            (
                |runner| runner.label = "x:docker://evil,rr-r1".to_owned(),
                "not for this job",
            ),
            (|runner| runner.label.clear(), "empty or has control characters"),
        ];
        for (break_it, expected) in broken {
            let mut runner = pushed(forge);
            break_it(&mut runner);
            let why = runner.check("r1").unwrap_err();
            assert!(why.contains(expected), "{why}");
        }
    }
    let nameless = |id: &str, uuid: Option<&str>, forge| PushedRunner {
        id: id.to_owned(),
        uuid: uuid.map(ToOwned::to_owned),
        ..pushed(forge)
    };
    let why = Err("it has no id or uuid for Gitea");
    assert_eq!(nameless("7", None, PushedForge::Gitea).check("r1"), why);
    assert_eq!(nameless("x", Some("u"), PushedForge::Gitea).check("r1"), why);
    assert_eq!(nameless("x", None, PushedForge::GitLab).check("r1"), Ok(()));
}

#[test]
fn a_runner_of_another_server_has_no_sandbox() {
    let case = Case {
        sandbox: true,
        ..relay_of(PushedForge::GitLab)
    };
    let refused = case.build(RegistrationGuest::LinuxContainer).err();
    assert_eq!(refused, Some(BootstrapError::SandboxedRelayRunner));
}

/// `shell/relay.rs` runs it, but only where there is a shell.
#[test]
fn a_runner_of_another_server_is_downloaded_checked_and_started() {
    for (forge, parts) in [
        (
            PushedForge::Gitea,
            [
                "https://gitea.com/gitea/runner/releases/download/v6.2.1/checksums.txt",
                r#""labels":["rr-r1:host"]"#,
                "daemon --once",
            ],
        ),
        (
            PushedForge::GitLab,
            [
                "https://gitlab-runner-downloads.s3.amazonaws.com/v19.7.0/release.sha256",
                "> .token",
                "--max-builds 1",
            ],
        ),
    ] {
        for (guest, state) in [
            (RegistrationGuest::LinuxContainer, "/var/run/kinhin-relay/pid"),
            (RegistrationGuest::TartVm, "\"$HOME/.kinhin-relay\"/pid"),
        ] {
            let script = relay_of(forge).build(guest).unwrap();
            let script = script.expose();
            for part in parts.into_iter().chain([state]) {
                assert!(script.contains(part), "{part} is not in: {script}");
            }
            assert!(!script.contains("{{"), "{script}");
        }
    }
}
