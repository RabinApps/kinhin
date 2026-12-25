//! What the page Isolation and the doctor show.

use std::io;

use kinhin_config::SandboxProfile;
use kinhin_domain::HostOs;
use kinhin_features::sandbox::install_command;
use kinhin_testkit::os::Call;

use crate::rig::{Rig, says};

#[tokio::test]
async fn a_sandbox_that_holds_can_be_used() {
    let mut rig = Rig::running([]);
    rig.sandbox.home = "/home/me".into();
    let status = rig.sandbox.status().await;
    assert!(status.is_usable());
    assert_eq!(status.own_user_allowed, Some(true));
    let last = status.checks.last().unwrap();
    assert_eq!((last.name, last.detail.as_str()), ("self-check", "the sandbox holds"));
    assert_eq!(status.install_command, None, "all of it is there");
    let profiles = status.profiles.unwrap();
    let [generic, node] = &profiles[..] else {
        panic!("{profiles:?}")
    };
    assert_eq!(generic.writable, ["<run>/work", "<run>/home", "<run>/tmp"]);
    assert_eq!(
        &generic.unreadable[..8],
        ["/home", "/root", "/media", "/mnt", "/srv", "/tmp", "/var/tmp", "/run"]
    );
    assert!(generic.hosts.is_empty() && !generic.opens_shared_temp);
    assert_eq!(
        (node.profile, &node.hosts[..]),
        (SandboxProfile::Node, &["registry.npmjs.org".to_owned()][..])
    );
    // It was tried in a folder that is gone.
    let left: Vec<_> = std::fs::read_dir(&rig.sandbox.work)
        .unwrap()
        .map(|entry| entry.unwrap().file_name())
        .collect();
    assert_eq!(left, [".outside-marker"]);
}

#[tokio::test]
async fn one_that_does_not_hold_or_cannot_be_tried_cannot() {
    let rig = Rig::new();
    rig.runner.on("--settings", [says(1, "", "it has privileges\n")]);
    let status = rig.sandbox.status().await;
    assert!(!status.is_usable());
    assert_eq!(status.checks.last().unwrap().detail, "self-check: it has privileges");
    assert_eq!(status.install_command, None, "nothing that can be installed helps");
    for call in [Call::Random, Call::CreateDir] {
        let rig = Rig::running([]);
        rig.os.fail(call, 1, io::ErrorKind::PermissionDenied);
        let status = rig.sandbox.status().await;
        assert!(!status.is_usable(), "{call:?}");
    }
    let rig = Rig::running([]);
    rig.missing.lock().unwrap().insert("socat");
    let status = rig.sandbox.status().await;
    assert!(!status.is_usable() && status.checks.iter().all(|check| check.name != "self-check"));
    assert_eq!(status.install_command, Some(install_command(HostOs::Linux)));
}

#[tokio::test]
async fn a_mac_has_xcode_and_asks_an_administrator() {
    let mut rig = Rig::mac([]);
    rig.sandbox.home = "/Users/me".into();
    rig.sandbox.support = "/Users/me/support".into();
    let status = rig.sandbox.status().await;
    assert_eq!(status.checks.last().unwrap().detail, "the sandbox holds");
    assert_eq!(status.own_user_allowed, Some(true));
    std::fs::write(rig.at("own-user"), "no").unwrap();
    assert_eq!(rig.sandbox.status().await.own_user_allowed, Some(false));
    assert_eq!(status.install_command, None);
    rig.missing.lock().unwrap().insert("rg");
    let lacking = rig.sandbox.status().await;
    assert_eq!(lacking.install_command, Some(install_command(HostOs::MacOs)));
    let profiles = status.profiles.unwrap();
    let xcode = profiles.last().unwrap();
    assert_eq!((profiles.len(), xcode.profile), (3, SandboxProfile::Xcode));
    assert!(xcode.opens_shared_temp);
    assert_eq!(xcode.writable.last().unwrap(), "/var/folders/ab/T");
    let folders = [
        "/Users",
        "/Volumes",
        "/private/tmp",
        "/private/var/tmp",
        "/private/var/folders",
    ];
    assert_eq!(xcode.unreadable, folders);
}

#[tokio::test]
async fn a_mac_that_does_not_tell_who_it_is_cannot_be_tried() {
    let rig = Rig::mac_of("", []);
    let status = rig.sandbox.status().await;
    let last = status.checks.last().unwrap();
    assert!(
        !last.is_ok && last.detail.contains("does not tell who runs kinhin"),
        "{}",
        last.detail
    );
}

#[tokio::test]
async fn the_home_is_shown_as_a_tilde() {
    let mut rig = Rig::running([]);
    rig.sandbox.home = "/data/me".into();
    let status = rig.sandbox.status().await;
    assert!(status.profiles.unwrap()[0].unreadable.contains(&"~".to_owned()));
}

#[tokio::test]
async fn windows_has_none() {
    let mut rig = Rig::new();
    rig.sandbox.system = HostOs::Windows;
    let status = rig.sandbox.status().await;
    assert!(!status.is_usable() && status.own_user_allowed.is_none());
    assert_eq!((status.install_command, status.profiles), (None, None));
}
