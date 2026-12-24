//! The scripts for Azure DevOps, with stand-ins for the agent.

use std::thread;
use std::time::Duration;

use kinhin_bootstrap::{AZURE_NOT_HELD_EXIT, AZURE_RELEASE_SCRIPT};

use super::*;

/// Keeps its arguments and its token, and fails for the agent `$KH_FAILS`.
const CONFIG: &str = r#"#!/bin/bash
printf '%s\0' "$@" > config.args
printf '%s' "$VSTS_AGENT_INPUT_TOKEN" > token-seen
[ "$9" != "${KH_FAILS:-}" ] || { echo "TF400813: not authorized"; exit 3; }
echo "config ${PWD##*/}" >> "$KH_ROOT/order"
"#;
/// Keeps its arguments and the capabilities it has.
const RUN: &str = r#"#!/bin/bash
echo "run ${PWD##*/}" >> "$KH_ROOT/order"
echo "$* ${VSTS_AGENT_INPUT_TOKEN:-no token} ${kinhin:-} ${team:-}" > ran
"#;
/// Starts the worker as the real one does: by its path, with the job's message already in a pipe.
const LISTENER: &str = r#"#!/bin/bash
echo "listener $* $(env | grep -c '^agent.disableupdate=1$') $VSTS_AGENT_CHANNEL_TIMEOUT" >> "$KH_ROOT/log"
exec 7< <(printf 'secret message')
"$PWD/bin/Agent.Worker" spawnclient 7
echo "worker exit $?" >> "$KH_ROOT/log"
"#;
const WORKER: &str = r#"#!/bin/bash
echo "job ${0##*/} $1 $(cat <&"$2")" >> "$KH_ROOT/log"
exit 100
"#;

fn guest() -> Guest {
    let guest = Guest::new();
    fs::create_dir_all(guest.path("azure-agent/bin")).unwrap();
    for (name, text) in [
        ("azure-agent/config.sh", CONFIG),
        ("azure-agent/run.sh", RUN),
        ("azure-agent/bin/Agent.Listener", LISTENER),
        ("azure-agent/bin/Agent.Worker", WORKER),
        // Nothing is left to stop.
        ("bin/pkill", "#!/bin/bash\n"),
        ("bin/ps", "#!/bin/bash\n"),
        ("bin/awk", "#!/bin/bash\n"),
    ] {
        guest.write_program(name, text);
    }
    guest
}

/// The agent in `directory` registered with exactly the values of `case`.
#[track_caller]
fn assert_registered(guest: &Guest, directory: &str, name: &str, case: &Case) {
    let arguments = guest.arguments(&format!("{directory}/config.args"));
    let expected = [
        "--unattended",
        "--url",
        &case.url,
        "--auth",
        "pat",
        "--pool",
        "acme/api",
        "--agent",
        name,
        "--replace",
        "--acceptTeeEula",
        "--work",
    ];
    assert!(arguments.starts_with(&expected.map(str::to_owned)), "{arguments:?}");
    assert_eq!(guest.read(&format!("{directory}/token-seen")), case.token);
}

/// The script, which waits for the agents to end where it would give them five seconds to fail.
#[cfg(target_os = "linux")]
fn settled(case: &Case) -> String {
    let script = case.script();
    assert_eq!(script.matches("\nsleep 5\n").count(), 1);
    let wait = "\nfor pid in $kinhin_pid_1 $kinhin_pid_2; do wait $pid || true; done\n";
    script.replace("\nsleep 5\n", wait)
}

fn hostile() -> Case {
    let Case { url, token, .. } = Case::hostile();
    Case {
        url,
        token,
        ..Case::azure()
    }
}

// AzureRegistrationScriptTests, one agent
#[test]
fn an_agent_registers_with_exactly_its_values_and_starts_without_the_token() {
    for (ephemeral, once) in [(true, "--once"), (false, "")] {
        let case = Case { ephemeral, ..hostile() };
        let guest = guest();
        let output = guest.run(&case.script(), &[]);
        assert!(output.status.success(), "{}", stderr(&output));
        assert_registered(&guest, "azure-agents/kinhin-1", "kinhin-1", &case);
        let ran = guest.read("azure-agents/kinhin-1/ran");
        assert_eq!(ran, format!("{once} no token true ios\n"));
    }
}

// AzureRegistrationScriptTests, an agent that config.sh refuses
#[test]
fn an_agent_that_cannot_register_fails_the_script_with_its_log() {
    let guest = guest();
    let output = guest.run(&Case::azure().script(), &[("KH_FAILS", "kinhin-1")]);
    assert_eq!(output.status.code(), Some(1));
    let expected = "error: azure pipelines agent 'kinhin-1' failed to register (config.sh exit 3):\n\
                    TF400813: not authorized\n";
    assert!(stderr(&output).ends_with(expected), "{}", stderr(&output));
    assert!(!guest.path("order").exists(), "no agent starts");
}

// AzureRegistrationScriptTests, the agents with a user each
#[cfg(target_os = "linux")]
#[test]
fn agents_that_share_a_guest_register_as_their_own_user_before_any_starts() {
    let case = Case {
        runners: 2,
        ..hostile()
    };
    let guest = guest();
    let output = guest.run(&settled(&case), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    for name in ["kinhin-1-r1", "kinhin-1-r2"] {
        let directory = format!("azure-agents/{name}");
        assert_registered(&guest, &directory, name, &case);
        assert!(guest.read(&format!("{directory}/ran")).starts_with("--once no token"));
        assert!(!guest.path(&directory).join(".kinhin-secret").exists());
    }
    let order = guest.read("order");
    assert!(order.starts_with("config kinhin-1-r1\nconfig kinhin-1-r2\n"), "{order}");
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
        ..Case::azure()
    };
    let sandboxed = Case {
        sandbox: true,
        ..shared.clone()
    };
    for case in [shared, sandboxed] {
        let guest = guest();
        let output = guest.run(&case.script(), &[("KH_FAILS", "kinhin-1-r2")]);
        let message = stderr(&output);
        assert_eq!(output.status.code(), Some(1), "{message}");
        assert!(message.contains("error: azure pipelines agent"), "{message}");
        assert!(message.contains("kinhin-1-r2"), "{message}");
        assert!(message.contains("TF400813: not authorized"), "{message}");
    }
}

// RunnerSandboxScriptTests, Azure DevOps
#[cfg(target_os = "linux")]
#[test]
fn a_sandboxed_agent_has_a_fresh_copy_and_its_capabilities() {
    let case = Case {
        sandbox: true,
        ..hostile()
    };
    let guest = guest();
    fs::create_dir_all(guest.path("kinhin-runners/kinhin-1")).unwrap();
    fs::write(guest.path("kinhin-runners/kinhin-1/left"), "over").unwrap();
    let output = guest.run(&case.script(), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert!(!guest.path("kinhin-runners/kinhin-1/left").exists());
    assert_registered(&guest, "kinhin-runners/kinhin-1", "kinhin-1", &case);
    let ran = guest.read("kinhin-runners/kinhin-1/ran");
    assert_eq!(ran, "--once no token true ios\n");
    assert!(guest.read("sandbox").contains("setpriv --reuid=kinhin-r1"));
}

/// The scripts name a fixed directory of the guest; here it is a private one.
fn in_private(guest: &Guest, script: &str) -> String {
    script.replace("/tmp/kinhin-job-hold", guest.path("hold").to_str().unwrap())
}

fn release(guest: &Guest, seconds: &str) -> Output {
    let script = in_private(guest, AZURE_RELEASE_SCRIPT);
    guest.run(&script, &[("KINHIN_HOLD_SECONDS", seconds)])
}

// AzureHoldScriptTests.testTheJobWaitsForTheReleaseAndKeepsItsMessage
#[test]
fn a_strict_job_waits_for_its_release_and_keeps_its_message() {
    let guest = guest();
    let script = in_private(&guest, &strict(Case::azure()).script());
    thread::scope(|scope| {
        let agent = scope.spawn(|| guest.run(&script, &[]));
        while !guest.path("hold/held").exists() && !agent.is_finished() {
            thread::sleep(Duration::from_millis(5));
        }
        let before = guest.read("log");
        let released = release(&guest, "60");
        let output = agent.join().unwrap();
        assert!(output.status.success(), "{}", stderr(&output));
        assert!(released.status.success(), "{}", stderr(&released));
        assert_eq!(before, "listener run --once 1 300\n", "no job code before the release");
    });
    let expected = "listener run --once 1 300\n\
                    job Agent.Worker.real spawnclient secret message\n\
                    worker exit 100\n";
    assert_eq!(guest.read("log"), expected);
    let again = release(&guest, "0");
    assert!(again.status.success(), "the next daemon may release it again");
}

// AzureHoldScriptTests.testAJobNobodyReleasesNeverRuns
#[test]
fn a_strict_job_that_nobody_releases_never_runs() {
    let guest = guest();
    let script = in_private(&guest, &strict(Case::azure()).script());
    let output = guest.run(&script, &[("KINHIN_HOLD_SECONDS", "0")]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert_eq!(guest.read("log"), "listener run --once 1 300\nworker exit 1\n");
}

// AzureHoldScriptTests.testReleasingAnAgentThatHoldsNothingFails
#[test]
fn releasing_an_agent_that_holds_nothing_fails() {
    let guest = guest();
    fs::create_dir(guest.path("hold")).unwrap();
    assert_eq!(release(&guest, "0").status.code(), Some(AZURE_NOT_HELD_EXIT));
    assert!(!guest.path("hold/released").exists());
}
