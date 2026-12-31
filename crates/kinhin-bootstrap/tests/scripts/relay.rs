//! The runner of a job from Kinhin Relay: what its scripts say. `shell/relay.rs` runs them.

use kinhin_bootstrap::{BootstrapError, runner_process_from_output};
use kinhin_domain::{ForgeId, RegistrationGuest, RunnerProcess};

use crate::request::Case;

/// The runner of one job, which starts like one of a scale set.
pub fn relay() -> Case {
    Case {
        forge: ForgeId::KinhinRelay,
        ..Case::scale_set()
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
