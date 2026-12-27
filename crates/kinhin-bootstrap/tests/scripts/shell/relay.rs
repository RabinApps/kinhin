//! The runner of a job from Kinhin Relay, which is asked how it ended. It starts like one of a scale set.

use kinhin_bootstrap::{runner_process_from_output, runner_process_script};
use kinhin_domain::{RegistrationGuest, RunnerProcess};

use super::*;

/// Runs until it is told to end, with the status `$KH_STATUS`.
const RUN: &str = r#"#!/bin/bash
printf '%s' "$ACTIONS_RUNNER_INPUT_JITCONFIG" > config
[ -z "${KH_DIES:-}" ] || { echo "job was cancelled"; exit 1; }
: > "$KH_ROOT/started"
while [ -d "$KH_ROOT" ] && [ ! -e "$KH_ROOT/done" ]; do sleep 0.01; done
exit "${KH_STATUS:-0}"
"#;

fn relay() -> Case {
    Case {
        forge: ForgeId::KinhinRelay,
        ..Case::scale_set()
    }
}

/// The script of `case`, and the one that asks for its runner before and after that ends.
fn script(guest: &Guest, case: &Case, kind: RegistrationGuest) -> String {
    let wait = "until ! kill -0 \"$runner_pid\" 2>/dev/null || [ -e \"$KH_ROOT/started\" ]; do sleep 0.01; done";
    let script = case.build(kind).unwrap();
    let script = script.expose().replace("sleep 2\n", &format!("{wait}\n"));
    let ask = runner_process_script();
    let script =
        format!("{script}\n({ask}) > \"$KH_ROOT/first\"\n: > \"$KH_ROOT/done\"\nwait\n({ask}) > \"$KH_ROOT/last\"\n");
    // Only root can write to the folder of the numbers.
    script.replace("/var/run", &guest.path("run").display().to_string())
}

fn said(guest: &Guest, name: &str) -> Option<RunnerProcess> {
    runner_process_from_output(&guest.read(name))
}

fn guest(kind: RegistrationGuest) -> Guest {
    let guest = Guest::new();
    guest.write_program("actions-runner/run.sh", RUN);
    if kind == RegistrationGuest::TartVm {
        fs::rename(guest.path("actions-runner"), guest.path("home/actions-runner")).unwrap();
    }
    guest
}

#[test]
fn a_runner_says_that_it_runs_and_then_how_it_ended() {
    let sandboxed = Case {
        sandbox: true,
        ..relay()
    };
    let mut cases = vec![
        (relay(), RegistrationGuest::LinuxContainer, "actions-runner"),
        (relay(), RegistrationGuest::TartVm, "home/actions-runner"),
    ];
    if cfg!(target_os = "linux") {
        cases.push((sandboxed, RegistrationGuest::LinuxContainer, "actions-runner-1"));
    }
    for (case, kind, folder) in cases {
        for (status, expected) in [("0", 0), ("3", 3)] {
            let guest = guest(kind);
            let output = guest.run(&script(&guest, &case, kind), &[("KH_STATUS", status)]);
            assert!(output.status.success(), "{}", stderr(&output));
            assert_eq!(guest.read(&format!("{folder}/config")), "eyJhIjoxfQ==");
            assert_eq!(said(&guest, "first"), Some(RunnerProcess::Running));
            assert_eq!(
                said(&guest, "last"),
                Some(RunnerProcess::Exited(Some(expected))),
                "{kind:?}"
            );
        }
    }
}

#[test]
fn a_runner_that_ends_at_once_is_an_error_with_its_words() {
    let kind = RegistrationGuest::LinuxContainer;
    let guest = guest(kind);
    let output = guest.run(&script(&guest, &relay(), kind), &[("KH_DIES", "yes")]);
    assert_eq!(output.status.code(), Some(1), "{}", stderr(&output));
    let said = String::from_utf8_lossy(&output.stdout).into_owned();
    assert!(
        said.ends_with("runner exited immediately:\njob was cancelled\n"),
        "{said}"
    );
}

/// The one who writes the status down was killed, or the instance has started again.
#[test]
fn a_runner_that_left_no_status_is_gone() {
    let guest = Guest::new();
    let ask = runner_process_script();
    for pid in [None, Some(""), Some("999999999")] {
        if let Some(pid) = pid {
            fs::create_dir_all(guest.path("home/.kinhin-relay")).unwrap();
            fs::write(guest.path("home/.kinhin-relay/pid"), pid).unwrap();
        }
        let output = guest.run(&ask, &[]);
        let answer = String::from_utf8(output.stdout).unwrap();
        assert_eq!(
            runner_process_from_output(&answer),
            Some(RunnerProcess::Gone),
            "{pid:?}"
        );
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
    assert!(case.build(RegistrationGuest::LinuxContainer).is_err());
}
