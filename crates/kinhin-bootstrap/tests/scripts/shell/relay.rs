//! The runner of a job from Kinhin Relay, which is asked how it ended. It starts like one of a scale set.

use kinhin_bootstrap::{PushedForge, runner_process_from_output, runner_process_script};
use kinhin_domain::{RegistrationGuest, RunnerProcess};
use serde_json::{Value, json};
use sha2::{Digest as _, Sha256};

use super::*;
use crate::relay::{relay, relay_of};

/// Runs until it is told to end, with the status `$KH_STATUS`.
const RUN: &str = r#"#!/bin/bash
printf '%s' "$ACTIONS_RUNNER_INPUT_JITCONFIG" > config
[ -z "${KH_DIES:-}" ] || { echo "job was cancelled"; exit 1; }
: > "$KH_ROOT/started"
while [ -d "$KH_ROOT" ] && [ ! -e "$KH_ROOT/done" ]; do sleep 0.01; done
exit "${KH_STATUS:-0}"
"#;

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

/// A runner program: keeps what it was given, says that it has its job unless `$KH_IDLE` is set, and runs like [`RUN`].
const PROGRAM: &str = r#"#!/bin/bash
printf '%s\0' "$@" > runner.args
printf '%s %s' "${CI_SERVER_TOKEN:-}" "${CI_SERVER_URL:-}" > environment
[ -z "${KH_DIES:-}" ] || { echo "no such runner"; exit 1; }
[ -n "${KH_IDLE:-}" ] || printf '%s\n' 'level=info msg="task started" job=test' 'Checking for jobs... received  job=2'
: > "$KH_ROOT/started"
while [ -d "$KH_ROOT" ] && [ ! -e "$KH_ROOT/done" ]; do sleep 0.01; done
exit "${KH_STATUS:-0}"
"#;

/// Answers with the program, and a list of digests that names it. Keeps the addresses.
const CURL: &str = r#"#!/bin/bash
for last; do :; done
if [ "${*: -2:1}" = -o ]; then
  echo "${*: -3:1}" >> "$KH_ROOT/asked"
  cp "$KH_ROOT/program" "$last"
else
  echo "$last" >> "$KH_ROOT/asked"
  cat "$KH_ROOT/digests"
fi
"#;

/// A guest that can download the program under the names of both servers' releases.
fn downloads(system: &str, machine: &str) -> Guest {
    let guest = Guest::new();
    guest.write_program("program", PROGRAM);
    guest.write_program("bin/curl", CURL);
    let uname = format!("#!/bin/bash\n[ \"$1\" = -s ] && echo {system} || echo {machine}\n");
    guest.write_program("bin/uname", &uname);
    // Linux has `sha256sum` and macOS `shasum`, a script that looks for its other half where it is itself.
    for name in ["awk", "kill", "sha256sum", "shasum"] {
        let tool = ["/usr/bin", "/bin"].map(|folder| Path::new(folder).join(name));
        if let Some(tool) = tool.iter().find(|tool| tool.exists()) {
            let program = format!("#!/bin/bash\nexec {} \"$@\"\n", tool.display());
            guest.write_program(&format!("bin/{name}"), &program);
        }
    }
    let digest = Sha256::digest(PROGRAM);
    let digest = digest
        .iter()
        .fold(String::new(), |text, byte| text + &format!("{byte:02x}"));
    let names = ["linux-amd64", "linux-arm64", "darwin-arm64"].map(|platform| {
        format!("{digest}  gitea-runner-6.2.1-{platform}\n{digest} *binaries/gitlab-runner-{platform}\n")
    });
    fs::write(guest.path("digests"), names.concat()).unwrap();
    guest
}

#[test]
fn a_job_of_another_server_runs_with_the_servers_own_runner() {
    let (container, vm) = (RegistrationGuest::LinuxContainer, RegistrationGuest::TartVm);
    for (forge, kind, system, machine, asked) in [
        (
            PushedForge::Gitea,
            container,
            "Linux",
            "x86_64",
            "https://gitea.com/gitea/runner/releases/download/v6.2.1/gitea-runner-6.2.1-linux-amd64",
        ),
        (
            PushedForge::Gitea,
            vm,
            "Darwin",
            "arm64",
            "https://gitea.com/gitea/runner/releases/download/v6.2.1/gitea-runner-6.2.1-darwin-arm64",
        ),
        (
            PushedForge::GitLab,
            container,
            "Linux",
            "aarch64",
            "https://gitlab-runner-downloads.s3.amazonaws.com/v19.7.0/binaries/gitlab-runner-linux-arm64",
        ),
        (
            PushedForge::GitLab,
            vm,
            "Darwin",
            "arm64",
            "https://gitlab-runner-downloads.s3.amazonaws.com/v19.7.0/binaries/gitlab-runner-darwin-arm64",
        ),
    ] {
        let guest = downloads(system, machine);
        let output = guest.run(&script(&guest, &relay_of(forge), kind), &[("KH_STATUS", "3")]);
        assert!(output.status.success(), "{}", stderr(&output));
        assert_eq!(guest.read("asked").lines().next(), Some(asked));
        assert_eq!(said(&guest, "first"), Some(RunnerProcess::Running));
        assert_eq!(said(&guest, "last"), Some(RunnerProcess::Exited(Some(3))));

        let folder = if kind == vm { "home/" } else { "" };
        let read = |name: &str| guest.read(&format!("{folder}kinhin-relay-runner/{name}"));
        let arguments = guest.arguments(&format!("{folder}kinhin-relay-runner/runner.args"));
        assert!(!arguments.iter().any(|argument| argument.contains("it's-a-token")));
        if forge == PushedForge::Gitea {
            assert_eq!(arguments, ["--config", "config.yaml", "daemon", "--once"]);
            assert_eq!(read("environment"), " ");
            let registration: Value = serde_json::from_str(&read(".runner")).unwrap();
            let expected = json!({"id": 7, "uuid": "u-1", "name": "relay \"$HOME\"", "token": "it's-a-token",
                "address": "https://git.example.com/sub", "labels": ["rr-r1:host"], "ephemeral": true});
            assert_eq!(registration, expected);
            let settings: Value = serde_json::from_str(&read("config.yaml")).unwrap();
            let file = settings["runner"]["file"].as_str().unwrap();
            assert!(file.ends_with("/kinhin-relay-runner/.runner"), "{file}");
            assert_eq!(settings["cache"]["enabled"], false);
        } else {
            assert_eq!(arguments[..3], ["run-single", "--description", "relay \"$HOME\""]);
            assert_eq!(read("environment"), "it's-a-token https://git.example.com/sub");
            assert!(!guest.path(&format!("{folder}kinhin-relay-runner/.token")).exists());
        }
    }
}

/// It ends before anything can look at it.
#[test]
fn a_short_job_of_another_server_is_no_error() {
    for forge in [PushedForge::Gitea, PushedForge::GitLab] {
        let guest = downloads("Linux", "x86_64");
        guest.write_program("done", "");
        let script = script(&guest, &relay_of(forge), RegistrationGuest::LinuxContainer);
        let script = script.replace(" || [ -e \"$KH_ROOT/started\" ]", "");
        let output = guest.run(&script, &[]);
        assert!(output.status.success(), "{}", stderr(&output));
        assert!(output.stdout.ends_with(b"runner started\n"));
        assert_eq!(guest.read("run/kinhin-relay/exit"), "0\n");
    }
}

#[test]
fn a_runner_that_another_server_does_not_know_is_an_error_with_its_words() {
    let guest = downloads("Linux", "x86_64");
    let case = relay_of(PushedForge::Gitea);
    let output = guest.run(
        &script(&guest, &case, RegistrationGuest::LinuxContainer),
        &[("KH_DIES", "yes")],
    );
    assert_eq!(output.status.code(), Some(1), "{}", stderr(&output));
    let said = String::from_utf8_lossy(&output.stdout).into_owned();
    assert!(said.ends_with("runner exited immediately:\nno such runner\n"), "{said}");
}

#[test]
fn a_changed_download_never_runs() {
    let guest = downloads("Linux", "x86_64");
    guest.write_program("program", "#!/bin/bash\n: > \"$KH_ROOT/started\"\n");
    let case = relay_of(PushedForge::GitLab);
    let output = guest.run(&script(&guest, &case, RegistrationGuest::LinuxContainer), &[]);
    assert!(!output.status.success());
    assert!(stderr(&output).contains("SHA-256 mismatch"), "{}", stderr(&output));
    assert!(!guest.path("started").exists());
}

/// Its job was cancelled before the runner could take it.
#[test]
fn a_gitea_runner_does_not_wait_for_ever() {
    let guest = downloads("Linux", "x86_64");
    let kind = RegistrationGuest::LinuxContainer;
    let script = relay_of(PushedForge::Gitea).build(kind).unwrap();
    let script = script
        .expose()
        .replace("-ge 300 ]", "-ge 2 ]")
        .replace("sleep 1\n", "sleep 0.01\n")
        .replace("sleep 2\n", "")
        .replace("if ! kill -0 \"$runner_pid\"", "if false && ! kill -0 \"$runner_pid\"")
        .replace("/var/run", &guest.path("run").display().to_string());
    let output = guest.run(&script, &[("KH_IDLE", "yes")]);
    assert!(output.status.success(), "{}", stderr(&output));
    let log = guest.read("kinhin-relay-runner/run.log");
    assert!(log.ends_with("no job came within 5 minutes\n"), "{log}");
    assert_eq!(guest.read("run/kinhin-relay/exit"), "143\n");
}
