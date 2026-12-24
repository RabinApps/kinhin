//! Where the files are, and preparing the directories: `Paths` in Swift.
#![cfg(test)]

use std::fs;
use std::io::ErrorKind;
use std::path::Path;

use kinhin_core::os::SystemOs;
use kinhin_core::paths::{Migration, Paths, Platform, Prepared, Surroundings, prepare_support_directories};
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::tempdir;

fn surroundings() -> Surroundings {
    Surroundings {
        home: "/home/me".into(),
        working_directory: "/work".into(),
        ..Surroundings::default()
    }
}

/// Paths under `root`, as on macOS: the support directory is `Library/Application Support/Kinhin`.
fn paths_in(root: &Path) -> Paths {
    Paths::new(
        Platform::MacOs,
        &Surroundings {
            home: root.to_path_buf(),
            ..Surroundings::default()
        },
    )
}

fn warnings(prepared: &Prepared) -> Vec<String> {
    prepared.warnings.iter().map(ToString::to_string).collect()
}

// MARK: conventions

#[test]
fn each_system_has_its_own_convention() {
    let mac = Paths::new(Platform::MacOs, &surroundings());
    assert_eq!(mac.support(), Path::new("/home/me/Library/Application Support/Kinhin"));
    assert_eq!(
        mac.legacy_support(),
        Some(Path::new("/home/me/Library/Application Support/Orchard"))
    );

    let linux = Paths::new(Platform::Linux, &surroundings());
    assert_eq!(linux.support(), Path::new("/home/me/.local/share/Kinhin"));
    assert_eq!(linux.legacy_support(), Some(Path::new("/home/me/.local/share/Orchard")));

    let windows = Paths::new(Platform::Windows, &surroundings());
    assert_eq!(windows.support(), Path::new("/home/me/AppData/Local/Kinhin"));
    assert_eq!(windows.legacy_support(), None);
}

#[test]
fn the_system_can_move_the_data_directory() {
    let moved = Surroundings {
        xdg_data_home: Some("/data".into()),
        local_app_data: Some("/profile/Local".into()),
        ..surroundings()
    };
    assert_eq!(Paths::new(Platform::Linux, &moved).support(), Path::new("/data/Kinhin"));
    assert_eq!(
        Paths::new(Platform::Windows, &moved).support(),
        Path::new("/profile/Local/Kinhin")
    );
    assert_eq!(
        Paths::new(Platform::MacOs, &moved).support(),
        Path::new("/home/me/Library/Application Support/Kinhin")
    );
}

#[test]
fn an_empty_or_relative_xdg_directory_is_ignored() {
    for value in ["", "data"] {
        let odd = Surroundings {
            xdg_data_home: Some(value.into()),
            ..surroundings()
        };
        assert_eq!(
            Paths::new(Platform::Linux, &odd).support(),
            Path::new("/home/me/.local/share/Kinhin")
        );
    }
}

#[test]
fn the_override_moves_everything_except_where_an_old_build_was() {
    for (value, expected) in [
        ("/tmp/k", "/tmp/k"),
        ("k", "/work/k"),
        ("", "/home/me/.local/share/Kinhin"),
    ] {
        let paths = Paths::new(
            Platform::Linux,
            &Surroundings {
                support_directory: Some(value.into()),
                ..surroundings()
            },
        );
        assert_eq!(paths.support(), Path::new(expected), "{value:?}");
        assert_eq!(paths.legacy_support(), Some(Path::new("/home/me/.local/share/Orchard")));
    }
}

#[test]
fn the_files_are_inside_the_support_directory() {
    let paths = Paths::new(
        Platform::CURRENT,
        &Surroundings {
            support_directory: Some("/s".into()),
            ..surroundings()
        },
    );
    let all = [
        paths.config(),
        paths.config_backup(),
        paths.logs(),
        paths.state(),
        paths.default_toolchain_cache(),
    ];
    assert_eq!(
        all,
        ["config.yaml", "config.yaml.bak", "logs", "state", "toolchain-cache"].map(|n| Path::new("/s").join(n))
    );
}

// MARK: preparing

#[test]
fn a_first_start_creates_the_directories() {
    let root = tempdir().unwrap();
    let paths = paths_in(root.path());

    let prepared = prepare_support_directories(&SystemOs, &paths);

    assert!(matches!(prepared.migration, Migration::NotNeeded));
    assert_eq!(warnings(&prepared), [""; 0]);
    assert!(paths.logs().is_dir() && paths.state().is_dir());
    assert!(
        !paths.default_toolchain_cache().exists(),
        "the config decides where that one is"
    );
}

#[test]
fn the_directory_of_an_old_build_is_moved_with_its_content() {
    let root = tempdir().unwrap();
    let base = paths_in(root.path());
    let legacy = base.legacy_support().unwrap();
    fs::create_dir_all(legacy).unwrap();
    fs::write(legacy.join("config.yaml"), "repos: []").unwrap();
    // A support directory whose parent does not exist yet.
    let target = root.path().join("new/place/Kinhin");
    let paths = Paths::new(
        Platform::MacOs,
        &Surroundings {
            home: root.path().to_path_buf(),
            support_directory: Some(target.clone().into()),
            ..Surroundings::default()
        },
    );

    let prepared = prepare_support_directories(&SystemOs, &paths);

    assert!(matches!(prepared.migration, Migration::Moved));
    assert_eq!(warnings(&prepared), [""; 0]);
    assert_eq!(fs::read_to_string(target.join("config.yaml")).unwrap(), "repos: []");
    assert!(!legacy.exists());
}

#[test]
fn an_old_directory_next_to_a_new_one_stays() {
    let root = tempdir().unwrap();
    let paths = paths_in(root.path());
    let legacy = paths.legacy_support().unwrap();
    fs::create_dir_all(legacy).unwrap();
    fs::create_dir_all(paths.support()).unwrap();

    let prepared = prepare_support_directories(&SystemOs, &paths);

    assert!(matches!(prepared.migration, Migration::NotNeeded));
    assert!(legacy.is_dir());
}

#[test]
fn windows_never_moves_a_folder_called_orchard() {
    let root = tempdir().unwrap();
    let orchard = root.path().join("AppData/Local/Orchard");
    fs::create_dir_all(&orchard).unwrap();
    let paths = Paths::new(
        Platform::Windows,
        &Surroundings {
            home: root.path().to_path_buf(),
            ..Surroundings::default()
        },
    );

    let prepared = prepare_support_directories(&SystemOs, &paths);

    assert!(matches!(prepared.migration, Migration::NotNeeded));
    assert!(orchard.is_dir() && paths.state().is_dir());
}

#[test]
fn a_failed_move_leaves_the_old_directory_and_the_start_goes_on() {
    for (call, missing_parent) in [(Call::Rename, false), (Call::CreateDir, true)] {
        let root = tempdir().unwrap();
        let legacy = paths_in(root.path()).legacy_support().unwrap().to_path_buf();
        fs::create_dir_all(&legacy).unwrap();
        fs::write(legacy.join("config.yaml"), "old").unwrap();
        let target = root.path().join(if missing_parent { "new/Kinhin" } else { "Kinhin" });
        let paths = Paths::new(
            Platform::MacOs,
            &Surroundings {
                home: root.path().to_path_buf(),
                support_directory: Some(target.into()),
                ..Surroundings::default()
            },
        );
        let os = FaultyOs::new();
        os.fail(call, 1, ErrorKind::PermissionDenied);

        let prepared = prepare_support_directories(&os, &paths);

        let Migration::Failed(error) = &prepared.migration else {
            panic!("{prepared:?}")
        };
        assert_eq!(error.to_string(), "permission denied");
        assert_eq!(fs::read_to_string(legacy.join("config.yaml")).unwrap(), "old");
        assert_eq!(warnings(&prepared), [""; 0]);
        assert!(paths.state().is_dir());
    }
}

#[test]
fn a_directory_that_cannot_be_used_is_reported_and_the_others_are_made() {
    let root = tempdir().unwrap();
    let paths = paths_in(root.path());
    fs::create_dir_all(paths.support()).unwrap();
    fs::write(paths.logs(), "not a directory").unwrap();

    let prepared = prepare_support_directories(&SystemOs, &paths);

    let [warning] = prepared.warnings.as_slice() else {
        panic!("{prepared:?}")
    };
    assert_eq!(warning.what, format!("securing {}", paths.logs().display()));
    assert_eq!(fs::read_to_string(paths.logs()).unwrap(), "not a directory");
    assert!(paths.state().is_dir());
}

/// The first three changes of mode are the directories, the fourth is the configuration.
#[test]
fn a_mode_that_cannot_be_set_is_reported_by_name() {
    for (nth, expected) in [
        (2, "securing"),
        (4, "restricting config.yaml failed: permission denied"),
    ] {
        let root = tempdir().unwrap();
        let paths = paths_in(root.path());
        fs::create_dir_all(paths.support()).unwrap();
        fs::write(paths.config(), "secret").unwrap();
        let os = FaultyOs::new();
        os.fail(Call::SetMode, nth, ErrorKind::PermissionDenied);

        let warnings = warnings(&prepare_support_directories(&os, &paths));

        assert_eq!(warnings.len(), 1);
        assert!(warnings[0].starts_with(expected), "{warnings:?}");
        assert!(warnings[0].ends_with("failed: permission denied"), "{warnings:?}");
        assert_eq!(os.count(Call::SetMode), 4, "the rest is still done");
    }
}

#[test]
fn logs_that_cannot_be_listed_do_not_stop_the_start() {
    let root = tempdir().unwrap();
    let paths = paths_in(root.path());
    let os = FaultyOs::new();
    os.fail(Call::ReadDir, 1, ErrorKind::PermissionDenied);

    assert_eq!(warnings(&prepare_support_directories(&os, &paths)), [""; 0]);
}

#[test]
fn only_the_configuration_and_the_logs_are_closed() {
    let root = tempdir().unwrap();
    let paths = paths_in(root.path());
    fs::create_dir_all(paths.logs()).unwrap();
    let log = paths.logs().join("kinhin.log.1");
    for file in [&paths.config(), &log, &paths.logs().join("other.txt")] {
        fs::write(file, "x").unwrap();
    }
    let os = FaultyOs::new();

    prepare_support_directories(&os, &paths);

    let calls = os.calls();
    let closed = calls.iter().filter(|recorded| recorded.call == Call::SetMode);
    let closed: Vec<&Path> = closed.filter_map(|recorded| recorded.path.as_deref()).collect();
    let (logs, state, config) = (paths.logs(), paths.state(), paths.config());
    assert_eq!(closed, [paths.support(), &logs, &state, &config, &log]);
}

#[cfg(unix)]
#[test]
fn what_an_old_build_left_open_is_closed() {
    use std::path::PathBuf;

    use kinhin_core::os::Os;

    let root = tempdir().unwrap();
    let paths = paths_in(root.path());
    let directories = [paths.support().to_path_buf(), paths.logs(), paths.state()];
    let private: Vec<PathBuf> = vec![
        paths.config(),
        paths.config_backup(),
        paths.logs().join("kinhin.log"),
        paths.logs().join("kinhin.log.1"),
    ];
    let other = paths.logs().join("other.txt");
    for directory in &directories {
        fs::create_dir_all(directory).unwrap();
        SystemOs.set_mode(directory, 0o777).unwrap();
    }
    for file in private.iter().chain([&other]) {
        fs::write(file, "x").unwrap();
        SystemOs.set_mode(file, 0o644).unwrap();
    }
    let mode = |path: &PathBuf| SystemOs.metadata(path).unwrap().mode;

    assert_eq!(warnings(&prepare_support_directories(&SystemOs, &paths)), [""; 0]);

    assert_eq!(directories.iter().map(mode).collect::<Vec<_>>(), [0o700; 3]);
    assert_eq!(private.iter().map(mode).collect::<Vec<_>>(), [0o600; 4]);
    assert_eq!(mode(&other), 0o644);
}

#[cfg(unix)]
#[test]
fn a_support_directory_behind_a_link_is_used_and_closed() {
    use kinhin_core::os::Os;

    let root = tempdir().unwrap();
    let real = root.path().join("elsewhere");
    fs::create_dir(&real).unwrap();
    SystemOs.set_mode(&real, 0o755).unwrap();
    let link = root.path().join("Kinhin");
    std::os::unix::fs::symlink(&real, &link).unwrap();
    let paths = Paths::new(
        Platform::Linux,
        &Surroundings {
            support_directory: Some(link.clone().into()),
            ..surroundings()
        },
    );

    assert_eq!(warnings(&prepare_support_directories(&SystemOs, &paths)), [""; 0]);

    assert_eq!(SystemOs.metadata(&real).unwrap().mode, 0o700);
    assert!(link.is_symlink() && real.join("state").is_dir());
}
