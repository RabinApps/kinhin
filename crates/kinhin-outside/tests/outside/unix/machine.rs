//! What every sandbox needs of this machine, and the FIFO that hands a secret on.

use std::fs;
use std::os::unix::fs::PermissionsExt as _;
use std::path::Path;
use std::time::Duration;

use kinhin_core::os::SystemOs;
use kinhin_domain::Secret;
use kinhin_outside::request::SHARE_NAMES;
use kinhin_outside::unix::fifo;
use kinhin_outside::unix::links::{remove, renew};
use kinhin_outside::unix::machine::{prepare, prepare_disk};
use kinhin_testkit::os::{Call, FaultyOs};

use super::scratch;
use crate::RUNNER;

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
