//! Finding tools: `Paths.findExecutable` in Swift. The order is trusted directories, `PATH`, installer locations.
#![cfg(test)]

use std::env::consts::EXE_SUFFIX;
use std::fs;
use std::path::{Path, PathBuf};

use kinhin_core::executable::{find, installer_directories};
use kinhin_core::os::{Os, SystemOs};
use tempfile::{tempdir, tempdir_in};

fn tool(directory: &Path, name: &str) -> PathBuf {
    let path = directory.join(format!("{name}{EXE_SUFFIX}"));
    fs::write(&path, "#!/bin/sh\n").unwrap();
    SystemOs.set_mode(&path, 0o755).unwrap();
    path
}

#[test]
fn a_configured_path_decides_alone() {
    let root = tempdir().unwrap();
    let elsewhere = tool(root.path(), "kinhin-tool");
    let configured = tool(root.path(), "my-tool");
    let extra = [root.path().to_path_buf()];
    let search = |configured: &Path| find(&SystemOs, "kinhin-tool", Some(configured), None, &extra);

    assert_eq!(search(&configured), Some(configured));
    assert_eq!(search(&root.path().join("missing")), None, "no silent search elsewhere");
    assert_eq!(search(Path::new("")), Some(elsewhere), "empty means not configured");
}

#[test]
fn installer_locations_come_last() {
    let extra = tempdir().unwrap();
    let on_path = tempdir().unwrap();
    let extra_only = tool(extra.path(), "kinhin-extra-tool");
    tool(extra.path(), "kinhin-dup-tool");
    let preferred = tool(on_path.path(), "kinhin-dup-tool");
    let directories = [extra.path().to_path_buf()];
    let path = on_path.path().as_os_str();

    assert_eq!(
        find(&SystemOs, "kinhin-extra-tool", None, Some(path), &directories),
        Some(extra_only)
    );
    assert_eq!(
        find(&SystemOs, "kinhin-dup-tool", None, Some(path), &directories),
        Some(preferred)
    );
}

/// The target folder is not one for temporary files, so this one looks as if somebody had installed it.
#[test]
fn a_test_finds_no_runtime_that_is_installed() {
    let installed = tempdir_in(env!("CARGO_TARGET_TMPDIR")).unwrap();
    tool(installed.path(), "docker");
    let other = tool(installed.path(), "kinhin-tool");
    let directories = [installed.path().to_path_buf()];
    let search = |name: &str| find(&SystemOs, name, None, None, &directories);
    assert_eq!(search("docker"), None);
    assert_eq!(search("kinhin-tool"), Some(other));
}

#[test]
fn only_docker_has_an_installer_location() {
    let home = Path::new("/Users/someone");
    assert_eq!(
        installer_directories("docker", home),
        [Path::new("/Users/someone/.docker/bin")]
    );
    assert!(installer_directories("tart", home).is_empty());
    assert!(installer_directories("container", home).is_empty());
}

#[cfg(unix)]
mod on_unix {
    use std::env::join_paths;

    use kinhin_core::executable::TRUSTED_DIRECTORIES;

    use super::*;

    #[test]
    fn a_file_that_is_not_executable_does_not_count() {
        let root = tempdir().unwrap();
        fs::write(root.path().join("kinhin-plain-file"), "").unwrap();
        let extra = [root.path().to_path_buf()];

        assert_eq!(find(&SystemOs, "kinhin-plain-file", None, None, &extra), None);
    }

    #[test]
    fn trusted_directories_win_over_path() {
        let root = tempdir().unwrap();
        tool(root.path(), "sh");
        let only = tool(root.path(), "kinhin-only-tool");
        let path = join_paths([root.path(), Path::new("/usr/bin")]).unwrap();

        let found = find(&SystemOs, "sh", None, Some(&path), &[]).unwrap();

        assert!(
            TRUSTED_DIRECTORIES.contains(&found.parent().unwrap().to_str().unwrap()),
            "{found:?}"
        );
        assert_eq!(find(&SystemOs, "kinhin-only-tool", None, Some(&path), &[]), Some(only));
    }

    /// Swift puts a slash before a relative entry and skips an empty one, which a shell reads as the current directory.
    #[test]
    fn a_relative_path_entry_counts_from_the_root_and_an_empty_one_is_skipped() {
        let root = tempdir().unwrap();
        let expected = tool(root.path(), "kinhin-relative-tool");
        let relative = format!("::{}", root.path().strip_prefix("/").unwrap().display());

        assert_eq!(
            find(&SystemOs, "kinhin-relative-tool", None, Some(relative.as_ref()), &[]),
            Some(expected)
        );
    }
}
