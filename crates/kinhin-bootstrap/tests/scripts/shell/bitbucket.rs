//! Bitbucket's scripts, with a stand-in for the runner.

use super::*;

/// Keeps its arguments and what it knows of its credential, and stays until the script is done. It fails for the runner
/// `$KH_FAILS`.
const START: &str = r#"#!/bin/bash
[ "$4" != "${KH_FAILS:-}" ] || { echo "java: command not found"; exit 127; }
work="${10}"
echo "${KINHIN_BITBUCKET_BUNDLE:-no bundle} $JAVA_HOME" > "${work%/work}/seen"
printf '%s\0' "$@" > "${work%/work}/args.new"
mv "${work%/work}/args.new" "${work%/work}/runner.args"
until [ -e "$KH_ROOT/stop" ]; do sleep 0.01; done
"#;

fn guest() -> Guest {
    let guest = Guest::new();
    fs::create_dir_all(guest.path("bitbucket-runner/bin")).unwrap();
    fs::create_dir_all(guest.path("bitbucket-runner/jdk")).unwrap();
    guest.write_program("bitbucket-runner/bin/start.sh", START);
    // Beside a real one is the program of LAUNCHER, which the tests of the image's script cover.
    let root = guest.path("bitbucket-runner");
    let launcher = format!(
        "#!/bin/bash\nexport JAVA_HOME={0}/jdk\ncd {0}/bin\nexec ./start.sh \"$@\"\n",
        root.display()
    );
    guest.write_program("bitbucket-runner/runner.sh", &launcher);
    guest.write_program("bin/pkill", "#!/bin/bash\n");
    // A runner has no processes of its own here.
    guest.write_program("bin/ps", "#!/bin/bash\n");
    guest.write_program("bin/awk", "#!/bin/bash\n");
    guest
}

/// The script, which does `until` where it would give the runners five seconds to fail, and ends them when it is done.
fn settled(case: &Case, until: &str) -> String {
    let script = case.script();
    assert_eq!(script.matches("\nsleep 5\n").count(), 1);
    script.replace("\nsleep 5\n", &format!("\n{until}\n")) + "\n: > \"$KH_ROOT/stop\""
}

/// Waits until the runners in `directories` run.
fn started(directories: &[&str]) -> String {
    let wait = |directory| format!("until [ -e \"$KH_ROOT/{directory}/runner.args\" ]; do sleep 0.01; done\n");
    directories.iter().map(wait).collect()
}

#[track_caller]
fn assert_ran(guest: &Guest, directory: &str, credentials: [&str; 4], repository: Option<&str>) {
    let [workspace, runner, client, secret] = credentials;
    let work = guest.path(directory).join("work");
    let mut expected = vec![
        "--accountUuid",
        workspace,
        "--runnerUuid",
        runner,
        "--OAuthClientId",
        client,
        "--OAuthClientSecret",
        secret,
        "--workingDirectory",
        work.to_str().unwrap(),
        "--runtime",
        "linux-shell",
    ];
    if let Some(repository) = repository {
        expected.extend(["--repositoryUuid", repository]);
    }
    assert_eq!(guest.arguments(&format!("{directory}/runner.args")), expected);
}

// BitbucketRegistrationScriptTests.testCredentialFileIsGoneOnceTheRunnerRead and testRunnerCommandWithASpaceInItsPathStarts
#[test]
fn a_runner_starts_with_its_credentials_and_leaves_no_copy() {
    let guest = guest();
    let directory = "bitbucket-runners/kinhin-1";
    let output = guest.run(&settled(&Case::bitbucket(), &started(&[directory])), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert_eq!(
        String::from_utf8_lossy(&output.stdout),
        "1 bitbucket runner(s) started\n"
    );
    assert_ran(&guest, directory, ["{ws-1}", "{run-1}", "client", "secret"], None);
    assert!(!guest.path(directory).join("credentials").exists());
}

// BitbucketRegistrationScriptTests.testRunnerThatDiesAtStartFailsRegistrationWithItsLog
#[test]
fn a_runner_that_ends_at_once_fails_the_script_with_its_log() {
    let guest = guest();
    let wait = "wait \"$(cat runner.pid)\" || true";
    let script = settled(&Case::bitbucket(), wait);
    let output = guest.run(&script, &[("KH_FAILS", "{run-1}")]);
    assert_eq!(output.status.code(), Some(1), "{}", stderr(&output));
    let expected = "bitbucket runner kinhin-1 exited during start-up:\njava: command not found\n";
    assert_eq!(String::from_utf8_lossy(&output.stdout), expected);
}

// BitbucketRegistrationScriptTests.testSeveralRunnersEachStartAsTheirOwnUserFromTheirOwnCopy
#[cfg(target_os = "linux")]
#[test]
fn runners_that_share_a_guest_have_a_user_and_a_copy_each() {
    let guest = guest();
    let directories = ["bitbucket-runners/run-1", "bitbucket-runners/run-2"];
    let output = guest.run(&settled(&Case::two_on_bitbucket(), &started(&directories)), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    let [first, second] = directories;
    assert_ran(&guest, first, ["{ws-1}", "{run-1}", "client", "secret"], None);
    let credentials = ["{ws-1}", "{run-2}", "client2", "secret2"];
    assert_ran(&guest, second, credentials, Some("{repo-1}"));
    let users = guest.read("users");
    for (directory, user) in directories.iter().zip(["kinhin-r1", "kinhin-r2"]) {
        let jdk = guest.path(directory).join("jdk");
        let seen = guest.read(&format!("{directory}/seen"));
        assert_eq!(seen, format!("no bundle {}\n", jdk.display()));
        assert!(!guest.path(directory).join(".kinhin-secret").exists());
        assert!(users.lines().any(|line| line == user), "{users}");
    }
}

// BitbucketRegistrationScriptTests.testSeveralRunnersFailRegistrationWithTheLogOfOneThatExits
#[cfg(target_os = "linux")]
#[test]
fn one_runner_that_ends_at_once_fails_the_script_for_all() {
    let guest = guest();
    let script = settled(&Case::two_on_bitbucket(), "wait \"$kinhin_pid_1\" || true");
    let output = guest.run(&script, &[("KH_FAILS", "{run-1}")]);
    fs::write(guest.path("stop"), "").unwrap();
    assert_eq!(output.status.code(), Some(1), "{}", stderr(&output));
    let expected = "bitbucket runner 'kinhin-1-r1' exited during start-up, status 127\njava: command not found\n";
    assert_eq!(String::from_utf8_lossy(&output.stdout), expected);
}

// RunnerSandboxScriptTests, Bitbucket
#[cfg(target_os = "linux")]
#[test]
fn a_sandboxed_runner_has_a_fresh_copy_of_the_program() {
    let case = Case {
        sandbox: true,
        ..Case::bitbucket()
    };
    let guest = guest();
    let directory = "kinhin-runners/kinhin-1";
    fs::create_dir_all(guest.path(directory)).unwrap();
    fs::write(guest.path(directory).join("left"), "over").unwrap();
    let output = guest.run(&settled(&case, &started(&[directory])), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert!(!guest.path(directory).join("left").exists());
    assert_ran(&guest, directory, ["{ws-1}", "{run-1}", "client", "secret"], None);
    assert!(guest.read("sandbox").contains("setpriv --reuid=kinhin-r1"));
}
