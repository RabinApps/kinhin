//! The scripts for a Tart VM, where the agents are in the home directory, and what comes before them.

use kinhin_bootstrap::vm;
use kinhin_domain::RegistrationGuest;

use super::*;

/// A guest whose agents are in its home directory, with `programs` beside those of [`Guest::new`].
fn guest(programs: &[(&str, &str)]) -> Guest {
    let guest = Guest::new();
    for agent in ["gitea-runner", "actions-runner"] {
        fs::rename(guest.path(agent), guest.path("home").join(agent)).unwrap();
    }
    for (name, body) in programs {
        fs::create_dir_all(guest.path(name).parent().unwrap()).unwrap();
        guest.write_program(name, &format!("#!/bin/bash\n{body}\n"));
    }
    guest
}

/// The script, with `wait` for the pause it gives the runners to fail.
fn settled(case: &Case, wait: &str) -> String {
    let script = case.build(RegistrationGuest::TartVm).unwrap();
    script.expose().replace("\nsleep 5\n", &format!("\n{wait}\n"))
}

fn script(case: &Case) -> String {
    settled(case, ":")
}

// TartRegistrationTests, Gitea
#[test]
fn a_gitea_runner_works_in_the_home_directory() {
    let case = Case::hostile();
    let guest = guest(&[]);
    let output = guest.run(&script(&case), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    let run = "home/gitea-runner/run-1";
    assert_eq!(guest.read(&format!("{run}/token")), case.token);
    assert_eq!(guest.arguments(&format!("{run}/register.args"))[3], case.url);
    let daemon = guest.arguments(&format!("{run}/daemon.args"));
    assert_eq!(daemon, ["daemon", "--config", "config.yaml"]);
    assert!(!guest.path(run).join(".kinhin-token").exists());
}

// GiteaOneJobRegistrationTests.testRefusedEphemeralRegistrationStopsBeforeAnyDaemon
#[test]
fn a_strict_vm_has_no_runner_that_is_good_for_two_jobs() {
    let says = "level=error msg=\"poller: cannot register new runner as ephemeral upgrade Gitea\"";
    let case = strict(Case::default());
    let guest_of_old_server = guest(&[]);
    let output = guest_of_old_server.run(&script(&case), &[("KH_SAYS", says)]);
    assert_eq!(output.status.code(), Some(1));
    let message = stderr(&output);
    assert!(
        message.contains("this server did not register the runner as ephemeral"),
        "{message}"
    );
    assert_eq!(guest_of_old_server.read("order"), "register run-1\n");

    let guest = guest(&[]);
    let output = guest.run(&script(&case), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert_eq!(guest.read("order"), "register run-1\ndaemon run-1\n");
    let arguments = guest.arguments("home/gitea-runner/run-1/register.args");
    assert!(arguments.contains(&"--ephemeral".to_owned()), "{arguments:?}");
}

#[cfg(target_os = "linux")]
#[test]
fn gitea_runners_that_share_a_vm_run_a_copy_that_they_can_reach() {
    let two = Case {
        runners: 2,
        ..Case::hostile()
    };
    for case in [two.clone(), strict(two)] {
        let guest = guest(&[]);
        let output = guest.run(&script(&case), &[]);
        assert!(output.status.success(), "{}", stderr(&output));
        for index in [1, 2] {
            assert_eq!(guest.read(&format!("gitea-runner/run-{index}/token")), case.token);
        }
        assert_eq!(guest.read("order").lines().count(), 4);
    }
}

// RunnerBootstrapScriptTests, GitHub in a VM
#[test]
fn a_github_runner_works_in_the_home_directory() {
    let guest = guest(&[]);
    // What an earlier registration left.
    fs::write(guest.path("home/actions-runner/.runner"), "").unwrap();
    let case = hostile_github();
    let output = guest.run(&script(&case), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    let expected = github_arguments(&case, "kinhin-1", Path::new("_work"));
    assert_eq!(guest.arguments("home/actions-runner/config.args"), expected);
    assert_eq!(guest.read("home/actions-runner/token"), case.token);
    assert_eq!(guest.read("home/actions-runner/started"), "no token\n");
}

#[test]
fn a_runner_of_a_scale_set_works_in_the_home_directory() {
    let guest = guest(&[("home/actions-runner/run.sh", JIT_RUN)]);
    let wait = "until [ -e \"$KH_ROOT/started-actions-runner\" ]; do sleep 0.01; done\n";
    let script = script(&Case::scale_set()).replace("sleep 2\n", wait);
    let output = guest.run(&(script + "\n: > \"$KH_ROOT/done\""), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert_eq!(guest.read("home/actions-runner/config"), "eyJhIjoxfQ==");
}

/// What GitHub says about its newest release, with the digest `abc` for Linux.
#[cfg(target_os = "linux")]
const RELEASE: &str = r#"{"tag_name": "v2.400.1", "body": "<!-- BEGIN SHA osx-arm64 -->def<!-- END --><!-- BEGIN SHA linux-arm64 -->abc<!-- END -->"}"#;

/// Two runners of a scale set in a VM without GitHub's runner, where GitHub's answer is `release`. The stand-ins unpack one
/// that is what they were given.
#[cfg(target_os = "linux")]
fn run_without_template(release: &str) -> (Guest, Output) {
    let curl = "case \"$*\" in *api.github.com*) cat \"$KH_ROOT/release\" ;; \
                *) for word; do case \"$word\" in https:*) echo \"$word\" >> \"$KH_ROOT/asked\" ;; esac; \
                [ \"$last\" != -o ] || out=\"$word\"; last=\"$word\"; done; echo archive > \"$out\" ;; esac";
    let programs = [
        ("bin/curl", curl),
        ("bin/sha256sum", "echo \"abc  $1\""),
        ("bin/sed", "exec /bin/sed \"$@\""),
        ("bin/tar", "cp \"$KH_ROOT/new/config.sh\" \"$KH_ROOT/new/run.sh\" ."),
        ("new/config.sh", ":"),
        ("new/run.sh", JIT_RUN),
    ];
    let guest = guest(&programs);
    fs::write(guest.path("release"), release).unwrap();
    fs::remove_dir_all(guest.path("home/actions-runner")).unwrap();
    let wait =
        "until ! kill -0 \"$runner_pid\" 2>/dev/null || [ -e \"$KH_ROOT/started-${PWD##*/}\" ]; do sleep 0.01; done\n";
    let script = script(&Case::two_of_a_scale_set()).replace("sleep 2\n", wait);
    let output = guest.run(&(script + "\n: > \"$KH_ROOT/done\""), &[]);
    (guest, output)
}

/// The image of a scale set need not have the runner.
#[cfg(target_os = "linux")]
#[test]
fn a_vm_without_the_runner_of_a_scale_set_downloads_the_newest() {
    let (guest, output) = run_without_template(RELEASE);
    assert!(output.status.success(), "{}", stderr(&output));
    for (index, config) in [(1, "eyJhIjo1fQ=="), (2, "eyJhIjo2fQ==")] {
        assert_eq!(guest.read(&format!("actions-runner-{index}/config")), config);
    }
    let url =
        "https://github.com/actions/runner/releases/download/v2.400.1/actions-runner-linux-arm64-2.400.1.tar.gz\n";
    assert_eq!(guest.read("asked"), url.repeat(2));
    let left: Vec<_> = fs::read_dir(guest.path("home")).unwrap().collect();
    assert_eq!(left.len(), 1, "only the Gitea runner is at home: {left:?}");
}

#[cfg(target_os = "linux")]
#[test]
fn a_runner_that_cannot_be_named_or_checked_is_not_installed() {
    let not_newest = "error: GitHub did not say which version of its runner is the newest; refusing to install";
    for (release, expected) in [
        ("", not_newest),
        (r#"{"message": "API rate limit exceeded"}"#, not_newest),
        (r#"{"tag_name": "v2.400.1; reboot"}"#, not_newest),
        (
            r#"{"tag_name": "v2.400.1"}"#,
            "error: could not determine the published SHA-256 for runner.tar.gz; refusing to install",
        ),
        (
            &RELEASE.replace("abc", "bad"),
            "error: SHA-256 mismatch for runner.tar.gz (expected bad, got abc)",
        ),
    ] {
        let (guest, output) = run_without_template(release);
        assert_eq!(output.status.code(), Some(1), "{release}");
        assert!(stderr(&output).contains(expected), "{}", stderr(&output));
        assert!(!guest.path("actions-runner-1/run.sh").exists(), "{release}");
    }
}

/// Keeps its arguments and its token, wherever it runs.
const KEEP: &str = "printf '%s\\0' \"$@\" > args\nprintf '%s' \"$CI_SERVER_TOKEN$BUILDKITE_AGENT_TOKEN\" > token";

#[test]
fn gitlab_and_buildkite_run_the_program_of_the_home_directory() {
    for (case, program, token) in [
        (Case::gitlab(), "gitlab-runner", "glrt-1"),
        (Case::buildkite(), "buildkite-agent", "REGTOKEN"),
    ] {
        let at_home = format!("home/{program}/{program}");
        let guest = guest(&[(&at_home, KEEP), ("bin/curl", "cat > /dev/null")]);
        let output = guest.run(
            &settled(&case, "while kill -0 $pid_0 2>/dev/null; do sleep 0.01; done"),
            &[],
        );
        assert!(output.status.success(), "{}", stderr(&output));
        assert_eq!(guest.read(&format!("home/{program}/kinhin-1/token")), token);
    }
}

#[cfg(target_os = "linux")]
#[test]
fn gitlab_and_buildkite_runners_that_share_a_vm_run_a_copy_that_they_can_reach() {
    let agents = Case {
        runners: 2,
        ..Case::buildkite()
    };
    for (case, program, token) in [
        (Case::two_on_gitlab(), "gitlab-runner", "glrt-2"),
        (agents, "buildkite-agent", "REGTOKEN"),
    ] {
        let at_home = format!("home/{program}/{program}");
        let guest = guest(&[
            (&at_home, KEEP),
            ("bin/curl", "cat > /dev/null"),
            ("bin/pkill", ":"),
            ("bin/ps", ":"),
            ("bin/awk", ":"),
        ]);
        let wait = "for pid in $kinhin_pid_1 $kinhin_pid_2; do wait $pid || true; done";
        let output = guest.run(&settled(&case, wait), &[]);
        assert!(output.status.success(), "{}", stderr(&output));
        assert_eq!(guest.read(&format!("{program}/run-2/token")), token);
        assert!(guest.path(&format!("{program}/{program}")).is_file());
    }
}

// AzureRegistrationScriptTests.testVMGuestCopyFallsBackWhenTheCloneFails
#[test]
fn an_azure_agent_is_a_copy_also_where_nothing_can_be_cloned() {
    let guest = guest(&[
        (
            "home/azure-agent/config.sh",
            "printf '%s' \"$VSTS_AGENT_INPUT_TOKEN\" > token",
        ),
        ("home/azure-agent/run.sh", "echo \"$kinhin $*\" > ran"),
    ]);
    // As on Linux, whose `cp` knows no `-c`, after it left a part of the copy.
    let cp = fs::canonicalize(guest.path("bin/cp")).unwrap();
    fs::remove_file(guest.path("bin/cp")).unwrap();
    let body = format!(
        "#!/bin/bash\nif [ \"$1\" = -cR ]; then mkdir -p \"$3/part\"; exit 1; fi\nexec '{}' \"$@\"\n",
        cp.display()
    );
    guest.write_program("bin/cp", &body);
    let output = guest.run(&settled(&Case::azure(), "wait"), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    let agent = "home/azure-agents/kinhin-1";
    assert_eq!(guest.read(&format!("{agent}/token")), "REGTOKEN");
    assert_eq!(guest.read(&format!("{agent}/ran")), "true --once\n");
    assert!(!guest.path(agent).join("part").exists());
}

// BitbucketRegistrationScriptTests.testGuestOfTheOtherOSFailsRegistration
#[test]
fn a_bitbucket_runner_needs_the_system_it_was_made_for() {
    let runner = "printf '%s\\0' \"$@\" > \"$HOME/args.new\"\nmv \"$HOME/args.new\" \"$HOME/args\"\n\
                  until [ -e \"$KH_ROOT/stop\" ]; do sleep 0.01; done";
    for (system, label, runtime) in [("Linux", "linux", "linux-shell"), ("Darwin", "kinhin", "macos")] {
        let programs = [
            ("home/bitbucket-runner/runner.sh", runner),
            ("bin/uname", &*format!("echo {system}")),
        ];
        let case = Case {
            labels: vec![label.to_owned()],
            ..Case::bitbucket()
        };
        let right = guest(&programs);
        let started = "until [ -e \"$HOME/args\" ]; do sleep 0.01; done";
        let output = right.run(&(settled(&case, started) + "\n: > \"$KH_ROOT/stop\""), &[]);
        assert!(output.status.success(), "{}", stderr(&output));
        let arguments = right.arguments("home/args");
        assert!(arguments.contains(&runtime.to_owned()), "{arguments:?}");

        let other = if label == "linux" { "Darwin" } else { "Linux" };
        let wrong = guest(&[programs[0], ("bin/uname", &format!("echo {other}"))]);
        let output = wrong.run(&script(&case), &[]);
        assert_eq!(output.status.code(), Some(1));
        let said = String::from_utf8_lossy(&output.stdout).into_owned();
        assert!(said.starts_with("this guest is "), "{said}");
        assert!(!wrong.path("home/args").exists());
    }
}

// GuestLoginPathPreludeTests
#[test]
fn a_vm_has_the_directories_of_its_user_first_in_the_path() {
    let guest = guest(&[]);
    fs::create_dir_all(guest.path("home/.local/share/mise/shims")).unwrap();
    let say = |file: &str| format!("printf '%s' \"$PATH\" > {file}\n");
    // Only the first time counts for the order: macOS puts its own directories first again whenever it is asked.
    let twice = [vm::LOGIN_PATH, &say("first"), vm::LOGIN_PATH, &say("path")].concat();
    let output = guest.run(&twice, &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    let (first, path) = (guest.read("first"), guest.read("path"));
    let shims = guest.path("home/.local/share/mise/shims").display().to_string();
    assert!(first.starts_with(&shims), "{first}");
    assert_eq!(path.matches(&shims).count(), 1, "{path}");
}

/// Runs the script before several runners, in a guest whose `sudo` does what it is asked.
fn lock(system: &str, programs: &[(&str, &str)]) -> (Guest, Output) {
    let system = format!("echo {system}");
    let mut all = vec![
        ("bin/uname", &*system),
        (
            "bin/sudo",
            "shift; echo \"$1 $2 $3\" >> \"$KH_ROOT/asked\"; exec \"$@\"",
        ),
        ("bin/od", "echo 00112233445566778899aabbccddeeff0011223344556677"),
        ("bin/launchctl", ":"),
        ("bin/pkill", "echo killed >> \"$KH_ROOT/killed\""),
        ("bin/netstat", ":"),
    ];
    all.extend(programs);
    let guest = guest(&all);
    let script = vm::shared_guest_script().replace("sleep 1\n", ":\n") + "echo locked\n";
    let output = guest.run(&script, &[]);
    (guest, output)
}

const SHADOW: &str = "echo \"root:$(cat \"$KH_ROOT/hash\" 2>/dev/null || echo old):1\"";

// GuestAdminLockRegistrationTests, StrictGuestScriptTests, GuestAgentStopScriptTests
#[test]
fn a_vm_that_is_shared_has_no_known_password_and_no_guest_agent() {
    let takes = "cat > \"$KH_ROOT/hash\"";
    let (guest, output) = lock("Linux", &[("bin/getent", SHADOW), ("bin/chpasswd", takes)]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert_eq!(guest.read("hash").lines().next().unwrap().len(), "root:".len() + 48);
    assert!(
        !guest.read("asked").contains("0011223344"),
        "no argument has the password"
    );
    // On macOS, where the agent ends when it is asked to.
    let dscl = "case \"$2\" in -authonly) [ \"$4\" != admin ] ;; *) : ;; esac";
    let agent = "[ ! -e \"$KH_ROOT/killed\" ]";
    let (guest, output) = lock("Darwin", &[("bin/dscl", dscl), ("bin/pgrep", agent)]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert_eq!(guest.read("killed"), "killed\n");
    let asked = guest.read("asked");
    assert_eq!(asked.matches("org.cirruslabs.tart-guest-agent").count(), 4, "{asked}");
}

#[test]
fn a_vm_that_cannot_be_locked_gets_no_runners() {
    let (_, output) = lock("Linux", &[("bin/getent", SHADOW), ("bin/chpasswd", "cat > /dev/null")]);
    let still_the_default = lock("Darwin", &[("bin/dscl", ":"), ("bin/pgrep", "exit 1")]).1;
    for output in [output, still_the_default] {
        assert_eq!(output.status.code(), Some(1));
        let message = stderr(&output);
        let expected = "could not replace the password of root; refusing to share this guest between runners\n";
        assert!(message.ends_with(expected), "{message}");
    }
    let dscl = "case \"$2\" in -authonly) [ \"$4\" != admin ] ;; *) : ;; esac";
    let (_, output) = lock("Darwin", &[("bin/dscl", dscl), ("bin/pgrep", ":")]);
    assert_eq!(output.status.code(), Some(1));
    let message = stderr(&output);
    assert!(message.contains("could not stop Tart's guest agent"), "{message}");
}
