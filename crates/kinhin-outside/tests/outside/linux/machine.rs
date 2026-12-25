//! What the sandbox needs of this machine, its link, and the FIFO that hands a secret on.

use std::fs;
use std::os::unix::fs::{PermissionsExt as _, symlink};
use std::os::unix::net::UnixListener;
use std::path::Path;
use std::time::Duration;

use kinhin_core::os::SystemOs;
use kinhin_domain::Secret;
use kinhin_outside::bubblewrap::{Entry, HostFiles as _};
use kinhin_outside::linux::fifo;
use kinhin_outside::linux::links::{link_directory, or_nowhere, own_link_directory, remove, renew};
use kinhin_outside::linux::machine::{SystemFiles, prepare, prepare_disk};
use kinhin_outside::request::SHARE_NAMES;
use kinhin_testkit::os::{Call, FaultyOs};
use rustix::process::geteuid;

use super::scratch;
use crate::RUNNER;

fn private(path: &Path) {
    fs::create_dir(path).unwrap();
    fs::set_permissions(path, fs::Permissions::from_mode(0o700)).unwrap();
}

#[test]
fn the_files_of_this_machine_are_seen_as_they_are() {
    let folder = tempfile::tempdir().unwrap();
    let place = |name: &str| {
        folder
            .path()
            .canonicalize()
            .unwrap()
            .join(name)
            .to_str()
            .unwrap()
            .to_owned()
    };
    fs::write(place("file"), "").unwrap();
    symlink("file", place("link")).unwrap();
    let _socket = UnixListener::bind(place("socket")).unwrap();
    let entries = ["", "file", "link", "socket", "missing"].map(|name| SystemFiles.entry(&place(name)));
    let link = Entry::Link("file".to_owned());
    assert_eq!(
        entries,
        [Entry::Directory, Entry::File, link, Entry::Missing, Entry::Missing]
    );
    assert_eq!(SystemFiles.real_file(&place("link")), Some(place("file")));
    assert_eq!(
        [SystemFiles.real_file(&place("")), SystemFiles.real_file("/missing")],
        [None, None]
    );
    let loader = SystemFiles.interpreter("/bin/sh");
    assert!(
        loader.as_deref().is_some_and(|loader| loader.contains("/ld-")),
        "{loader:?}"
    );
    assert_eq!(SystemFiles.interpreter("/missing"), None);
}

/// `OutsideRunnerLayoutTests`, the part about Linux.
#[test]
fn the_link_is_where_nobody_else_can_put_one() {
    let folder = tempfile::tempdir().unwrap();
    let place = |name: &str| folder.path().join(name).to_str().unwrap().to_owned();
    let user = geteuid().as_raw();
    let find = |runtime: Option<&str>| link_directory(runtime, user, &place("run"), &place("tmp"));
    // Not even a temporary folder.
    find(None).unwrap_err();
    fs::create_dir(place("tmp")).unwrap();
    let fallback = place(&format!("tmp/kinhin-{user}"));
    assert_eq!(find(None).unwrap(), fallback);
    assert_eq!(find(Some(&place("missing"))).unwrap(), fallback);

    fs::create_dir(place("run")).unwrap();
    private(Path::new(&place(&format!("run/{user}"))));
    assert_eq!(find(None).unwrap(), place(&format!("run/{user}")));
    private(Path::new(&place("own")));
    assert_eq!(find(Some(&place("own"))).unwrap(), place("own"));
    // Not a link, one with a space, nor one that others may enter.
    private(Path::new(&place("with space")));
    symlink(place("own"), place("link")).unwrap();
    for name in ["link", "with space"] {
        assert_eq!(find(Some(&place(name))).unwrap(), place(&format!("run/{user}")));
    }
    fs::set_permissions(place("own"), fs::Permissions::from_mode(0o750)).unwrap();
    assert_eq!(find(Some(&place("own"))).unwrap(), place(&format!("run/{user}")));
    fs::remove_dir(place(&format!("run/{user}"))).unwrap();
    fs::set_permissions(&fallback, fs::Permissions::from_mode(0o777)).unwrap();
    let refused = find(None).unwrap_err().to_string();
    assert!(
        refused.ends_with("which is not a folder of this user's alone (0700)"),
        "{refused}"
    );
    let (log, _) = crate::log();
    assert_eq!(or_nowhere(Ok("/run/user/1".to_owned()), &log), "/run/user/1");
    assert_eq!(or_nowhere(find(None), &log), "");
    assert!(crate::logged(&log)[0].starts_with("no runner can stay outside its containers: "));
}

#[test]
fn a_user_has_a_place_for_links_on_this_machine() {
    let folder = tempfile::tempdir().unwrap();
    let own = folder.path().join("own");
    private(&own);
    let own = own.to_str().unwrap();
    assert_eq!(own_link_directory(Some(own)).unwrap(), own);
}

#[test]
fn everything_the_sandbox_shows_is_made_new() {
    let (folder, layout) = scratch();
    let cli = folder.path().join("cli");
    fs::write(&cli, "program").unwrap();
    let make = || prepare(&SystemOs, &layout, &cli);
    make().unwrap();
    fs::write(format!("{}/old", layout.control()), "").unwrap();
    make().unwrap();
    assert!(!Path::new(&format!("{}/old", layout.control())).exists());
    assert_eq!(fs::read_link(layout.link()).unwrap(), Path::new(layout.root()));
    for (name, start) in [
        ("relay", "program"),
        ("tart", "#!/bin/bash\n"),
        ("sshpass", "#!/bin/bash\n"),
    ] {
        let shim = format!("{}/shims/{name}", layout.link());
        assert!(fs::read_to_string(&shim).unwrap().starts_with(start));
        assert_eq!(fs::metadata(shim).unwrap().permissions().mode() & 0o777, 0o500);
    }
    remove(&layout);
    assert!(fs::symlink_metadata(layout.link()).is_err());
    // Somebody else's stays.
    fs::write(layout.link(), "").unwrap();
    remove(&layout);
    assert!(Path::new(layout.link()).exists());

    // What cannot be made stops it.
    let faulty = FaultyOs::new();
    faulty.fail(Call::CreateDir, 1, std::io::ErrorKind::PermissionDenied);
    prepare(&faulty, &layout, &cli).unwrap_err();
    fs::remove_file(layout.logback()).unwrap();
    fs::create_dir(layout.logback()).unwrap();
    make().unwrap_err();
    fs::remove_dir(layout.logback()).unwrap();
    fs::remove_dir_all(layout.home()).unwrap();
    fs::write(layout.home(), "").unwrap();
    make().unwrap_err();
    fs::remove_file(layout.home()).unwrap();
    fs::remove_file(layout.link()).unwrap();
    fs::create_dir(layout.link()).unwrap();
    renew(&layout).unwrap_err();
    make().unwrap_err();
}

#[test]
fn a_new_disk_has_the_folders_that_the_sandbox_mounts() {
    let (_folder, layout) = scratch();
    fs::create_dir(layout.volume()).unwrap();
    let faulty = FaultyOs::new();
    faulty.fail(Call::CreateDir, 1, std::io::ErrorKind::PermissionDenied);
    prepare_disk(&faulty, &layout, RUNNER).unwrap_err();
    prepare_disk(&SystemOs, &layout, RUNNER).unwrap();
    let shares = SHARE_NAMES.map(|name| format!("{}/{RUNNER}/{name}", layout.work()));
    for path in shares.iter().chain([&layout.temporary()]) {
        assert_eq!(
            fs::metadata(path).unwrap().permissions().mode() & 0o777,
            0o700,
            "{path}"
        );
    }
}

#[tokio::test]
async fn a_secret_goes_to_one_reader() {
    let folder = tempfile::tempdir().unwrap();
    let path = folder.path().join("fifo").to_str().unwrap().to_owned();
    fs::write(&path, "left over").unwrap();
    fifo::make(&path).unwrap();
    let info = fs::metadata(&path).unwrap();
    assert_eq!(info.permissions().mode() & 0o777, 0o600);
    let reader = tokio::task::spawn_blocking({
        let path = path.clone();
        move || fs::read_to_string(path)
    });
    let secret = Secret::new("secret".to_owned());
    fifo::feed(&path, &secret, Duration::from_secs(30)).await.unwrap();
    assert_eq!(reader.await.unwrap().unwrap(), "secret");
    assert!(!Path::new(&path).exists());
    fifo::make(&path).unwrap();
    fifo::feed(&path, &secret, Duration::from_millis(30)).await.unwrap_err();
    assert!(!Path::new(&path).exists());
    fifo::make("/missing/fifo").unwrap_err();
}
