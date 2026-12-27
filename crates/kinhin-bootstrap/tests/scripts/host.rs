//! Runners on the machine itself. The parts of `HostRuntimeTests` about what is registered.

use std::ffi::OsString;
use std::path::{Path, PathBuf};

use kinhin_bootstrap::{BootstrapError, HostAgent, HostFile, HostRegistration, HostRunner};
use kinhin_domain::{ForgeId, HostOs, IsolationMode, RegistrationGuest, Secret};

use crate::request::{Case, strings};

const FOLDER: &str = "Application Support/kinhin-1";

fn on_host(case: &Case) -> HostRegistration {
    case.on_host(Path::new(FOLDER)).unwrap()
}

/// The arguments that register `runner`.
fn registers(runner: &HostRunner) -> &[String] {
    &runner.register.as_ref().unwrap().arguments
}

/// `path` in quotes, as the settings have it.
fn quoted(path: &Path) -> String {
    format!("\"{}\"", path.display().to_string().replace('\\', r"\\"))
}

/// A job can read the credential of its runner, so a strict one asks the server for a runner that takes one job, and
/// does not start when the server has not given one.
#[test]
fn a_strict_runner_registers_for_one_job() {
    let case = Case {
        isolation: IsolationMode::Strict,
        ..Case::default()
    };
    let registration = on_host(&case);
    let [runner] = registration.runners.as_slice() else {
        panic!("{} runners", registration.runners.len());
    };
    assert_eq!(
        registers(runner)[2..6],
        ["register", "--no-interactive", "--ephemeral", "--instance"]
    );
    let refusal = runner.refusal.as_ref().unwrap();
    // What gitea-runner 3.5.0 says on Gitea before 1.24.
    let said = "poller: cannot register new runner as ephemeral upgrade Gitea to gain security, run-once will be used \
                automatically";
    assert!(said.contains(&refusal.said));
    let start = "kinhin: isolation: strict starts no runner here: this server ignores --ephemeral";
    assert!(refusal.why.starts_with(start), "{}", refusal.why);
    let shared = on_host(&Case::default());
    assert!(shared.runners.iter().all(|runner| runner.refusal.is_none()));
}

// HostRuntimeTests.testGiteaRegistrationScript
#[test]
fn a_single_runner_has_the_name_of_its_instance() {
    let registration = on_host(&Case::default());
    assert_eq!(registration.agent, HostAgent::Gitea);
    let [runner] = registration.runners.as_slice() else {
        panic!("{} runners", registration.runners.len());
    };
    assert_eq!(
        (runner.folder.as_str(), runner.folders.clone()),
        ("gitea-1", strings(&["joblogs"]))
    );
    let folder = Path::new(FOLDER).join("gitea-1");
    let config = format!(
        "log:\n  job:\n    dir: {}\nhost:\n  workdir_parent: {}\n",
        quoted(&folder.join("joblogs")),
        quoted(&folder.join("work")),
    );
    let settings = runner.config.as_ref().unwrap();
    assert_eq!((settings.name.as_str(), &settings.content), ("config.yaml", &config));
    assert_eq!(
        registers(runner),
        [
            "-c",
            "config.yaml",
            "register",
            "--no-interactive",
            "--instance",
            "https://gitea.example.com",
            "--token-file",
            ".kinhin-token",
            "--name",
            "kinhin-1",
            "--labels",
            "kinhin-linux:host,ubuntu:host,kinhin-host:host",
        ]
    );
    // The Swift engine recognises a daemon it has to stop by these words.
    assert_eq!(runner.run.arguments, ["-c", "config.yaml", "daemon"]);
    let programs = [&runner.run, runner.register.as_ref().unwrap()].map(|command| command.program.as_str());
    assert_eq!(programs, ["gitea-runner"; 2]);
    let on_windows = Case::default().on(HostOs::Windows, Path::new(FOLDER)).unwrap();
    assert_eq!(on_windows.runners[0].run.program, "gitea-runner.exe");
}

#[test]
fn several_runners_have_folders_and_names_of_their_own() {
    let case = Case {
        runners: 2,
        ..Case::forgejo()
    };
    let registration = on_host(&case);
    let names: Vec<_> = registration
        .runners
        .iter()
        .map(|runner| (runner.folder.as_str(), registers(runner)[8].as_str()))
        .collect();
    assert_eq!(names, [("gitea-1", "--name"), ("gitea-2", "--name")]);
    let names: Vec<_> = registration
        .runners
        .iter()
        .map(|runner| &registers(runner)[9])
        .collect();
    assert_eq!(names, ["kinhin-1-r1", "kinhin-1-r2"]);
}

/// `ps` shows arguments to every user of the machine.
#[test]
fn the_token_is_only_in_its_file_and_values_stay_as_they_are() {
    let case = Case::hostile();
    let [runner] = on_host(&case).runners.try_into().ok().unwrap();
    let file = HostFile {
        name: ".kinhin-token".to_owned(),
        content: case.token.clone(),
    };
    assert!(runner.token.as_ref() == Some(&file));
    assert_eq!(registers(&runner)[5], case.url);
    let has_token = |text: &String| text.contains(&case.token);
    assert!(
        !registers(&runner).iter().chain(&runner.run.arguments).any(has_token)
            && !has_token(&runner.config.unwrap().content)
    );
}

// HostRuntimeTests.testHostLabels
#[test]
fn every_label_runs_its_jobs_on_the_machine_itself() {
    for (labels, expected) in [
        (strings(&[]), "kinhin-host:host"),
        (
            strings(&["macos", "macos:docker://x", "kinhin-host", "", ":", ":odd"]),
            "macos:host,kinhin-host:host,odd:host",
        ),
    ] {
        let case = Case {
            pool_labels: Some(labels),
            ..Case::default()
        };
        assert_eq!(registers(&on_host(&case).runners[0])[11], expected);
    }
}

#[test]
fn a_forge_without_host_runners_is_refused() {
    for &forge in ForgeId::ALL {
        let case = Case {
            forge,
            runner_tokens: [("kinhin-1".to_owned(), "w||r|c|s".to_owned())].into(),
            ..Case::gitlab()
        };
        let guest = RegistrationGuest::Host;
        let is_ported = !matches!(forge, ForgeId::Buildkite | ForgeId::AzureDevOps | ForgeId::KinhinRelay);
        let expected = (!is_ported).then_some(BootstrapError::NotPorted { forge, guest });
        assert_eq!(case.on_host(Path::new(FOLDER)).err(), expected, "{forge:?}");
    }
}

// HostRuntimeTests.testGitHubRegistrationScript, but each runner has a folder of its own
#[test]
fn a_github_runner_registers_without_a_shell_and_without_its_token_as_an_argument() {
    let case = Case {
        runners: 2,
        forge: ForgeId::GitHub,
        ..Case::hostile()
    };
    let registration = on_host(&case);
    assert_eq!(registration.agent, HostAgent::GitHub);
    for (agent, name, folder) in [
        (HostAgent::Gitea, "gitea-runner", None),
        (HostAgent::GitHub, "actions-runner", Some("actions-runner")),
        (HostAgent::GitLab, "gitlab-runner", None),
        (HostAgent::Bitbucket, "bitbucket-runner", Some("bitbucket-runner")),
    ] {
        assert_eq!((agent.name(), agent.folder()), (name, folder));
        assert_eq!(agent.is_copied(), agent == HostAgent::GitHub);
    }
    let folders: Vec<_> = registration
        .runners
        .iter()
        .map(|runner| runner.folder.as_str())
        .collect();
    assert_eq!(folders, ["github-1", "github-2"]);
    let runner = &registration.runners[1];
    let labels = case.labels.join(",");
    let expected = [
        "configure",
        "--url",
        &case.url,
        "--labels",
        &labels,
        "--name",
        "kinhin-1-r2",
        "--unattended",
        "--replace",
        "--ephemeral",
        "--work",
        "_work",
    ];
    assert_eq!(registers(runner), expected);
    let register = runner.register.as_ref().unwrap();
    assert_eq!(register.program, "bin/Runner.Listener");
    let variables: Vec<_> = register.environment.iter().collect();
    assert_eq!(variables, [(&"ACTIONS_RUNNER_INPUT_TOKEN".to_owned(), &case.token)]);
    // The job gets what the runner had.
    assert_eq!(runner.run.program, "run.sh");
    assert_eq!(
        runner.run.environment,
        [("RUNNER_ALLOW_RUNASROOT".to_owned(), "1".to_owned())].into()
    );
    assert!(runner.run.arguments.is_empty() && runner.config.is_none() && runner.token.is_none());

    let on_windows = Case::github().on(HostOs::Windows, Path::new(FOLDER)).unwrap();
    let runner = &on_windows.runners[0];
    assert_eq!(runner.run.program, "run.cmd");
    assert_eq!(runner.register.as_ref().unwrap().program, "bin/Runner.Listener.exe");
}

#[test]
fn a_runner_of_a_scale_set_only_starts() {
    let [one, two] = on_host(&Case::two_of_a_scale_set()).runners.try_into().ok().unwrap();
    for (runner, config) in [(one, "eyJhIjo1fQ=="), (two, "eyJhIjo2fQ==")] {
        assert!(runner.register.is_none() && runner.run.arguments.is_empty());
        assert_eq!(runner.run.environment["ACTIONS_RUNNER_INPUT_JITCONFIG"], config);
    }
    let case = Case {
        runner_tokens: [].into(),
        ..Case::scale_set()
    };
    let refusal = case.on_host(Path::new(FOLDER)).err();
    assert_eq!(refusal, Some(BootstrapError::MissingJitConfig("kinhin-1".to_owned())));
}

// HostRuntime+GitLab.swift
#[test]
fn a_gitlab_runner_takes_one_job_and_is_removed_afterwards() {
    let registration = on_host(&Case::two_on_gitlab());
    assert_eq!(registration.agent, HostAgent::GitLab);
    for (runner, number) in registration.runners.iter().zip(1..) {
        let (name, token) = (format!("kinhin-1-r{number}"), format!("glrt-{number}"));
        assert_eq!(runner.folder, format!("gitlab-{number}"));
        assert_eq!(runner.folders, ["builds", "cache"]);
        assert!(runner.register.is_none() && runner.config.is_none() && runner.token.is_none());
        let place = |folder: &str| {
            Path::new(FOLDER)
                .join(&runner.folder)
                .join(folder)
                .display()
                .to_string()
        };
        let expected = [
            "run-single",
            "--description",
            &name,
            "--executor",
            "shell",
            "--builds-dir",
            &place("builds"),
            "--cache-dir",
            &place("cache"),
            "--max-builds",
            "1",
        ];
        assert_eq!(runner.run.arguments, expected);
        assert_eq!(runner.run.program, "gitlab-runner");
        let variables: Vec<_> = runner.run.environment.values().collect();
        assert_eq!(variables, [&token, "https://gitlab.example.com/sub"]);
        let removal = runner.removal.as_ref().unwrap();
        assert_eq!(removal.url, "https://gitlab.example.com/sub/api/v4/runners");
        assert_eq!(removal.body, format!("{{\"token\":\"{token}\"}}"));
    }
    let on_windows = Case::gitlab().on(HostOs::Windows, Path::new(FOLDER)).unwrap();
    assert_eq!(on_windows.runners[0].run.program, "gitlab-runner.exe");
}

#[test]
fn a_gitlab_runner_without_what_it_needs_is_refused() {
    let strict = Case {
        isolation: IsolationMode::Strict,
        ..Case::gitlab()
    };
    let (forge, guest) = (ForgeId::GitLab, RegistrationGuest::Host);
    let refusal = strict.on_host(Path::new(FOLDER)).err();
    assert_eq!(refusal, Some(BootstrapError::NotPorted { forge, guest }));
    let without = Case {
        runner_tokens: [].into(),
        ..Case::gitlab()
    };
    let refusal = without.on_host(Path::new(FOLDER)).err();
    assert_eq!(refusal, Some(BootstrapError::MissingRunnerToken("kinhin-1".to_owned())));
    let folder = PathBuf::from(not_text());
    let refusal = Case::gitlab().on_host(&folder).err();
    assert_eq!(refusal, Some(BootstrapError::UnreadablePath(folder)));
}

// HostRuntime+Bitbucket.swift, but without `start.sh`, which needs the secret as an argument
#[test]
fn a_bitbucket_runner_reads_its_secret_from_its_input() {
    let registration = on_host(&Case::two_on_bitbucket());
    assert_eq!(registration.agent, HostAgent::Bitbucket);
    let [one, two] = registration.runners.try_into().ok().unwrap();
    let place = |name: &str| {
        let folder = Path::new(FOLDER).join("bitbucket-1");
        folder.join(name).display().to_string()
    };
    let jar = Path::new("agents")
        .join("bitbucket-runner")
        .join("bin")
        .join("runner.jar");
    let expected = [
        "@/dev/stdin",
        "-XX:-UsePerfData",
        "-XX:+DisableAttachMechanism",
        "-Dfile.encoding=UTF-8",
        "-Dsun.jnu.encoding=UTF-8",
        "-Duser.timezone=UTC",
        &format!("-Dlogback.configurationFile={}", place("logback.xml")),
        "-Dbitbucket.pipelines.runner.account.uuid={ws-1}",
        "-Dbitbucket.pipelines.runner.uuid={run-1}",
        "-Dbitbucket.pipelines.runner.oauth.client.id=client",
        &format!("-Dbitbucket.pipelines.runner.directory.working={}", place("work")),
        "-Dbitbucket.pipelines.runner.environment=PRODUCTION",
        "-Dbitbucket.pipelines.runner.runtime=linux-shell",
        "-Dbitbucket.pipelines.runner.docker.uri=",
        "-Dbitbucket.pipelines.runner.scheduled.state.update.initial.delay.seconds=0",
        "-Dbitbucket.pipelines.runner.scheduled.state.update.period.seconds=30",
        "-Dbitbucket.pipelines.runner.cleanup.previous.folders=false",
        "-Dbitbucket.pipelines.runner.secret.provider.uri=",
        "-Dbitbucket.pipelines.runner.tart.concurrent.runners=1",
        "-jar",
        &jar.display().to_string(),
    ];
    assert_eq!(one.run.arguments, expected);
    assert_eq!(
        (one.run.program.as_str(), one.folder.as_str()),
        ("jdk/bin/java", "bitbucket-1")
    );
    assert_eq!(one.folders, ["work"]);
    assert_eq!(
        one.input.as_deref(),
        Some("\"-Dbitbucket.pipelines.runner.oauth.client.secret=secret\"\n")
    );
    assert!(one.register.is_none() && one.token.is_none() && one.removal.is_none() && one.settles);
    assert!(one.run.environment.is_empty());
    let log = one.config.unwrap();
    assert!(log.name == "logback.xml" && log.content.contains("[%date{ISO8601}]"));
    // The second one is of a repository.
    let repository = "-Dbitbucket.pipelines.runner.repository.uuid={repo-1}".to_owned();
    assert!(two.run.arguments.contains(&repository));

    let hostile = Case {
        runner_tokens: [("kinhin-1".to_owned(), r#"w||r|c|a\b"c d"#.to_owned())].into(),
        ..Case::bitbucket()
    };
    let on_a_mac = hostile.on(HostOs::MacOs, Path::new(FOLDER)).unwrap();
    let runner = &on_a_mac.runners[0];
    assert_eq!(runner.run.program, "jdk/Contents/Home/bin/java");
    assert!(runner.run.arguments[12].ends_with("runtime=macos"));
    let secret = r#""-Dbitbucket.pipelines.runner.oauth.client.secret=a\\b\"c d""#;
    assert_eq!(runner.input, Some(format!("{secret}\n")));
}

#[test]
fn a_bitbucket_runner_that_nothing_vouches_for_is_refused() {
    let case = Case::bitbucket();
    let refusal = |case: &Case, os| case.on(os, Path::new(FOLDER)).err();
    let unchecked = BootstrapError::UncheckedBitbucketRunner;
    assert_eq!(refusal(&case, HostOs::Windows), Some(unchecked));
    assert_eq!(HostAgent::Bitbucket.program(HostOs::Windows), "jdk/bin/java.exe");
    let strict = Case {
        isolation: IsolationMode::Strict,
        ..case.clone()
    };
    assert_eq!(refusal(&strict, HostOs::Linux), Some(BootstrapError::StrictBitbucket));
    let missing = Some(BootstrapError::MissingBitbucketBundle("kinhin-1".to_owned()));
    let without = Case {
        runner_tokens: [].into(),
        ..case.clone()
    };
    assert_eq!(refusal(&without, HostOs::Linux), missing);
    let damaged = Case {
        runner_tokens: [("kinhin-1".to_owned(), "secret".to_owned())].into(),
        ..case.clone()
    };
    assert_eq!(refusal(&damaged, HostOs::Linux), missing);
    let folder = PathBuf::from(not_text());
    assert_eq!(
        case.on_host(&folder).err(),
        Some(BootstrapError::UnreadablePath(folder.clone()))
    );
    let refusal = case.with_agents(HostOs::Linux, Path::new(FOLDER), &folder).err();
    let program = folder.join("bitbucket-runner").join("bin").join("runner.jar");
    assert_eq!(refusal, Some(BootstrapError::UnreadablePath(program)));
}

#[cfg(unix)]
fn not_text() -> OsString {
    std::os::unix::ffi::OsStringExt::from_vec(vec![0xff])
}

#[cfg(windows)]
fn not_text() -> OsString {
    std::os::windows::ffi::OsStringExt::from_wide(&[0xd800])
}

#[test]
fn a_folder_that_no_setting_can_name_is_refused() {
    let folder = PathBuf::from(not_text());
    let refusal = Case::default().on_host(&folder).err();
    assert_eq!(refusal, Some(BootstrapError::UnreadablePath(folder)));
}

#[test]
fn a_registration_survives_the_way_to_the_runtime() {
    let registration = on_host(&Case::hostile());
    assert!(HostRegistration::from_text(&registration.to_text()).unwrap() == registration);
    assert!(HostRegistration::from_text(&Secret::new("set -e".to_owned())).is_err());
}
