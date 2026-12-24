//! Buildkite's scripts, with a stand-in for the agent.

use super::*;

/// Keeps its arguments, its token and its job. It fails for the agent `$KH_FAILS`.
const AGENT: &str = r#"#!/bin/bash
printf '%s\0' "$@" > agent.args
printf '%s' "$BUILDKITE_AGENT_TOKEN" > token-seen
printf '%s' "${BUILDKITE_AGENT_ACQUIRE_JOB:-any job}" > job
[ "$3" != "${KH_FAILS:-}" ] || { echo "unknown queue"; exit 3; }
"#;

fn guest() -> Guest {
    let guest = Guest::new();
    fs::create_dir(guest.path("buildkite-agent")).unwrap();
    guest.write_program("buildkite-agent/buildkite-agent", AGENT);
    guest.write_program("bin/pkill", "#!/bin/bash\n");
    // Nothing is left to stop.
    guest.write_program("bin/ps", "#!/bin/bash\n");
    guest.write_program("bin/awk", "#!/bin/bash\n");
    guest
}

/// The script, which waits for the agents to end where it would give them five seconds to fail. `pids` names the
/// variables with their process ids.
fn settled(case: &Case, pids: &str) -> String {
    let script = case.script();
    assert_eq!(script.matches("\nsleep 5\n").count(), 1);
    script.replace(
        "\nsleep 5\n",
        &format!("\nfor pid in {pids}; do wait $pid || true; done\n"),
    )
}

/// The agent in `directory` got exactly its values, and its token only from the environment.
#[track_caller]
fn assert_ran(guest: &Guest, directory: &str, name: &str, case: &Case, job: &str) {
    let arguments = guest.arguments(&format!("{directory}/agent.args"));
    let tags = case.labels.join(",");
    let mut expected = vec!["start", "--name", name, "--tags", &tags];
    if case.ephemeral {
        expected.push("--disconnect-after-job");
    }
    expected.push("--build-path");
    assert!(
        arguments.starts_with(&expected.into_iter().map(str::to_owned).collect::<Vec<_>>()),
        "{arguments:?}"
    );
    assert_eq!(guest.read(&format!("{directory}/token-seen")), case.token);
    assert_eq!(guest.read(&format!("{directory}/job")), job);
}

fn hostile() -> Case {
    Case {
        forge: ForgeId::Buildkite,
        ..Case::hostile()
    }
}

// BuildkiteRegistrationScriptTests.testAgentsStartWithTheirTokenAndTags and the ones on lasting agents and on one job
#[test]
fn an_agent_starts_with_exactly_its_values() {
    let one_job = Case {
        labels: hostile().labels,
        token: hostile().token,
        ..Case::buildkite_job("it's $(touch pwned)")
    };
    let lasting = Case {
        ephemeral: false,
        ..hostile()
    };
    for (case, job) in [
        (hostile(), "any job"),
        (lasting, "any job"),
        (one_job, "it's $(touch pwned)"),
    ] {
        let guest = guest();
        let output = guest.run(&settled(&case, "$pid_0"), &[]);
        assert!(output.status.success(), "{}", stderr(&output));
        assert!(String::from_utf8_lossy(&output.stdout).contains("1 buildkite agent(s) started"));
        assert_ran(&guest, "buildkite-agent/kinhin-1", "kinhin-1", &case, job);
        assert!(!guest.path("buildkite-agent/kinhin-1/token").exists());
        assert!(!guest.read("buildkite-agent/kinhin-1/agent.pid").is_empty());
    }
}

// BuildkiteRegistrationScriptTests.testAnAgentThatExitsImmediatelyFailsTheScriptWithItsLog
#[test]
fn an_agent_that_cannot_register_fails_the_script_with_its_log() {
    let guest = guest();
    let script = settled(&Case::buildkite(), "$pid_0");
    let output = guest.run(&script, &[("KH_FAILS", "kinhin-1")]);
    assert_eq!(output.status.code(), Some(1), "{}", stderr(&output));
    let expected = "buildkite agent 'kinhin-1' exited immediately (status 3):\nunknown queue\n";
    assert_eq!(String::from_utf8_lossy(&output.stdout), expected);
}

// BuildkiteRegistrationScriptTests, the agents with a user each
#[cfg(target_os = "linux")]
#[test]
fn agents_that_share_a_guest_have_a_user_each() {
    let case = Case {
        runners: 2,
        ..hostile()
    };
    let guest = guest();
    let output = guest.run(&settled(&case, "$kinhin_pid_1 $kinhin_pid_2"), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    for index in [1, 2] {
        let directory = format!("buildkite-agent/run-{index}");
        assert_ran(&guest, &directory, &format!("kinhin-1-r{index}"), &case, "any job");
        assert!(!guest.path(&directory).join(".kinhin-secret").exists());
        assert!(!guest.read(&format!("{directory}/agent.pid")).is_empty());
    }
    let users = guest.read("users");
    for user in ["kinhin-r1", "kinhin-r2"] {
        assert!(users.lines().any(|line| line == user), "{users}");
    }
}

#[cfg(target_os = "linux")]
#[test]
fn one_agent_that_cannot_register_fails_the_script_for_all() {
    let shared = Case {
        runners: 2,
        ..Case::buildkite()
    };
    let sandboxed = Case {
        sandbox: true,
        ..shared.clone()
    };
    for (case, pids, expected) in [
        (
            shared,
            "$kinhin_pid_1 $kinhin_pid_2",
            "buildkite agent 'kinhin-1-r2' exited during start-up, status 3\nunknown queue\n",
        ),
        (
            sandboxed,
            "$pid_0 $pid_1",
            "runner kinhin-1-r2 exited immediately (status 3):\nunknown queue\n",
        ),
    ] {
        let guest = guest();
        let output = guest.run(&settled(&case, pids), &[("KH_FAILS", "kinhin-1-r2")]);
        assert_eq!(output.status.code(), Some(1), "{}", stderr(&output));
        assert_eq!(String::from_utf8_lossy(&output.stdout), expected);
    }
}

// RunnerSandboxScriptTests, Buildkite
#[cfg(target_os = "linux")]
#[test]
fn a_sandboxed_agent_has_a_fresh_copy_of_the_program() {
    let case = Case {
        sandbox: true,
        ..hostile()
    };
    let guest = guest();
    fs::create_dir_all(guest.path("kinhin-runners/kinhin-1")).unwrap();
    fs::write(guest.path("kinhin-runners/kinhin-1/left"), "over").unwrap();
    let output = guest.run(&settled(&case, "$pid_0"), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert!(!guest.path("kinhin-runners/kinhin-1/left").exists());
    assert_ran(&guest, "kinhin-runners/kinhin-1", "kinhin-1", &case, "any job");
    assert!(guest.read("sandbox").contains("setpriv --reuid=kinhin-r1"));
}
