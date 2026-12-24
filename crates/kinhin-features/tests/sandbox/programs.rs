//! The programs that the sandbox needs. `SandboxRequirementsTests` and `SandboxLinuxTests`.

use std::fs;

use kinhin_domain::{HostArch, HostOs};
use kinhin_features::sandbox::{HELPER_NAME, MINIMUM_NODE, SRT_VERSION, install_command};
use kinhin_testkit::command::{FakeRunner, Reply};

use crate::rig::{Rig, attempt};

#[tokio::test]
async fn everything_is_there_with_its_version() {
    let rig = Rig::new();
    let (checks, tools) = rig.sandbox.requirements().await;
    let found: Vec<_> = checks
        .iter()
        .map(|check| (check.name, check.is_ok, check.detail.as_str()))
        .collect();
    assert_eq!(
        found,
        [
            ("node", true, "24.1.0"),
            ("ripgrep", true, "24.1.0"),
            ("srt", true, SRT_VERSION),
            ("bubblewrap", true, "24.1.0"),
            ("socat", true, "1.8.0.0"),
            ("seccomp", true, "installed"),
        ]
    );
    assert_eq!(checks[0].minimum, Some(MINIMUM_NODE));
    assert!(checks[1..].iter().all(|check| check.minimum.is_none()));
    assert_eq!(
        tools.unwrap().linux.unwrap().bubblewrap,
        rig.at("programs").join("bwrap")
    );
}

#[tokio::test]
async fn each_missing_program_is_named_and_nothing_runs() {
    for (program, name) in [
        ("node", "node"),
        ("rg", "ripgrep"),
        ("srt", "srt"),
        ("bwrap", "bubblewrap"),
        ("socat", "socat"),
    ] {
        let rig = Rig::new();
        rig.missing.lock().unwrap().insert(program);
        let why = rig.refusal(attempt("true")).await;
        assert!(
            why.contains(&format!("nothing was run: {name}: not installed. Install it with:")),
            "{why}"
        );
        assert!(!why.contains("sandbox-exec"), "{why}");
    }
    assert!(install_command(HostOs::Linux).contains("bubblewrap socat ripgrep"));
    for os in [HostOs::Linux, HostOs::MacOs] {
        assert!(install_command(os).ends_with(&format!("@anthropic-ai/sandbox-runtime@{SRT_VERSION}")));
    }
}

#[tokio::test]
async fn a_node_that_is_too_old_or_says_nothing_is_refused() {
    for (answer, expected) in [
        (Reply::says("v22.11.0\n"), "node: 22.11.0 is older than 22.12"),
        (Reply::says("v9.99\n"), "node: 9.99 is older than 22.12"),
        (Reply::says("what?\n"), "node: unreadable version"),
        (Reply::says("v24\n"), "node: unreadable version"),
        (Reply::says("v24.x\n"), "node: unreadable version"),
        (Reply::says("v2x.1\n"), "node: unreadable version"),
        (Reply::fails(3, ""), "node ended with 3"),
        (Reply::Missing, "node: Failed to launch process"),
    ] {
        let rig = Rig::with(FakeRunner::new());
        rig.runner.on("--version", [answer, Reply::says("14.1")]);
        rig.runner.on("-V", [Reply::says("1.8")]);
        let why = rig.refusal(attempt("true")).await;
        assert!(why.contains(expected), "{why}");
        assert!(!why.contains("ripgrep: "), "{why}");
    }
    // The oldest one that works.
    let rig = Rig::with(FakeRunner::new());
    rig.runner.on("--version", [Reply::says("v22.12.0\n")]);
    rig.runner.on("-V", [Reply::says("1.8")]);
    assert!(rig.sandbox.requirements().await.1.is_some());
}

#[tokio::test]
async fn only_the_version_of_srt_that_was_tried_is_used() {
    let unknown = "srt: cannot tell the version of ";
    for (manifest, expected) in [
        (
            Some(r#"{"version": "0.0.90"}"#),
            "srt: 0.0.90 is installed, kinhin needs 0.0.83",
        ),
        (Some(r#"{"version": 3}"#), unknown),
        (Some("{}"), unknown),
        (Some("no json"), unknown),
        (None, unknown),
    ] {
        let rig = Rig::new();
        let file = rig.at("npm/lib/srt/package.json");
        match manifest {
            Some(text) => fs::write(file, text).unwrap(),
            None => fs::remove_file(file).unwrap(),
        }
        let why = rig.refusal(attempt("true")).await;
        assert!(why.contains(expected), "{why}");
    }
}

/// `srt` would run the task and only warn.
#[tokio::test]
async fn a_missing_filter_is_refused() {
    for (arch, folder) in [(HostArch::X86_64, "x64"), (HostArch::Arm64, "arm64")] {
        let mut rig = Rig::new();
        rig.sandbox.arch = arch;
        assert!(rig.sandbox.requirements().await.1.is_some());
        fs::remove_dir_all(rig.at("npm/lib/srt/vendor/seccomp").join(folder)).unwrap();
        let why = rig.refusal(attempt("true")).await;
        assert!(
            why.contains("seccomp: ") && why.contains("is missing or not executable"),
            "{why}"
        );
    }
}

#[tokio::test]
async fn root_is_refused() {
    for rig in [Rig::new(), Rig::mac([])] {
        rig.os.act_as(0);
        let why = rig.refusal(attempt("true")).await;
        assert!(why.contains("user: kinhin runs as root here"), "{why}");
    }
}

#[tokio::test]
async fn a_system_that_forbids_namespaces_is_named() {
    let rig = Rig::with(FakeRunner::new());
    rig.runner
        .on("--unshare-user", [Reply::fails(1, "Operation not permitted")]);
    rig.runner.on("--version", [Reply::says("24.1.0")]);
    rig.runner.on("-V", [Reply::says("1.8")]);
    let why = rig.refusal(attempt("true")).await;
    assert!(why.contains("bubblewrap: ") && why.contains("AppArmor"), "{why}");
}

#[tokio::test]
async fn a_mac_and_windows_say_what_they_do_not_have() {
    let mut rig = Rig::mac([]);
    // It is there, and a Mac does not use it.
    assert_eq!(rig.sandbox.requirements().await.1.unwrap().linux, None);
    *rig.helper.is_missing.lock().unwrap() = true;
    let (checks, tools) = rig.sandbox.requirements().await;
    let names: Vec<_> = checks.iter().map(|check| (check.name, check.is_ok)).collect();
    let programs = [
        ("node", true),
        ("ripgrep", true),
        ("srt", true),
        ("sandbox-exec", true),
        (HELPER_NAME, false),
        ("environment", true),
    ];
    assert_eq!((names, tools), (programs.to_vec(), None));
    rig.missing.lock().unwrap().insert("sandbox-exec");
    assert_eq!(rig.sandbox.requirements().await.0[3].detail, "not on this Mac");
    rig.sandbox.system = HostOs::Windows;
    let (checks, tools) = rig.sandbox.requirements().await;
    assert_eq!((checks.len(), checks[0].is_ok, tools), (1, false, None));
}
