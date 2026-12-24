//! Runners on the machine itself. The parts of `HostRuntimeTests` about what is registered.

use std::ffi::OsString;
use std::path::{Path, PathBuf};

use kinhin_bootstrap::{BootstrapError, HostFile, HostRegistration};
use kinhin_domain::{ForgeId, RegistrationGuest, Secret};

use crate::request::{Case, strings};

const FOLDER: &str = "Application Support/kinhin-1";

fn on_host(case: &Case) -> HostRegistration {
    case.on_host(Path::new(FOLDER)).unwrap()
}

/// `path` in quotes, as the settings have it.
fn quoted(path: &Path) -> String {
    format!("\"{}\"", path.display().to_string().replace('\\', r"\\"))
}

// HostRuntimeTests.testGiteaRegistrationScript
#[test]
fn a_single_runner_has_the_name_of_its_instance() {
    let registration = on_host(&Case::default());
    assert_eq!(registration.agent, "gitea-runner");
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
    assert_eq!(
        (runner.config.name.as_str(), &runner.config.content),
        ("config.yaml", &config)
    );
    assert_eq!(
        runner.register,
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
    assert_eq!(runner.run, ["-c", "config.yaml", "daemon"]);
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
        .map(|runner| (runner.folder.as_str(), runner.register[8].as_str()))
        .collect();
    assert_eq!(names, [("gitea-1", "--name"), ("gitea-2", "--name")]);
    let names: Vec<_> = registration.runners.iter().map(|runner| &runner.register[9]).collect();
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
    assert!(runner.token == file);
    assert_eq!(runner.register[5], case.url);
    let has_token = |text: &String| text.contains(&case.token);
    assert!(!runner.register.iter().chain(&runner.run).any(has_token) && !has_token(&runner.config.content));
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
        assert_eq!(on_host(&case).runners[0].register[11], expected);
    }
}

#[test]
fn a_forge_without_host_runners_is_refused() {
    for &forge in ForgeId::ALL {
        let case = Case {
            forge,
            ..Case::default()
        };
        let guest = RegistrationGuest::Host;
        let is_ported = matches!(forge, ForgeId::Gitea | ForgeId::Forgejo);
        let expected = (!is_ported).then_some(BootstrapError::NotPorted { forge, guest });
        assert_eq!(case.on_host(Path::new(FOLDER)).err(), expected, "{forge:?}");
    }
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
