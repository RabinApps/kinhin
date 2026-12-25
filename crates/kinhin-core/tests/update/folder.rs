//! The folder of an unpacked archive is replaced in one step.

use std::fs;
use std::io::ErrorKind;
use std::os::unix::fs::{PermissionsExt, symlink};
use std::path::Path;
use std::sync::Arc;

use flate2::Compression;
use flate2::write::GzEncoder;
use kinhin_core::command::{Reach, SystemRunner};
use kinhin_core::update::{Origin, Progress, UpdateError, Updater};
use kinhin_testkit::command::Reply;
use kinhin_testkit::os::{Call, FaultyOs};
use tokio_util::sync::CancellationToken;

use crate::world::{World, newest, update, update_to, write};

const ARCHIVE: &str = "kinhin-app-0.9.3-linux-x86_64.tar.gz";

/// An archive with a program that says it is `version`.
fn archive(version: &str) -> Vec<u8> {
    let mut builder = tar::Builder::new(GzEncoder::new(Vec::new(), Compression::fast()));
    let program = format!("#!/bin/sh\necho 'kinhin {version}'\n");
    for (name, mode, content) in [
        ("kinhin/kinhin", 0o755, program.as_str()),
        ("kinhin/install-method", 0o644, "tar\n"),
        ("kinhin/lib/libapp.so", 0o644, "new"),
        ("kinhin/new-part", 0o644, "new"),
    ] {
        let mut header = tar::Header::new_gnu();
        header.set_mode(mode);
        header.set_size(content.len().try_into().unwrap());
        builder.append_data(&mut header, name, content.as_bytes()).unwrap();
    }
    builder.into_inner().unwrap().finish().unwrap()
}

/// A user who unpacked version 0.9.2, and a release with this archive.
async fn world(archive: &[u8]) -> World {
    let world = World::new().await;
    install_old(&world, archive).await;
    world
}

async fn install_old(world: &World, archive: &[u8]) {
    world.publish("0.9.3", &[(ARCHIVE, archive)]).await;
    for (name, content) in [
        ("kinhin", "old"),
        ("install-method", "tar\n"),
        ("lib/libapp.so", "old"),
        ("LICENSE", ""),
    ] {
        write(&world.home().join(name), content);
    }
    for folder in [world.root(), world.home()] {
        fs::set_permissions(folder, fs::Permissions::from_mode(0o755)).unwrap();
    }
    world.runner.on("--version", [Reply::says("kinhin 0.9.3\n")]);
}

fn text(file: &Path) -> String {
    fs::read_to_string(file).unwrap()
}

/// Whether version 0.9.2 is there as before, and nothing else.
fn is_untouched(world: &World) -> bool {
    let mut names: Vec<_> = fs::read_dir(world.root())
        .unwrap()
        .map(|entry| entry.unwrap().file_name().into_string().unwrap())
        .filter(|name| name != "state")
        .collect();
    names.sort();
    names == ["kinhin"] && text(&world.home().join("lib/libapp.so")) == "old"
}

/// With the real system: the new program runs.
#[tokio::test]
async fn the_new_version_takes_the_place_of_the_old_one() {
    let world = world(&archive("0.9.3")).await;
    let updater = Updater {
        runner: Arc::new(SystemRunner::new(Reach::Process)),
        ..world.updater(Origin::Tar)
    };
    let release = newest(&updater).await;
    let check = updater.check(Some(&release));
    assert_eq!((check.can_apply, check.source, check.command), (true, "managed", None));
    // A daemon that runs keeps the file that it has open.
    let mut running = fs::File::open(world.home().join("kinhin")).unwrap();

    let (done, steps) = update(&updater).await;
    done.unwrap();
    assert_eq!(steps[steps.len() - 2..], [Progress::Verify, Progress::Install]);
    assert!(text(&world.home().join("kinhin")).contains("kinhin 0.9.3"));
    assert_eq!(text(&world.home().join("lib/libapp.so")), "new");
    assert_eq!(std::io::read_to_string(&mut running).unwrap(), "old");
    let mode = fs::metadata(world.home()).unwrap().permissions().mode() & 0o7777;
    assert_eq!(mode, 0o755);
    // The old version is kept, once.
    let previous = world.root().join("kinhin.previous");
    assert_eq!(text(&previous.join("kinhin")), "old");
    assert!(!world.root().join(".kinhin.update").exists());
    update(&updater).await.0.unwrap();
    assert!(text(&previous.join("kinhin")).contains("0.9.3"));
}

#[tokio::test]
async fn a_program_that_does_not_run_here_replaces_nothing() {
    let package = archive("0.9.3");
    for (reply, why) in [
        (
            Reply::fails(127, "libfoo.so: not found\n"),
            "the new program does not say that it is 'kinhin 0.9.3' (exit 127): libfoo.so: not found; refusing to \
             install it",
        ),
        (
            Reply::says("kinhin 0.9.1\n"),
            "the new program does not say that it is 'kinhin 0.9.3' (exit 0): kinhin 0.9.1; refusing to install it",
        ),
    ] {
        let mut world = world(&package).await;
        world.runner = Arc::default();
        world.runner.on("--version", [reply]);
        let (done, _) = update(&world.updater(Origin::Tar)).await;
        assert_eq!(done.unwrap_err().to_string(), why);
        assert!(is_untouched(&world));
    }
    // While it is asked, the user has enough of it.
    let mut world = world(&package).await;
    world.runner = Arc::default();
    world.runner.on("--version", [Reply::Hangs]);
    let updater = world.updater(Origin::Tar);
    let release = newest(&updater).await;
    let cancel = CancellationToken::new();
    let (done, ()) = tokio::join!(update_to(&updater, &release, &cancel), async {
        while world.runner.calls().is_empty() {
            tokio::task::yield_now().await;
        }
        cancel.cancel();
    });
    assert!(matches!(done.0, Err(UpdateError::Cancelled)));
    assert!(is_untouched(&world));
}

#[tokio::test]
async fn an_archive_that_is_not_the_one_of_the_list_is_not_unpacked() {
    let world = World::new().await;
    let other = wiremock::ResponseTemplate::new(200).set_body_bytes(archive("0.9.1"));
    world.serve(&format!("/download/v0.9.3/{ARCHIVE}"), other).await;
    let package = archive("0.9.3");
    install_old(&world, &package).await;
    let (done, _) = update(&world.updater(Origin::Tar)).await;
    assert!(matches!(done, Err(UpdateError::WrongDigest(_))));
    assert!(is_untouched(&world) && world.runner.calls().is_empty());
}

#[tokio::test]
async fn what_is_no_archive_or_cannot_be_written_replaces_nothing() {
    let damaged = world(b"no archive").await;
    assert!(update(&damaged.updater(Origin::Tar)).await.0.is_err());
    assert!(is_untouched(&damaged));

    let package = archive("0.9.3");
    for (call, nth) in [
        // The folder for this update and the one for what is unpacked. The first is that of the state.
        (Call::CreateDir, 2),
        (Call::CreateDir, 3),
        (Call::SetFileMode, 1),
        (Call::Sync, 1),
        (Call::SetMode, 1),
        (Call::ReadDir, 1),
        (Call::ReadDir, 2),
        // The one before is for what an earlier update left there.
        (Call::RemoveDirAll, 2),
    ] {
        let world = world(&package).await;
        world.os.fail(call, nth, ErrorKind::StorageFull);
        let (done, _) = update(&world.updater(Origin::Tar)).await;
        let error = done.unwrap_err();
        assert!(matches!(error, UpdateError::Disk(_)), "{call:?} {nth}: {error}");
        assert!(is_untouched(&world), "{call:?} {nth}");
    }
}

/// The folder goes between the last look and the step itself.
#[tokio::test]
async fn a_step_that_fails_changes_nothing() {
    let world = world(&archive("0.9.3")).await;
    let (home, away) = (world.home(), world.root().join("away"));
    let moved = away.clone();
    world
        .os
        .before(Call::RemoveDirAll, 2, move || fs::rename(home, moved).unwrap());
    let (done, _) = update(&world.updater(Origin::Tar)).await;
    assert!(matches!(done, Err(UpdateError::Disk(_))));
    assert_eq!(text(&away.join("kinhin")), "old");
}

#[tokio::test]
async fn files_of_the_user_are_never_moved_away() {
    let package = archive("0.9.3");
    let world = world(&package).await;
    // A part that is new in this version is not a stranger.
    write(&world.home().join("new-part"), "");
    let mine = world.home().join("notes.txt");
    write(&mine, "mine");
    let (done, _) = update(&world.updater(Origin::Tar)).await;
    let why = format!(
        "{} is not part of kinhin; move it somewhere else and try again. Nothing was changed",
        mine.display()
    );
    assert_eq!(done.unwrap_err().to_string(), why);
    assert!(is_untouched(&world) && mine.exists());
    fs::remove_file(mine).unwrap();

    let previous = world.root().join("kinhin.previous");
    write(&previous.join("notes.txt"), "mine");
    let updater = world.updater(Origin::Tar);
    let release = newest(&updater).await;
    let refused = updater.can_install(&release).unwrap_err();
    assert!(
        refused.to_string().starts_with(&previous.display().to_string()),
        "{refused}"
    );
    assert!(!updater.check(Some(&release)).can_apply);
}

/// Another user could put a program there before it runs, or in the place of this one.
#[tokio::test]
async fn a_folder_that_others_can_change_is_refused() {
    let world = world(&archive("0.9.3")).await;
    let updater = world.updater(Origin::Tar);
    let release = newest(&updater).await;
    let set = |folder: &Path, mode: u32| fs::set_permissions(folder, fs::Permissions::from_mode(mode)).unwrap();
    let (home, root) = (world.home(), world.root());
    for (folder, mode, is_fine) in [
        (&home, 0o757, false),
        (&root, 0o757, false),
        // Nobody can rename there what is not theirs.
        (&root, 0o1777, true),
        (&home, 0o1777, false),
    ] {
        set(folder, mode);
        let refused = updater.can_install(&release).err().map(|error| error.to_string());
        let why = format!(
            "{} can be changed by other users, so kinhin does not install anything there",
            folder.display()
        );
        assert_eq!(refused, (!is_fine).then_some(why));
        set(folder, 0o755);
    }
}

/// Which user and group it is, as the machine reports it.
#[tokio::test]
async fn the_owner_of_the_folder_decides() {
    let world = world(&archive("0.9.3")).await;
    let release = newest(&world.updater(Origin::Tar)).await;
    let group = {
        use std::os::unix::fs::MetadataExt;
        fs::metadata(world.home()).unwrap().gid()
    };
    let is_fine = |user: u32, owner: u32, mode: u32| {
        fs::set_permissions(world.home(), fs::Permissions::from_mode(mode)).unwrap();
        let os = Arc::new(FaultyOs::new());
        os.act_as(user);
        os.report_owner(owner);
        let updater = Updater {
            os,
            ..world.updater(Origin::Tar)
        };
        updater.can_install(&release).is_ok()
    };
    let someone = group + 1;
    assert!(is_fine(someone, someone, 0o755));
    assert!(!is_fine(someone, someone, 0o775), "a group that others can be in");
    assert!(is_fine(group, group, 0o775), "a group of the user's own");
    assert!(!is_fine(someone, someone + 1, 0o755));
    // Root must not run what an ordinary user can replace.
    assert!(!is_fine(0, someone, 0o755));
}

#[tokio::test]
async fn a_folder_that_this_user_cannot_change_is_refused() {
    let world = world(&archive("0.9.3")).await;
    let updater = world.updater(Origin::Tar);
    let release = newest(&updater).await;
    // Root can write anywhere, so for root it has to be a system that nobody can write to.
    let system = if cfg!(target_os = "linux") {
        "/proc/self"
    } else {
        "/usr/bin"
    };
    let read_only = Updater {
        program: Path::new(system).join("kinhin"),
        ..world.updater(Origin::Tar)
    };
    let refused = read_only.can_install(&release).unwrap_err();
    assert!(!matches!(refused, UpdateError::Disk(_)), "{refused}");
    let nowhere = Updater {
        program: world.root().join("gone/kinhin"),
        ..world.updater(Origin::Tar)
    };
    assert!(matches!(nowhere.can_install(&release), Err(UpdateError::Disk(_))));
    world.os.fail(Call::Metadata, 2, ErrorKind::PermissionDenied);
    assert!(matches!(updater.can_install(&release), Err(UpdateError::Disk(_))));
}

/// An update that was killed left a folder there, or someone a link.
#[tokio::test]
async fn what_is_left_of_an_update_goes() {
    let world = world(&archive("0.9.3")).await;
    let elsewhere = world.root().join("elsewhere");
    write(&elsewhere.join("mine"), "");
    symlink(&elsewhere, world.root().join(".kinhin.update")).unwrap();
    update(&world.updater(Origin::Tar)).await.0.unwrap();
    assert!(elsewhere.join("mine").exists());
    assert_eq!(text(&world.home().join("lib/libapp.so")), "new");
}
