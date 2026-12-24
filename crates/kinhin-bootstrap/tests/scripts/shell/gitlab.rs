//! GitLab's scripts, with stand-ins for the runner and for `curl`.

use super::*;

/// Keeps its arguments and its token, then runs two stages of a job with whichever `bash` comes first. It fails for the
/// runner `$KH_FAILS`.
const RUNNER: &str = r#"#!/bin/bash
printf '%s\0' "$@" > runner.args
printf '%s' "$CI_SERVER_TOKEN" > token
[ "$3" != "${KH_FAILS:-}" ] || { echo "no such runner"; exit 3; }
for stage in 1 2; do
  echo 'echo "stage ${CI_SERVER_TOKEN:-without a token} ${KINHIN_BASH:-}" >> stages' | bash || exit 1
done
"#;

/// Notes what it is asked, with the token it gets, and answers a reset with `$KH_RESET` and a check with `$KH_VERIFY`.
const CURL: &str = r#"#!/bin/bash
token="$(cat)"
for word; do
  case "$word" in
    */reset_authentication_token) echo "reset $token" >> "$KH_ROOT/asked"; printf %s "${KH_RESET:-201}" ;;
    */verify) echo "verify $token" >> "$KH_ROOT/asked"; printf %s "${KH_VERIFY:-403}" ;;
    */api/v4/runners) echo "delete $token ${word%/api/v4/runners}" >> "$KH_ROOT/asked" ;;
  esac
done
"#;

fn guest() -> Guest {
    let guest = Guest::new();
    fs::create_dir(guest.path("gitlab-runner")).unwrap();
    guest.write_program("gitlab-runner/gitlab-runner", RUNNER);
    guest.write_program("bin/curl", CURL);
    guest.write_program("bin/pkill", "#!/bin/bash\n");
    // Nothing is left to stop.
    guest.write_program("bin/ps", "#!/bin/bash\n");
    guest.write_program("bin/awk", "#!/bin/bash\n");
    guest
}

fn lines(guest: &Guest, name: &str) -> Vec<String> {
    let mut lines: Vec<_> = guest.read(name).lines().map(str::to_owned).collect();
    lines.sort_unstable();
    lines
}

/// The runner in `directory` got exactly its values, and its token only from the environment.
#[track_caller]
fn assert_ran(guest: &Guest, directory: &str, name: &str, token: &str) {
    let arguments = guest.arguments(&format!("{directory}/runner.args"));
    let expected = [
        "run-single",
        "--description",
        name,
        "--executor",
        "shell",
        "--builds-dir",
    ];
    assert!(arguments.starts_with(&expected.map(str::to_owned)), "{arguments:?}");
    let one_job = ["--max-builds", "1"];
    assert!(arguments.windows(2).any(|pair| pair == one_job), "{arguments:?}");
    assert_eq!(guest.read(&format!("{directory}/token")), token);
}

// GitLabRegistrationScriptTests.testScriptRunsOneJobThenDeletesItsRunner
#[test]
fn a_runner_takes_one_job_and_deletes_itself() {
    let (guest, case) = (guest(), Case::gitlab().with_hostile_values());
    let output = guest.run(&case.script(), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    let token = &case.runner_tokens["kinhin-1"];
    assert_ran(&guest, "gitlab-runner/kinhin-1", "kinhin-1", token);
    let stages = lines(&guest, "gitlab-runner/kinhin-1/stages");
    assert_eq!(stages, vec![format!("stage {token} "); 2]);
    assert_eq!(lines(&guest, "asked"), [format!("delete {token} {}", case.url)]);
}

fn strict_case() -> Case {
    strict(Case::gitlab().with_hostile_values())
}

// GitLabTokenRevocationTests.testTheTokenIsRevokedBeforeAnyStageAndKeptFromIt and
// testAnAlreadyRevokedTokenIsConfirmedWithVerify
#[test]
fn a_strict_runner_loses_its_token_before_the_first_stage() {
    let case = strict_case();
    let token = &case.runner_tokens["kinhin-1"];
    let (reset, verify) = (format!("reset {token}"), format!("verify {token}"));
    let delete = format!("delete {token} {}", case.url);
    for (code, asked) in [("201", vec![&delete, &reset]), ("403", vec![&delete, &reset, &verify])] {
        let guest = guest();
        let output = guest.run(&case.script(), &[("KH_RESET", code)]);
        assert!(output.status.success(), "{}", stderr(&output));
        // Once for both stages, and the runner still tries to delete itself.
        assert_eq!(lines(&guest, "asked").iter().collect::<Vec<_>>(), asked);
        let stages = lines(&guest, "gitlab-runner/kinhin-1/stages");
        assert_eq!(stages, ["stage without a token "; 2]);
    }
}

// GitLabTokenRevocationTests.testNoStageRunsWhenTheTokenCannotBeRevoked
#[test]
fn no_stage_runs_with_a_token_that_may_be_good() {
    let script = strict_case().script().replace("sleep \"$kinhin_wait\"", ":");
    for answers in [
        [("KH_RESET", "500"), ("KH_VERIFY", "403")],
        [("KH_RESET", "403"), ("KH_VERIFY", "200")],
    ] {
        let guest = guest();
        let output = guest.run(&script, &answers);
        assert!(output.status.success(), "{}", stderr(&output));
        assert!(!guest.path("gitlab-runner/kinhin-1/stages").exists());
        let log = guest.read("gitlab-runner/kinhin-1/runner.log");
        let (_, code) = answers[0];
        let refusal = format!("kinhin: could not revoke the runner token (HTTP {code}); not running this job");
        assert!(log.contains(&refusal), "{log}");
    }
}

/// The script, which waits for the runners to end where it would give them five seconds to fail.
#[cfg(target_os = "linux")]
fn settled(case: &Case) -> String {
    let script = case.script();
    assert_eq!(script.matches("\nsleep 5\n").count(), 1);
    script.replace(
        "\nsleep 5\n",
        "\nfor pid in $kinhin_pid_1 $kinhin_pid_2; do wait $pid || true; done\n",
    )
}

// GitLabRegistrationScriptTests.testEachRunnerRunsAsItsOwnUserAndDeletesItself
#[cfg(target_os = "linux")]
#[test]
fn runners_that_share_a_guest_have_a_user_each() {
    let (guest, case) = (guest(), Case::two_on_gitlab());
    let output = guest.run(&settled(&case), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    for index in [1, 2] {
        let directory = format!("gitlab-runner/run-{index}");
        assert_ran(
            &guest,
            &directory,
            &format!("kinhin-1-r{index}"),
            &format!("glrt-{index}"),
        );
        assert!(!guest.path(&directory).join(".kinhin-secret").exists());
        assert!(!guest.read(&format!("{directory}/runner.pid")).is_empty());
    }
    let url = "https://gitlab.example.com/sub";
    assert_eq!(
        lines(&guest, "asked"),
        [1, 2].map(|index| format!("delete glrt-{index} {url}"))
    );
    let users = guest.read("users");
    for user in ["kinhin-r1", "kinhin-r2"] {
        assert!(users.lines().any(|line| line == user), "{users}");
    }
}

// GitLabRegistrationScriptTests.testRunnerThatFailsToStartFailsTheScriptAfterDeletingItself
#[cfg(target_os = "linux")]
#[test]
fn a_runner_that_cannot_start_fails_the_script() {
    let (guest, case) = (guest(), Case::two_on_gitlab());
    let output = guest.run(&settled(&case), &[("KH_FAILS", "kinhin-1-r2")]);
    assert_eq!(output.status.code(), Some(1), "{}", stderr(&output));
    let text = String::from_utf8_lossy(&output.stdout);
    let expected = "gitlab runner 'kinhin-1-r2' exited during start-up, status 3\nno such runner\n";
    assert!(text.contains(expected), "{text}");
    assert_eq!(lines(&guest, "asked").len(), 2, "it still deletes its runner");
}

// RunnerSandboxScriptTests, GitLab
#[cfg(target_os = "linux")]
#[test]
fn a_sandboxed_runner_has_a_fresh_copy_of_the_program() {
    let case = Case {
        sandbox: true,
        ..Case::gitlab().with_hostile_values()
    };
    let guest = guest();
    fs::create_dir_all(guest.path("kinhin-runners/kinhin-1")).unwrap();
    fs::write(guest.path("kinhin-runners/kinhin-1/left"), "over").unwrap();
    let output = guest.run(&case.script(), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert!(!guest.path("kinhin-runners/kinhin-1/left").exists());
    let token = &case.runner_tokens["kinhin-1"];
    assert_ran(&guest, "kinhin-runners/kinhin-1", "kinhin-1", token);
    assert_eq!(lines(&guest, "asked"), [format!("delete {token} {}", case.url)]);
    assert!(guest.read("sandbox").contains("setpriv --reuid=kinhin-r1"));
}
