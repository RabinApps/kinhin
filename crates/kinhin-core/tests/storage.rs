//! `StoragePreflightTests`.

use std::fs;
use std::io::ErrorKind;
use std::path::Path;

use kinhin_core::os::{Os as _, SystemOs, Volume};
use kinhin_core::storage::{StoragePlace, examine_storage, require_storage};
use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_testkit::os::{Call, FaultyOs};

/// A machine whose paths are all on the volume at `mount_point`.
fn on(mount_point: &str, ignores_ownership: bool) -> FaultyOs {
    let os = FaultyOs::new();
    os.report_volume(Volume {
        mount_point: mount_point.into(),
        ignores_ownership,
    });
    os
}

fn problem(os: &FaultyOs, place: StoragePlace, path: &str) -> String {
    let found = require_storage(os, place, Path::new(path));
    found.map_or_else(|problem| problem.to_string(), |()| String::new())
}

#[test]
fn a_folder_that_is_there_or_can_be_made_is_ready() {
    let disk = tempfile::tempdir().unwrap();
    let os = FaultyOs::new();
    for path in [disk.path().to_owned(), disk.path().join("new/tart")] {
        let state = examine_storage(&os, StoragePlace::TartHome, &path);
        assert_eq!(state.problem, None, "{}", path.display());
        assert!(state.mount_point.unwrap().is_dir());
    }
    let new = disk.path().join("new");
    assert!(!new.exists());
    assert_eq!(SystemOs.volume(&new).unwrap_err().kind(), ErrorKind::NotFound);
}

#[test]
fn a_disk_that_is_away_is_never_written_to() {
    // Also with a folder of its name on the start disk, which is what the report of the start disk stands for.
    let away = on("/", false);
    assert_eq!(
        problem(&away, StoragePlace::ToolchainCache, "/Volumes/My Disk/cache"),
        "toolchain_cache_path (toolchain cache, /Volumes/My Disk/cache) is not ready: the volume /Volumes/My Disk is not \
         mounted — mount /Volumes/My Disk (diskutil mount 'My Disk'), then retry; kinhin will not use the internal disk \
         instead"
    );
    let text = problem(&away, StoragePlace::RegistryCache, "/volumes/it's/cache");
    assert!(text.contains(r"(diskutil mount 'it'\''s')"), "{text}");
    assert!(text.starts_with("registry_cache_path (Docker Hub cache, "), "{text}");
    // Another disk is not this one, although its name begins alike.
    let other = on("/Volumes/Storage2", false);
    assert!(problem(&other, StoragePlace::TartHome, "/Volumes/Storage/tart").contains("is not mounted"));
}

#[test]
fn a_disk_that_is_there_is_found_in_any_case() {
    for (mount_point, path) in [
        ("/Volumes/Storage", "/Volumes/storage/tart"),
        ("/Volumes/Storage/inner", "/Volumes/Storage/inner/tart"),
        ("/", "/Users/me/tart"),
        ("/", "/Volumes"),
    ] {
        assert_eq!(
            problem(&on(mount_point, false), StoragePlace::TartHome, path),
            "",
            "{path}"
        );
    }
}

#[test]
fn a_disk_without_owners_is_refused() {
    let os = on("/Volumes/Storage", true);
    let start = "ownership is disabled on /Volumes/Storage — run `sudo diskutil enableOwnership /Volumes/Storage`";
    let tart = problem(&os, StoragePlace::TartHome, "/Volumes/Storage/tart");
    assert!(tart.ends_with(start), "{tart}");
    let container = problem(&os, StoragePlace::ContainerAppRoot, "/Volumes/Storage/container");
    assert!(
        container.contains(start) && container.contains("recopy any container files"),
        "{container}"
    );
}

#[test]
fn a_file_in_the_way_is_named() {
    let disk = tempfile::tempdir().unwrap();
    let file = disk.path().join("file");
    fs::write(&file, "").unwrap();
    let os = FaultyOs::new();
    let found = require_storage(&os, StoragePlace::TartHome, &file).unwrap_err();
    assert_eq!(
        found.problem,
        format!("{} exists but is not a directory", file.display())
    );
    assert_eq!(found.fix, "point tart_home at a directory");
    assert_eq!(found.category(), ErrorCategory::Runtime);
    let below = file.join("a").join("b");
    let found = require_storage(&os, StoragePlace::ContainerAppRoot, &below).unwrap_err();
    let (file, below) = (file.display(), below.display());
    assert_eq!(found.problem, format!("{file} is a file, so {below} cannot be created"));
    assert_eq!(
        found.fix,
        format!("move {file} aside, or point container_app_root somewhere else")
    );
}

#[test]
fn a_volume_that_cannot_be_read_is_not_trusted() {
    for (path, fix) in [
        ("/Volumes/S/tart", "check that /Volumes/S is mounted (diskutil list)"),
        ("/", "check that the path exists"),
    ] {
        let os = FaultyOs::new();
        os.fail(Call::Volume, 1, ErrorKind::PermissionDenied);
        let state = examine_storage(&os, StoragePlace::TartHome, Path::new(path));
        let found = state.problem.unwrap();
        assert_eq!((found.fix.as_str(), state.mount_point), (fix, None));
        assert_eq!(found.problem, format!("the volume holding {path} could not be read"));
    }
}
