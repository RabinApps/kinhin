//! The MSI, with a Windows Installer that a test scripts, on every system.

use std::fs;
use std::io::ErrorKind;

use kinhin_core::update::{Origin, Progress, UpdateError, Updater};
use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_testkit::command::Reply;
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;

use crate::world::{World, newest, update, update_to};

const MSI: &str = "kinhin-app-0.9.3-windows-x64.msi";

async fn world() -> World {
    let world = World::new().await;
    world.publish("0.9.3", &[(MSI, &vec![b'm'; 3_000_000])]).await;
    world
}

#[tokio::test]
async fn windows_installer_gets_the_checked_package() {
    for (exit_code, root) in [(0, None), (3010, Some("D:\\Win")), (1641, None)] {
        let world = world().await;
        world.runner.on("/i", [Reply::fails(exit_code, "")]);
        let updater = Updater {
            system_root: root.map(Into::into),
            ..world.updater(Origin::Msi)
        };
        let release = newest(&updater).await;
        assert!(updater.check(Some(&release)).can_apply);

        let (done, steps) = update(&updater).await;
        done.unwrap();
        assert_eq!(steps.first(), Some(&Progress::Download { fraction: 0.0 }));
        let last = [
            Progress::Download { fraction: 1.0 },
            Progress::Verify,
            Progress::Install,
        ];
        assert_eq!(steps[steps.len() - 3..], last);
        let calls = world.runner.calls();
        let program = &calls[0][0];
        assert!(
            program.starts_with(root.unwrap_or("C:\\Windows")) && program.ends_with("msiexec.exe"),
            "{program}"
        );
        let package = world.root().join("downloads").join("update").join(MSI);
        assert_eq!(
            calls[0][1..],
            ["/i", package.to_str().unwrap(), "/passive", "/norestart"]
        );
        // Nothing stays.
        assert!(!world.root().join("downloads/update").exists());
    }
}

#[tokio::test]
async fn a_refusal_of_windows_installer_says_what_it_means() {
    for (exit_code, why) in [
        (1602, "the installation was cancelled; nothing was changed"),
        (
            1618,
            "Windows is installing something else; try again when that is done",
        ),
        (
            1603,
            "Windows Installer failed (exit 1603); the old version is still there",
        ),
    ] {
        let world = world().await;
        world.runner.on("/i", [Reply::fails(exit_code, "")]);
        let (done, _) = update(&world.updater(Origin::Msi)).await;
        let error = done.unwrap_err();
        assert_eq!(
            (error.to_string().as_str(), error.category()),
            (why, ErrorCategory::Runtime)
        );
    }
    let world = world().await;
    world.runner.on("/i", [Reply::Missing]);
    let (done, _) = update(&world.updater(Origin::Msi)).await;
    assert!(done.unwrap_err().to_string().starts_with("Failed to launch process: "));
}

/// `testAScriptThatDoesNotMatchTheListIsNotRun`
#[tokio::test]
async fn a_package_that_is_not_the_one_of_the_list_is_not_run() {
    let world = World::new().await;
    // The server has another file under the name.
    let other = wiremock::ResponseTemplate::new(200).set_body_string("other");
    world.serve(&format!("/download/v0.9.3/{MSI}"), other).await;
    world.publish("0.9.3", &[(MSI, b"package")]).await;
    let (done, steps) = update(&world.updater(Origin::Msi)).await;
    let error = done.unwrap_err();
    assert_eq!(
        error.to_string(),
        format!("{MSI} does not match its signed checksum; refusing to install it")
    );
    assert_eq!(steps.last(), Some(&Progress::Verify));
    assert!(world.runner.calls().is_empty() && !world.root().join("downloads/update").exists());
}

/// Another user owns the folder where the package would wait, and could replace it.
#[tokio::test]
async fn a_package_waits_in_no_folder_of_another_user() {
    let world = world().await;
    world.os.act_as(501);
    world.os.report_owner(502);
    let (done, _) = update(&world.updater(Origin::Msi)).await;
    let error = done.unwrap_err().to_string();
    assert!(error.contains("belongs to another user (uid 502)"), "{error}");
}

#[tokio::test]
async fn a_package_that_is_not_there_is_a_failure() {
    let world = World::new().await;
    let gone = wiremock::ResponseTemplate::new(404);
    world.serve(&format!("/download/v0.9.3/{MSI}"), gone).await;
    world.publish("0.9.3", &[(MSI, b"package")]).await;
    let (done, steps) = update(&world.updater(Origin::Msi)).await;
    let error = done.unwrap_err().to_string();
    let address = format!("{}/download/v0.9.3/{MSI}", world.server.uri());
    assert!(error.starts_with(&format!("could not download {address}: ")), "{error}");
    assert_eq!(steps, [Progress::Download { fraction: 0.0 }]);
}

#[tokio::test]
async fn a_cancelled_download_leaves_nothing() {
    let world = world().await;
    let updater = world.updater(Origin::Msi);
    let release = newest(&updater).await;
    let cancel = CancellationToken::new();
    cancel.cancel();
    let (done, _) = update_to(&updater, &release, &cancel).await;
    let error = done.unwrap_err();
    assert!(matches!(error, UpdateError::Cancelled), "{error}");
    assert_eq!(error.category(), ErrorCategory::Other);
    assert!(world.runner.calls().is_empty() && !world.root().join("downloads/update").exists());
}

#[tokio::test]
async fn a_second_update_waits_for_no_one() {
    let world = world().await;
    let updater = world.updater(Origin::Msi);
    let release = newest(&updater).await;
    world.os.fail(Call::TryLockExclusive, 1, ErrorKind::WouldBlock);
    let (done, steps) = update_to(&updater, &release, &CancellationToken::new()).await;
    let error = done.unwrap_err();
    assert!(matches!(error, UpdateError::Busy), "{error}");
    assert!(steps.is_empty());

    world.os.fail(Call::TryLockExclusive, 1, ErrorKind::PermissionDenied);
    let (done, _) = update_to(&updater, &release, &CancellationToken::new()).await;
    assert!(matches!(done, Err(UpdateError::Disk(_))));
}

#[tokio::test]
async fn a_disk_that_refuses_stops_the_update() {
    // The folder of the state, the one of the downloads, and the one of this update.
    for nth in 1..=3 {
        let world = world().await;
        let updater = world.updater(Origin::Msi);
        world.os.fail(Call::CreateDir, nth, ErrorKind::StorageFull);
        let (done, steps) = update(&updater).await;
        let error = done.unwrap_err();
        assert!(matches!(error, UpdateError::Disk(_)), "{error}");
        assert!(steps.is_empty());
    }
    let world = world().await;
    world.os.fail(Call::Write, 2, ErrorKind::StorageFull);
    let (done, _) = update(&world.updater(Origin::Msi)).await;
    assert!(matches!(done, Err(UpdateError::Disk(_))));
    world.os.fail(Call::RemoveDirAll, 1, ErrorKind::PermissionDenied);
    assert!(update(&world.updater(Origin::Msi)).await.0.is_err());
    // The lock comes first.
    world.os.fail(Call::Open, 2, ErrorKind::StorageFull);
    assert!(update(&world.updater(Origin::Msi)).await.0.is_err());

    // Something that is no folder is in the way.
    let world = self::world().await;
    fs::write(world.root().join("downloads"), "").unwrap();
    let (done, _) = update(&world.updater(Origin::Msi)).await;
    assert!(done.is_err());
}

/// Someone ends the update between the two steps, such as for a daemon that does not end.
#[tokio::test]
async fn a_package_that_is_not_installed_goes() {
    let world = world().await;
    let updater = world.updater(Origin::Msi);
    let (release, cancel) = (newest(&updater).await, CancellationToken::new());
    let package = updater.download(&release, &cancel, &mut |_| {}).await.unwrap();
    assert!(world.root().join("downloads/update").join(MSI).exists());
    // Another one has to wait.
    let second = updater.download(&release, &cancel, &mut |_| {}).await;
    assert!(second.is_err_and(|error| matches!(error, UpdateError::Busy)));
    cancel.cancel();
    let done = updater.install(package, &cancel, &mut |_| {}).await;
    assert!(done.is_err_and(|error| matches!(error, UpdateError::Cancelled)));
    assert!(!world.root().join("downloads/update").exists() && world.runner.calls().is_empty());
}

/// What an update that was killed left there is not used, and goes.
#[tokio::test]
async fn an_update_begins_anew() {
    let world = world().await;
    let left = world.root().join("downloads/update").join(MSI);
    crate::world::write(&left, "half");
    update(&world.updater(Origin::Msi)).await.0.unwrap();
    assert!(!left.exists());
}
