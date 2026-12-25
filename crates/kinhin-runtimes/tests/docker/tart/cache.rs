//! `ToolchainCacheLayersTests` and the mounts of `TartRuntimeTests`

use std::fs;
use std::io::ErrorKind;
use std::path::{Path, PathBuf};

use kinhin_domain::{IsolationMode, RepoRoute, Runtime, RuntimeError, ToolchainsConfig};
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;

use super::lifecycle::script;
use super::{IMAGE, Mac, provision};
use crate::fake::{Answer, failure};
use crate::{id, route};

const KEY: &str = "p0123456789abcdef";

fn cached(mode: IsolationMode) -> RepoRoute {
    RepoRoute {
        cache_mount: true,
        cache_scope: Some(KEY.to_owned()),
        toolchains: Some(ToolchainsConfig {
            specs: Some(vec!["node@22".to_owned()]),
            ..ToolchainsConfig::default()
        }),
        ..route(mode)
    }
}

fn place(mac: &Mac, folder: &str) -> PathBuf {
    mac.settings.state.with_file_name(folder)
}

/// A Mac whose cache has a file that a bake left.
fn filled() -> Mac {
    let mac = Mac::new();
    let folder = place(&mac, "toolchain-cache").join(KEY);
    fs::create_dir_all(&folder).unwrap();
    fs::write(folder.join("node.tgz"), "node").unwrap();
    mac
}

/// What each VM that started got.
fn shares(mac: &Mac) -> Vec<Option<String>> {
    let share = |arguments: &Vec<String>| {
        let at = arguments.iter().position(|argument| argument == "--dir")?;
        Some(arguments[at + 1].clone())
    };
    mac.started().iter().map(|started| share(&started.arguments)).collect()
}

fn shared(folder: &Path) -> String {
    format!("kinhin-cache:{}", folder.display())
}

/// `StorageLocations` for `toolchain_cache_path`: the copies are beside it, where they can share its blocks.
#[tokio::test(start_paused = true)]
async fn the_cache_can_be_on_another_disk() {
    let mut mac = Mac::new();
    let disk = mac.bench.disk.path().join("big");
    let folder = disk.join("cache").join(KEY);
    fs::create_dir_all(&folder).unwrap();
    mac.settings.toolchain_cache = Some(disk.join("cache"));
    provision(&mac.runtime(), "kinhin-a", &cached(IsolationMode::Shared))
        .await
        .unwrap();
    assert_eq!(
        shares(&mac),
        [Some(shared(&disk.join("toolchain-layers").join("kinhin-a")))]
    );
    assert!(!place(&mac, "toolchain-layers").exists());

    // Without its disk nothing is written, also not in the usual place.
    let mut away = Mac::new();
    away.settings.toolchain_cache = Some("/Volumes/kinhin-test-away/cache".into());
    let result = provision(&away.runtime(), "kinhin-a", &cached(IsolationMode::Shared)).await;
    let said = match result {
        Err(error) => error.to_string(),
        Ok(()) => warnings(&away).join(" "),
    };
    assert!(
        said.contains("the volume /Volumes/kinhin-test-away is not mounted"),
        "{said}"
    );
    assert!(!place(&away, "toolchain-cache").exists() && !Path::new("/Volumes/kinhin-test-away").exists());
}

fn warnings(mac: &Mac) -> Vec<String> {
    let lines = mac.bench.log.recent(50).into_iter().map(|line| line.message.clone());
    lines.filter(|line| line.contains("toolchain cache")).collect()
}

#[tokio::test(start_paused = true)]
async fn each_vm_has_a_copy_of_its_own_until_it_is_gone() {
    let mac = filled();
    let runtime = mac.runtime();
    let copies = place(&mac, "toolchain-layers");
    for name in ["kinhin-a", "kinhin-b"] {
        provision(&runtime, name, &cached(IsolationMode::Shared)).await.unwrap();
    }
    let (one, other) = (copies.join("kinhin-a"), copies.join("kinhin-b"));
    assert_eq!(shares(&mac), [Some(shared(&one)), Some(shared(&other))]);
    fs::write(one.join("node.tgz"), "poison").unwrap();
    let read = |folder: PathBuf| fs::read_to_string(folder.join("node.tgz")).unwrap();
    assert_eq!(read(other.clone()), "node");
    assert_eq!(read(place(&mac, "toolchain-cache").join(KEY)), "node");

    // It starts again with what it had.
    runtime.teardown(&id("kinhin-b")).await.unwrap();
    mac.tool().put_container("kinhin-a", false);
    provision(&runtime, "kinhin-a", &cached(IsolationMode::Shared))
        .await
        .unwrap();
    assert_eq!(
        (shares(&mac).pop(), read(one.clone())),
        (Some(Some(shared(&one))), "poison".to_owned())
    );
    runtime.teardown(&id("kinhin-a")).await.unwrap();
    assert!(!one.exists() && !other.exists() && warnings(&mac).is_empty());
}

#[tokio::test(start_paused = true)]
async fn a_disk_that_cannot_clone_copies() {
    let mac = filled();
    mac.tool().always("-c -R", failure("cp: clonefile failed"));
    provision(&mac.runtime(), "kinhin-a", &cached(IsolationMode::Shared))
        .await
        .unwrap();
    assert!(place(&mac, "toolchain-layers").join("kinhin-a/node.tgz").exists());
}

/// Jobs without isolation share a folder. The bakes have another one, so no job can put something into the next image.
#[tokio::test(start_paused = true)]
async fn only_jobs_without_isolation_share_what_they_write() {
    let mac = filled();
    let runtime = mac.runtime();
    provision(&runtime, "kinhin-a", &cached(IsolationMode::Off))
        .await
        .unwrap();
    provision(&runtime, "kinhin-b", &cached(IsolationMode::Strict))
        .await
        .unwrap();
    provision(&runtime, "kinhin-c", &route(IsolationMode::Off))
        .await
        .unwrap();
    let jobs = place(&mac, "toolchain-cache").join(format!("{KEY}-jobs"));
    assert_eq!(shares(&mac), [Some(shared(&jobs)), None, None]);
    assert!(jobs.is_dir() && !place(&mac, "toolchain-layers").exists());
    runtime.sweep_cache_copies(&CancellationToken::new()).await.unwrap();
}

#[tokio::test(start_paused = true)]
async fn a_vm_starts_without_a_cache_that_cannot_be_had() {
    let start = async |mac: &Mac, route: &RepoRoute| {
        provision(&mac.runtime(), "kinhin-a", route).await.unwrap();
        assert_eq!(shares(mac), [None]);
        warnings(mac).pop().unwrap()
    };
    let begin = "starting without the toolchain cache: ";
    for scope in [None, Some(""), Some("../state"), Some(&*"a".repeat(65))] {
        for mode in [IsolationMode::Shared, IsolationMode::Off] {
            let route = RepoRoute {
                cache_scope: scope.map(str::to_owned),
                ..cached(mode)
            };
            let mac = Mac::new();
            assert_eq!(
                start(&mac, &route).await,
                format!("{begin}its image has no toolchain cache")
            );
        }
    }
    let route = cached(IsolationMode::Shared);
    let mac = filled();
    mac.tool().always("-R", failure("cp: No space left on device"));
    let full = "copying the toolchain cache failed: cp: No space left on device";
    assert_eq!(start(&mac, &route).await, format!("{begin}{full}"));

    for folder in ["toolchain-cache", "toolchain-layers"] {
        let mac = Mac::new();
        fs::create_dir_all(mac.settings.state.parent().unwrap()).unwrap();
        fs::write(place(&mac, folder), "a file").unwrap();
        let warning = start(&mac, &route).await;
        assert!(warning.starts_with(&format!("{begin}making the folder")), "{warning}");
    }
    for (call, times) in [(Call::RemoveDirAll, 2), (Call::Rename, 1)] {
        let mac = filled();
        if times == 2 {
            mac.tool().always("-c -R", failure("no"));
        }
        mac.bench.files.fail(call, times, ErrorKind::PermissionDenied);
        let warning = start(&mac, &route).await;
        assert!(
            warning.starts_with(&format!("{begin}the copy of the toolchain cache: ")),
            "{warning}"
        );
    }
}

#[tokio::test(start_paused = true)]
async fn a_copy_that_is_cancelled_is_no_copy() {
    let mac = filled();
    mac.tool().next("-c -R", [Answer::Hangs]);
    let (runtime, cancel) = (mac.runtime(), CancellationToken::new());
    let (vm, route) = (id("kinhin-a"), cached(IsolationMode::Shared));
    let provision = runtime.provision(&vm, &route, &cancel);
    let stop = async {
        tokio::time::sleep(std::time::Duration::from_secs(5)).await;
        cancel.cancel();
    };
    let (_, ()) = tokio::join!(provision, stop);
    assert!(!place(&mac, "toolchain-layers").join("kinhin-a").exists());
    let copies = mac
        .tool()
        .calls()
        .into_iter()
        .filter(|call| call.program.ends_with("cp"));
    assert_eq!(copies.count(), 1);
}

/// Somebody can remove a VM with Tart itself.
#[tokio::test(start_paused = true)]
async fn copies_without_a_vm_go() {
    let mac = filled();
    let (runtime, cancel) = (mac.runtime(), CancellationToken::new());
    provision(&runtime, "kinhin-a", &cached(IsolationMode::Shared))
        .await
        .unwrap();
    let copies = place(&mac, "toolchain-layers");
    for gone in ["kinhin-b", "kinhin-c.partial"] {
        fs::create_dir(copies.join(gone)).unwrap();
    }
    runtime.sweep_cache_copies(&cancel).await.unwrap();
    let left: Vec<_> = fs::read_dir(&copies)
        .unwrap()
        .map(|entry| entry.unwrap().file_name())
        .collect();
    assert_eq!(left, ["kinhin-a"]);

    fs::create_dir(copies.join("kinhin-b")).unwrap();
    mac.bench.files.fail(Call::RemoveDirAll, 1, ErrorKind::PermissionDenied);
    let error = runtime.sweep_cache_copies(&cancel).await.unwrap_err().to_string();
    assert!(error.starts_with("the copy of the toolchain cache: "), "{error}");
    mac.tool().always("list", failure("Error: no"));
    let unknown = runtime.sweep_cache_copies(&cancel).await;
    assert!(unknown.is_err() && copies.join("kinhin-a").exists());
}

#[tokio::test(start_paused = true)]
async fn a_bake_writes_into_the_folder_of_its_image() {
    let mac = Mac::new();
    let runtime = mac.runtime();
    let work = runtime.image_work().unwrap();
    for (name, scope) in [("kinhin-image-1", KEY), ("kinhin-image-2", "..")] {
        let cancel = CancellationToken::new();
        let started: Result<(), RuntimeError> = work.start(IMAGE, &id(name), Some(scope), &cancel).await;
        started.unwrap();
    }
    let folder = place(&mac, "toolchain-cache").join(KEY);
    assert_eq!(shares(&mac), [Some(shared(&folder)), None]);
    assert!(folder.is_dir());
    assert_eq!(warnings(&mac).len(), 1);
}

#[tokio::test]
async fn the_script_of_a_vm_with_a_cache_points_the_tools_at_it() {
    let has_cache = async |route: &RepoRoute| script(route, 1).await.contains("My Shared Files/kinhin-cache");
    assert!(has_cache(&cached(IsolationMode::Shared)).await && has_cache(&cached(IsolationMode::Off)).await);
    assert!(!has_cache(&cached(IsolationMode::Strict)).await && !has_cache(&route(IsolationMode::Shared)).await);
}
