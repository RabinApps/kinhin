//! Where the short links to the instances are.

use std::fs;
use std::os::unix::fs::{PermissionsExt as _, symlink};
use std::path::Path;

use kinhin_outside::unix::links::{link_directory, mac_link_directory, or_nowhere, own_link_directory};
use rustix::process::geteuid;

fn private(path: &Path) {
    fs::create_dir(path).unwrap();
    fs::set_permissions(path, fs::Permissions::from_mode(0o700)).unwrap();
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
    assert!(crate::logged(&log)[0].starts_with("no runner can stay outside its guest: "));
}

/// `OutsideRunnerLayoutTests`, the part about a Mac.
#[test]
fn on_a_mac_the_link_is_in_the_users_own_folder() {
    let folder = tempfile::tempdir().unwrap();
    let real = folder.path().canonicalize().unwrap();
    let (own, user) = (real.join("own"), geteuid().as_raw());
    private(&own);
    private(&real.join("with space"));
    symlink(&own, real.join("link")).unwrap();
    let find = |name: &str| mac_link_directory(&format!("{}/{name}/\n", folder.path().display()), user);
    assert_eq!(find("own").unwrap(), own.to_str().unwrap());
    // `/var` is a link to `/private/var`.
    assert_eq!(find("link").unwrap(), own.to_str().unwrap());
    for name in ["with space", "missing"] {
        let refused = find(name).unwrap_err().to_string();
        assert!(refused.contains("of this user's alone (0700)"), "{refused}");
    }
    fs::set_permissions(&own, fs::Permissions::from_mode(0o750)).unwrap();
    find("own").unwrap_err();
}

#[test]
fn a_user_has_a_place_for_links_on_this_machine() {
    let folder = tempfile::tempdir().unwrap();
    let own = folder.path().join("own");
    private(&own);
    let own = own.to_str().unwrap();
    let found = own_link_directory(Some(own)).unwrap();
    // A Mac has one for every user.
    assert_eq!(found == own, cfg!(target_os = "linux"));
    assert!(Path::new(&found).is_dir());
}
