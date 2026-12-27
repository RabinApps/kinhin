//! What a Mac does its own way, with made-up programs of macOS: these run on every Unix.

mod cage;
#[cfg(not(target_os = "linux"))]
mod processes;
mod volume;

use std::fs;

use kinhin_outside::mac::installed;
use kinhin_outside::prerequisite::MacRunner;

#[test]
fn the_runner_is_a_jar_and_a_bundle_with_java() {
    let folder = tempfile::tempdir().unwrap();
    let look = || installed(folder.path());
    let put = |name: &str| {
        let path = folder.path().join(name);
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(path, "").unwrap();
    };
    assert_eq!(look(), MacRunner::Missing);
    // Not where a Linux host has it.
    put("jdk/bin/java");
    put("bin/runner.jar");
    assert_eq!(look(), MacRunner::WithoutJdk);
    put("jdk/Contents/Home/bin/java");
    assert_eq!(look(), MacRunner::Ready);
}
