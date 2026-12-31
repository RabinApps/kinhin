//! The scripts in a real shell, with stand-ins for the runner and for everything that would change this machine.

use std::fs;
use std::io::Write as _;
use std::os::unix::fs::{PermissionsExt as _, symlink};
use std::path::{Path, PathBuf};
use std::process::{Command, Output, Stdio};

use kinhin_bootstrap::shell_word;
use kinhin_domain::{ForgeId, IsolationMode};
use proptest::prelude::*;
use tempfile::TempDir;

use crate::golden::GOLDEN;
use crate::request::Case;

mod azure;
mod bitbucket;
mod buildkite;
mod gitlab;
mod relay;
mod strict;
mod tart;
mod toolchains;
mod vm_image;

/// Runs `script` over standard input, as the runtimes do.
fn run(command: &mut Command, script: &str) -> Output {
    let mut child = command
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    // The shell may stop reading early; its exit status says why.
    let _ = child.stdin.take().unwrap().write_all(script.as_bytes());
    child.wait_with_output().unwrap()
}

fn stderr(output: &Output) -> String {
    String::from_utf8_lossy(&output.stderr).into_owned()
}

// GiteaCredentialTests.testTheScriptsAreValidBash, RunnerUserPrivilegeTests.testScriptsWithEveryOptionAreValidBash
#[test]
fn every_script_is_valid_bash() {
    for (name, script) in GOLDEN {
        let output = run(Command::new("bash").arg("-n"), script);
        assert!(
            output.status.success() && output.stderr.is_empty(),
            "{name}: {}",
            stderr(&output)
        );
    }
}

/// Any text a shell can hold, mostly made of what a shell acts on.
fn hostile_text() -> impl Strategy<Value = String> {
    let special = prop::sample::select(
        "'\"$`\\;&|()<>*?~#!{}[]=- \n\r\t\u{301}\u{200d}é🙂aHOME"
            .chars()
            .collect::<Vec<_>>(),
    );
    prop_oneof![
        3 => prop::collection::vec(special, 0..24).prop_map(String::from_iter),
        1 => any::<String>().prop_map(|text| text.replace('\0', "")),
    ]
}

proptest! {
    // RunnerBootstrapQuotingTests.testShellQuoteRoundTripsThroughSh and
    // ShellWordTests.testAShellReadsAHostileNameAsOneLiteralWord
    #[test]
    fn a_shell_reads_a_quoted_word_back_unchanged(values in prop::collection::vec(hostile_text(), 1..8)) {
        let words: Vec<String> = values.iter().map(|value| shell_word(value)).collect();
        let output = run(&mut Command::new("sh"), &format!("printf '%s\\0' {}", words.join(" ")));
        prop_assert!(output.status.success(), "{}", stderr(&output));
        let expected = values.join("\0") + "\0";
        prop_assert_eq!(String::from_utf8(output.stdout).unwrap(), expected);
    }
}

/// A guest in a temporary directory: `/opt/gitea-runner` moves there, and the only commands are its own stand-ins and a
/// few harmless ones, so a script can never reach the system's `useradd` or `mount`.
struct Guest {
    root: TempDir,
}

const HARMLESS: [&str; 19] = [
    "bash", "cat", "chmod", "cp", "cut", "dirname", "env", "grep", "head", "ln", "mkdir", "mkfifo", "mv", "rm", "sh",
    "sleep", "tail", "tr", "true",
];

/// `register` keeps its arguments and the token it was given; `daemon` keeps its arguments and the registration it
/// reads. `$KH_SAYS` is what `register` logs, `$KH_FAILS` makes it fail.
const RUNNER: &str = r#"#!/bin/bash
echo "$1 ${PWD##*/}" >> "$KH_ROOT/order"
printf '%s\0' "$@" > "$1.args"
if [ "$1" = daemon ]; then
  IFS= read -r registration < .runner
  echo "$registration" > daemon.registration
  exit 0
fi
echo "${KH_SAYS:-registered}"
[ -z "${KH_FAILS:-}" ] || exit 1
while [ "$1" != --token-file ]; do shift; done
cat "$2" > token
echo "registration of ${PWD##*/}" > .runner
"#;

/// GitHub's: `config.sh` keeps its arguments and the token in its environment, and fails for the runner `$KH_FAILS`.
const CONFIG: &str = r#"#!/bin/bash
[ "$1" != remove ] || exit 0
printf '%s\0' "$@" > config.args
printf '%s' "$ACTIONS_RUNNER_INPUT_TOKEN" > token
[ "$6" != "${KH_FAILS:-}" ] || exit 3
: > .runner
"#;
const RUN: &str = "#!/bin/bash\necho \"${ACTIONS_RUNNER_INPUT_TOKEN:-no token}\" > started\n";

/// One of a scale set: keeps its arguments and the config it was given, and whether its file is still there. It runs
/// until the script has looked at it, which the stand-in for the wait of two seconds tells it.
const JIT_RUN: &str = r#"#!/bin/bash
printf '%s\0' "$@" > run.args
printf '%s' "$ACTIONS_RUNNER_INPUT_JITCONFIG" > config
[ ! -e .kinhin-jitconfig ] || echo "the file is still there" > left
[ -z "${KH_DIES:-}" ] || { echo "job was cancelled"; exit 1; }
: > "$KH_ROOT/started-${PWD##*/}"
while [ -d "$KH_ROOT" ] && [ ! -e "$KH_ROOT/done" ]; do sleep 0.01; done
"#;

/// Each stand-in for a command that needs root or changes users.
const STAND_INS: [(&str, &str); 9] = [
    ("nohup", "exec \"$@\""),
    ("uname", "echo Linux"),
    (
        "id",
        "case \"$1\" in -u|-g) echo 0 ;; -un|-gn) echo root ;; *) [ -d \"$KH_ROOT/homes/$1\" ] ;; esac",
    ),
    ("useradd", "for name; do :; done; mkdir -p \"$KH_ROOT/homes/$name\""),
    ("getent", "exit 2"),
    ("chown", "exit 0"),
    ("runuser", "echo \"$2\" >> \"$KH_ROOT/users\"; shift 3; exec \"$@\""),
    (
        "unshare",
        "echo \"unshare $*\" | head -n 1 >> \"$KH_ROOT/sandbox\"; while [ \"$1\" != -- ]; do shift; done; shift; exec \"$@\"",
    ),
    ("mount", "echo \"mount $*\" >> \"$KH_ROOT/sandbox\""),
];

const SETPRIV: &str = "echo \"setpriv $*\" | head -n 1 >> \"$KH_ROOT/sandbox\"; while [ \"$1\" != -- ]; do shift; done; shift; exec \"$@\"";

impl Guest {
    fn new() -> Self {
        let guest = Self {
            root: tempfile::tempdir().unwrap(),
        };
        for directory in ["bin", "homes", "home", "gitea-runner", "actions-runner", "sudoers.d"] {
            fs::create_dir(guest.path(directory)).unwrap();
        }
        for name in HARMLESS {
            let directories = [Path::new("/usr/bin"), Path::new("/bin")];
            let tool = directories.map(|directory| directory.join(name));
            let tool = tool.iter().find(|tool| tool.exists()).expect(name);
            symlink(tool, guest.path("bin").join(name)).unwrap();
        }
        for (name, body) in STAND_INS.iter().chain(&[("setpriv", SETPRIV)]) {
            guest.write_program(&format!("bin/{name}"), &format!("#!/bin/bash\n{body}\n"));
        }
        // Its only process, which has no name.
        fs::create_dir_all(guest.path("proc/1")).unwrap();
        fs::write(guest.path("proc/1/cmdline"), "").unwrap();
        guest.write_program("gitea-runner/gitea-runner", RUNNER);
        guest.write_program("actions-runner/config.sh", CONFIG);
        guest.write_program("actions-runner/run.sh", RUN);
        guest
    }

    fn path(&self, name: &str) -> PathBuf {
        self.root.path().join(name)
    }

    fn write_program(&self, name: &str, text: &str) {
        let path = self.path(name);
        fs::write(&path, text).unwrap();
        fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
    }

    /// Runs a registration script and waits for its daemons.
    fn run(&self, script: &str, variables: &[(&str, &str)]) -> Output {
        let script = script
            .replace("/opt/", &format!("{}/", self.root.path().display()))
            // The script ends every runner it finds. On this machine that would be real ones, also those in containers.
            .replace("in /proc/[0-9]*", r#"in "$KH_ROOT"/proc/[0-9]*"#)
            .replace("/etc/sudoers.d", self.path("sudoers.d").to_str().unwrap())
            .replace(
                r#"kinhin_h="$(eval "printf '%s' ~$1")""#,
                r#"kinhin_h="$KH_ROOT/homes/$1""#,
            )
            // The search adds /usr/sbin, where this machine may have the real one.
            .replace("command -v sshd", "command -v no-sshd-here")
            .replace("sleep 0.1", "sleep 0.01");
        run(
            Command::new(self.path("bin/bash"))
                .env_clear()
                .env("PATH", self.path("bin"))
                .env("HOME", self.path("home"))
                .env("KH_ROOT", self.root.path())
                .envs(variables.iter().copied())
                .current_dir(self.root.path()),
            &(script + "\nwait\n"),
        )
    }

    fn read(&self, name: &str) -> String {
        fs::read_to_string(self.path(name)).expect(name)
    }

    fn arguments(&self, name: &str) -> Vec<String> {
        self.read(name).split_terminator('\0').map(str::to_owned).collect()
    }
}

/// The case's values arrive as single arguments, and the token only as a file.
#[track_caller]
fn assert_registered(guest: &Guest, case: &Case, index: usize, name: &str) {
    let is_strict = case.isolation == IsolationMode::Strict;
    let labels: Vec<String> = case
        .labels
        .iter()
        .map(|label| {
            if is_strict && !label.contains(':') {
                format!("{label}:host")
            } else {
                label.clone()
            }
        })
        .collect();
    let run = format!("gitea-runner/run-{index}");
    let mut arguments = guest.arguments(&format!("{run}/register.args"));
    // The layout with one user per runner names the file by its full path.
    let token_file = arguments.iter_mut().find(|word| word.ends_with(".kinhin-token"));
    "FILE".clone_into(token_file.unwrap());
    let mut expected = vec!["register", "--no-interactive"];
    if is_strict {
        expected.push("--ephemeral");
    }
    let labels = labels.join(",");
    expected.extend([
        "--instance",
        &case.url,
        "--token-file",
        "FILE",
        "--labels",
        &labels,
        "--name",
        name,
    ]);
    assert_eq!(arguments, expected);
    assert_eq!(guest.read(&format!("{run}/token")), case.token);
    assert!(
        !guest.path(&run).join(".kinhin-token").exists(),
        "the token file is removed"
    );
    assert!(guest.path(&run).join("joblogs").is_dir());
    let config = guest.read(&format!("{run}/config.yaml"));
    let directory = guest.path(&run);
    assert_eq!(
        config,
        format!("log:\n  job:\n    dir: \"{}/joblogs\"\n", directory.display())
    );
}

fn strict(case: Case) -> Case {
    Case {
        isolation: IsolationMode::Strict,
        ..case
    }
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(12))]

    // RunnerBootstrapHostileInputTests: whatever the values hold, the runner gets them as they are.
    #[test]
    fn a_shared_runner_registers_with_exactly_its_values(
        url in hostile_text(),
        token in hostile_text(),
        labels in prop::collection::vec(hostile_text(), 1..4),
    ) {
        let case = Case { url, token, labels, ..Case::default() };
        let guest = Guest::new();
        let output = guest.run(&case.script(), &[]);
        prop_assert!(output.status.success(), "{}", stderr(&output));
        assert_registered(&guest, &case, 1, "kinhin-1");
        prop_assert_eq!(guest.arguments("gitea-runner/run-1/daemon.args"), ["daemon", "--config", "config.yaml"]);
    }
}

/// Opens the directory that a strict script leaves in place of `.runner`, so that it can be deleted.
fn open_runner_directory(guest: &Guest) {
    let directory = guest.path("gitea-runner/run-1/.runner");
    let metadata = fs::metadata(&directory).unwrap();
    assert!(metadata.is_dir());
    assert_eq!(
        metadata.permissions().mode() & 0o777,
        0,
        "the daemon cannot write its credential back"
    );
    fs::set_permissions(directory, fs::Permissions::from_mode(0o700)).unwrap();
}

// GiteaCredentialTests.testTheHiddenStartHandsTheRegistrationOverLast,
// GiteaOneJobRegistrationTests.testAcceptedEphemeralRegistrationIsQuiet
#[test]
fn a_strict_runner_gets_its_registration_once_and_leaves_no_copy() {
    let case = strict(Case::hostile());
    let guest = Guest::new();
    let output = guest.run(&case.script(), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert_registered(&guest, &case, 1, "kinhin-1");
    let daemon = guest.arguments("gitea-runner/run-1/daemon.args");
    assert_eq!(daemon, ["daemon", "--once", "--config", "config.yaml"]);
    let registration = guest.read("gitea-runner/run-1/daemon.registration");
    assert_eq!(registration, "registration of run-1\n");
    assert!(!stderr(&output).contains("starts no runner here"));
    open_runner_directory(&guest);
}

// GiteaOneJobRegistrationTests.testFailedRegistrationStillFailsTheScriptWithItsOutput
#[test]
fn a_failed_strict_registration_stops_the_script_with_its_output() {
    let guest = Guest::new();
    let variables = [("KH_SAYS", "unknown flag: --ephemeral"), ("KH_FAILS", "1")];
    let output = guest.run(&strict(Case::default()).script(), &variables);
    assert_eq!(output.status.code(), Some(1));
    // The scan for a leftover agent may complain about a process that ended meanwhile.
    let message = stderr(&output);
    assert!(message.ends_with("unknown flag: --ephemeral\n"), "{message}");
    assert_eq!(guest.read("order"), "register run-1\n", "no daemon starts");
}

// GiteaCredentialTests.testAnOldServerFallsBackToOneJobOnlyWhenTheCredentialIsHidden. The stand-in's environment can be
// read in /proc, as that of a runner kinhin did not build.
#[cfg(target_os = "linux")]
#[test]
fn a_readable_strict_runner_never_starts_on_an_old_server() {
    let guest = Guest::new();
    let says = "level=error msg=\"poller: cannot register new runner as ephemeral upgrade Gitea\"";
    let output = guest.run(&strict(Case::default()).script(), &[("KH_SAYS", says)]);
    assert_eq!(output.status.code(), Some(1));
    let message = stderr(&output);
    assert!(message.contains("the runner's credential from its memory"), "{message}");
    let run = guest.path("gitea-runner/run-1");
    assert!(!run.join("daemon.registration").exists(), "it never got its credential");
    assert!(!run.join(".runner").exists());
}

// RunnerUserPrivilegeTests.testIsolatedGiteaRegistersEveryRunnerBeforeAnyDaemonStarts,
// RunnerUserHardeningTests.testGiteaConfigAndJitLogTailRunAsTheRunnerUser
#[cfg(target_os = "linux")]
#[test]
fn runners_that_share_a_guest_register_as_their_own_user_before_any_starts() {
    let case = Case {
        runners: 2,
        ..Case::hostile()
    };
    let guest = Guest::new();
    let output = guest.run(&case.script(), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert_registered(&guest, &case, 1, "kinhin-1-r1");
    assert_registered(&guest, &case, 2, "kinhin-1-r2");
    let order = guest.read("order");
    let order: Vec<&str> = order.lines().collect();
    assert_eq!(order[..2], ["register run-1", "register run-2"]);
    let mut started = order[2..].to_vec();
    started.sort_unstable();
    assert_eq!(started, ["daemon run-1", "daemon run-2"]);
    let users = guest.read("users");
    for user in ["kinhin-r1", "kinhin-r2"] {
        assert!(guest.path("homes").join(user).is_dir());
        assert!(users.lines().any(|line| line == user), "{users}");
    }
    assert!(!guest.path("sandbox").exists());
    let left: Vec<_> = fs::read_dir(guest.path("home")).unwrap().collect();
    assert!(
        left.is_empty(),
        "no copy of the token stays in the home directory: {left:?}"
    );
}

// RunnerSandboxScriptTests.testTheInitScriptDropsEveryPrivilege, testASingleSandboxedRunnerKeepsTheBareName
#[cfg(target_os = "linux")]
#[test]
fn a_sandboxed_runner_starts_in_its_own_namespaces_without_privileges() {
    let case = Case {
        sandbox: true,
        ..Case::hostile()
    };
    let guest = Guest::new();
    let output = guest.run(&case.script(), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    assert_registered(&guest, &case, 1, "kinhin-1");
    assert_eq!(guest.read("order"), "register run-1\ndaemon run-1\n");
    let sandbox = guest.read("sandbox");
    let count = |start: &str| sandbox.lines().filter(|line| line.starts_with(start)).count();
    // Once to find out whether the guest can, and once for the runner.
    assert_eq!(
        count("unshare --mount --pid --ipc --fork --kill-child --mount-proc -- sh -c"),
        2
    );
    assert_eq!(count("mount -t tmpfs -o mode=1777,nosuid,nodev tmpfs /tmp"), 2);
    let drop = "--clear-groups --no-new-privs --inh-caps=-all --bounding-set=-all -- ";
    assert_eq!(count(&format!("setpriv --reuid=nobody --regid=0 {drop}true")), 1);
    assert_eq!(count(&format!("setpriv --reuid=kinhin-r1 --regid=0 {drop}env ")), 1);
}

/// The arguments `config.sh` gets for a runner of `case`.
fn github_arguments(case: &Case, name: &str, work: &Path) -> Vec<String> {
    let (labels, work) = (case.labels.join(","), work.display().to_string());
    let options = ["--url", &case.url, "--labels", &labels, "--name", name];
    let more = ["--unattended", "--replace", "--ephemeral", "--work", &work];
    options.iter().chain(&more).map(|word| (*word).to_owned()).collect()
}

fn hostile_github() -> Case {
    Case {
        forge: ForgeId::GitHub,
        ..Case::hostile()
    }
}

// RunnerBootstrapHostileInputTests, GitHub; GitHubRegisterTokenTests.testContainerScriptKeepsTheTokenOutOfArgv
#[test]
fn a_github_runner_registers_with_exactly_its_values() {
    let (guest, case) = (Guest::new(), hostile_github());
    let output = guest.run(&case.script(), &[]);
    assert!(output.status.success(), "{}", stderr(&output));
    let expected = github_arguments(&case, "kinhin-1", &guest.path("work-1"));
    assert_eq!(guest.arguments("actions-runner/config.args"), expected);
    assert_eq!(guest.read("actions-runner/token"), case.token);
    assert_eq!(guest.read("actions-runner/started"), "no token\n");
}

// As the script of Swift: one runner that cannot register does not cost the others
#[test]
fn a_github_runner_that_cannot_register_is_left_out() {
    let (guest, case) = (Guest::new(), hostile_github());
    let two = Case {
        runners: 2,
        ..case.clone()
    };
    let output = guest.run(&two.script(), &[("KH_FAILS", "kinhin-1-r1")]);
    let message = stderr(&output);
    assert!(output.status.success(), "{message}");
    let skipped = "kinhin: skipping runner kinhin-1-r1: config.sh failed with exit 3\n";
    assert!(message.ends_with(skipped), "{message}");
    let expected = github_arguments(&case, "kinhin-1-r2", &guest.path("work-2"));
    assert_eq!(guest.arguments("actions-runner-2/config.args"), expected);
    assert_eq!(guest.read("actions-runner-2/token"), case.token);
    assert_eq!(guest.read("actions-runner-2/started"), "no token\n");
    assert!(!guest.path("actions-runner-1/started").exists());
    assert!(!guest.path("actions-runner-2/.kinhin-token").exists());

    let one = Case { sandbox: true, ..case };
    let output = Guest::new().run(&one.script(), &[("KH_FAILS", "kinhin-1")]);
    assert_eq!(output.status.code(), Some(1), "{}", stderr(&output));
}

/// Runs the script of `case` with runners that live until it ends, or die at once.
fn run_scale_set(guest: &Guest, case: &Case, dies: &str) -> Output {
    guest.write_program("actions-runner/run.sh", JIT_RUN);
    // Waits for the runner started last instead of two seconds.
    let wait =
        "until ! kill -0 \"$runner_pid\" 2>/dev/null || [ -e \"$KH_ROOT/started-${PWD##*/}\" ]; do sleep 0.01; done";
    // Only root can write to the folder of the numbers.
    let run = guest.path("run").display().to_string();
    let script = case.script().replace("sleep 2\n", &format!("{wait}\n"));
    let script = script.replace("/var/run", &run);
    guest.run(&(script + "\n: > \"$KH_ROOT/done\""), &[("KH_DIES", dies)])
}

// GitHubScaleSetJitTests: the config comes by the environment, and no process list shows it
#[test]
fn a_runner_of_a_scale_set_gets_its_config_by_the_environment() {
    let guest = Guest::new();
    let output = run_scale_set(&guest, &Case::scale_set(), "");
    assert!(output.status.success(), "{}", stderr(&output));
    assert_eq!(guest.read("actions-runner/config"), "eyJhIjoxfQ==");
    assert_eq!(guest.read("actions-runner/run.args"), "\0");
    assert!(!guest.path("actions-runner/left").exists());

    let guest = Guest::new();
    let output = run_scale_set(&guest, &Case::two_of_a_scale_set(), "");
    assert!(output.status.success(), "{}", stderr(&output));
    for (index, config) in [(1, "eyJhIjo1fQ=="), (2, "eyJhIjo2fQ==")] {
        let directory = format!("actions-runner-{index}");
        assert_eq!(guest.read(&format!("{directory}/config")), config);
        assert!(!guest.path(&format!("{directory}/left")).exists());
    }
}

#[test]
fn a_runner_of_a_scale_set_that_ends_at_once_is_an_error_with_its_words() {
    for case in [Case::scale_set(), Case::two_of_a_scale_set()] {
        let output = run_scale_set(&Guest::new(), &case, "yes");
        assert_eq!(output.status.code(), Some(1), "{}", stderr(&output));
        let said = String::from_utf8_lossy(&output.stdout).into_owned();
        assert!(
            said.ends_with("runner exited immediately:\njob was cancelled\n"),
            "{said}"
        );
    }
}
