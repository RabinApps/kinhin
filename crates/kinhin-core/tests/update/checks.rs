//! What is the newest release, who vouches for it, and who can install it.

use kinhin_core::command::CommandError;
use kinhin_core::os::SystemOs;
use kinhin_core::update::{Check, Origin, ReleaseSource, UpdateError, Updater};
use kinhin_domain::{CategorizedError, ErrorCategory, HostArch};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;
use wiremock::ResponseTemplate;

use crate::world::{World, newest, update, write};

const DEB: &str = "kinhin_0.9.3_amd64.deb";

async fn refusal(updater: &Updater) -> UpdateError {
    updater.newer().await.unwrap_err()
}

/// Windows Installer cannot be cancelled, so there no update shows this.
#[test]
fn a_cancelled_command_cancels_the_update() {
    let error = UpdateError::from(CommandError::Cancelled);
    assert!(matches!(error, UpdateError::Cancelled), "{error}");
}

#[test]
fn the_word_beside_the_program_says_who_installed_it() {
    let folder = tempfile::tempdir().unwrap();
    let program = folder.path().join("kinhin");
    let detect = |program: &str| Origin::detect(&SystemOs, program.as_ref());
    let here = |word: &str| {
        write(&folder.path().join("install-method"), word);
        Origin::detect(&SystemOs, &program)
    };
    assert_eq!(Origin::detect(&SystemOs, &program), Origin::Unmanaged);
    let long = "deb ".repeat(100);
    for (word, origin, source) in [
        ("deb\n", Origin::Deb, "deb"),
        ("rpm\n", Origin::Rpm, "rpm"),
        ("tar\n", Origin::Tar, "managed"),
        ("msi\r\n", Origin::Msi, "msi"),
        ("app", Origin::App, "app"),
        ("snap\n", Origin::Unmanaged, "unmanaged"),
        ("", Origin::Unmanaged, "unmanaged"),
        (&long, Origin::Unmanaged, "unmanaged"),
    ] {
        assert_eq!((here(word), origin.source()), (origin, source), "{word}");
    }
    let formula = detect("/opt/homebrew/Cellar/kinhin-cli/0.9.2/bin/kinhin");
    assert_eq!((formula, formula.source()), (Origin::Formula, "formula"));
    assert_eq!(detect("/Nowhere/kinhin.app/Contents/Resources/bin/kinhin"), Origin::App);
}

#[tokio::test]
async fn only_a_newer_release_counts() {
    let world = World::new().await;
    world.publish("0.9.3", &[(DEB, b"")]).await;
    for (current, latest) in [
        ("0.9.2", Some("0.9.3")),
        ("0.9.3-beta-4", Some("0.9.3")),
        ("0.9.3", None),
        // There is no way back.
        ("0.10.0-beta-1", None),
    ] {
        let updater = Updater {
            current: current.to_owned(),
            ..world.updater(Origin::Unmanaged)
        };
        let newer = updater.newer().await.unwrap();
        let expected = Check {
            current: current.to_owned(),
            latest: latest.map(str::to_owned),
            available: latest.is_some(),
            source: "unmanaged",
            can_apply: false,
            command: None,
        };
        assert_eq!(updater.check(newer.as_ref()), expected);
    }
    let updater = Updater {
        current: "dev".to_owned(),
        ..world.updater(Origin::Unmanaged)
    };
    let error = refusal(&updater).await;
    assert_eq!(error.category(), ErrorCategory::Runtime);
    assert!(error.to_string().starts_with("'dev' is not a version"), "{error}");
}

#[tokio::test]
async fn whoever_installed_it_has_to_update_it() {
    let world = World::new().await;
    let files = [DEB, "kinhin-0.9.3.aarch64.rpm"].map(|name| (name, &b"x"[..]));
    world.publish("0.9.3", &files).await;
    let page = format!("{}/tag/v0.9.3", world.server.uri());
    let program = world.home().join("kinhin");
    let unmanaged = format!(
        "nothing says how the kinhin at {} was installed, so nothing was changed; the new version is at {page}",
        program.display()
    );
    for (origin, arch, command, why) in [
        (
            Origin::Deb,
            HostArch::X86_64,
            Some("sudo apt install ./kinhin_0.9.3_amd64.deb"),
            "a package manager installed this kinhin; run: sudo apt install ./kinhin_0.9.3_amd64.deb",
        ),
        (
            Origin::Rpm,
            HostArch::Arm64,
            Some("sudo dnf install ./kinhin-0.9.3.aarch64.rpm"),
            "a package manager installed this kinhin; run: sudo dnf install ./kinhin-0.9.3.aarch64.rpm",
        ),
        (
            Origin::Formula,
            HostArch::Arm64,
            Some("brew upgrade kinhin-cli"),
            "a package manager installed this kinhin; run: brew upgrade kinhin-cli",
        ),
        (
            Origin::Deb,
            HostArch::Arm64,
            None,
            "the release has no kinhin_0.9.3_arm64.deb",
        ),
        (
            Origin::Tar,
            HostArch::Arm64,
            None,
            "the release has no kinhin-app-0.9.3-linux-aarch64.tar.gz",
        ),
        (Origin::Unmanaged, HostArch::X86_64, None, unmanaged.as_str()),
    ] {
        let updater = Updater {
            arch,
            ..world.updater(origin)
        };
        let release = newest(&updater).await;
        let check = updater.check(Some(&release));
        assert_eq!((check.command.as_deref(), check.can_apply), (command, false));
        let refused = updater.can_install(&release).unwrap_err();
        assert_eq!(
            (refused.to_string().as_str(), refused.category()),
            (why, ErrorCategory::Other)
        );
        let (done, steps) = update(&updater).await;
        assert_eq!((done.unwrap_err().to_string().as_str(), steps.len()), (why, 0));
    }
    assert!(world.runner.calls().is_empty() && !world.root().join("state").exists());
}

/// Nobody packs one for it, whatever the word in the file and the list say.
#[cfg(windows)]
#[tokio::test]
async fn windows_has_no_archive() {
    let world = World::new().await;
    world
        .publish("0.9.3", &[("kinhin-app-0.9.3-linux-x86_64.tar.gz", b"x")])
        .await;
    let updater = world.updater(Origin::Tar);
    let refused = updater.can_install(&newest(&updater).await).unwrap_err();
    assert!(matches!(refused, UpdateError::NotOffered(_)), "{refused}");
}

/// The app for macOS brings its own updater.
#[tokio::test]
async fn the_app_updates_itself() {
    let world = World::new().await;
    let updater = world.updater(Origin::App);
    assert!(updater.newer().await.unwrap().is_none());
    assert!(world.server.received_requests().await.unwrap().is_empty());
    let check = updater.check(None);
    assert_eq!((check.source, check.available, check.can_apply), ("app", false, false));

    world.publish("0.9.3", &[(DEB, b"")]).await;
    let release = newest(&world.updater(Origin::Deb)).await;
    let refused = updater.can_install(&release).unwrap_err();
    assert!(refused.to_string().contains("which updates itself"), "{refused}");
}

/// `testAnUnstampedBuildRefuses` and `testAChangedFileListIsRefused`
#[tokio::test]
async fn a_release_that_nobody_vouches_for_is_refused() {
    let world = World::new().await;
    let unstamped = Updater {
        source: ReleaseSource::new(&world.server.uri(), ""),
        ..world.updater(Origin::Deb)
    };
    let error = refusal(&unstamped).await;
    assert!(error.to_string().starts_with("this build has no update key"), "{error}");
    assert!(world.server.received_requests().await.unwrap().is_empty());

    let other = World::new().await;
    world.publish("0.9.3", &[(DEB, b"")]).await;
    let forged = Updater {
        source: world.source(),
        ..other.updater(Origin::Deb)
    };
    assert!(forged.newer().await.is_ok());
    let forged = Updater {
        source: ReleaseSource::new(&world.server.uri(), "bm8ga2V5"),
        ..other.updater(Origin::Deb)
    };
    let error = refusal(&forged).await;
    assert!(matches!(error, UpdateError::BadSignature), "{error}");
    assert_eq!(error.category(), ErrorCategory::Runtime);
}

#[tokio::test]
async fn a_server_that_does_not_give_the_list_is_a_failure() {
    let world = World::new().await;
    let updater = world.updater(Origin::Deb);
    let address = format!("{}/latest/download/checksums.txt", world.server.uri());
    let missing = refusal(&updater).await.to_string();
    assert!(
        missing.starts_with(&format!("could not download {address}: ")) && missing.contains("404"),
        "{missing}"
    );

    // The list is there, and its signature is not.
    let list = ResponseTemplate::new(200).set_body_string("list");
    world.serve("/latest/download/checksums.txt", list).await;
    let unsigned = refusal(&updater).await.to_string();
    assert!(unsigned.contains("checksums.txt.sig: "), "{unsigned}");

    let world = World::new().await;
    let large = ResponseTemplate::new(200).set_body_bytes(vec![b' '; (1 << 20) + 1]);
    world.serve("/latest/download/checksums.txt", large).await;
    let large = refusal(&world.updater(Origin::Deb)).await.to_string();
    assert!(large.ends_with("it is unexpectedly large"), "{large}");
}

#[tokio::test]
async fn a_list_comes_from_the_project_alone() {
    let world = World::new().await;
    let elsewhere = ResponseTemplate::new(302).insert_header("location", "https://localhost/checksums.txt");
    world.serve("/latest/download/checksums.txt", elsewhere).await;
    let moved = refusal(&world.updater(Origin::Deb)).await.to_string();
    assert!(
        moved.contains("it was sent on to another server than the project's"),
        "{moved}"
    );

    // A redirect to the same server is followed.
    let world = World::new().await;
    let there = format!("{}/there", world.server.uri());
    let on = ResponseTemplate::new(302).insert_header("location", there);
    world.serve("/latest/download/checksums.txt", on).await;
    let there = ResponseTemplate::new(200).set_body_string("list");
    world.serve("/there", there).await;
    let unsigned = refusal(&world.updater(Origin::Deb)).await.to_string();
    assert!(unsigned.contains("checksums.txt.sig: "), "{unsigned}");

    for (base, why) in [("http://example.invalid", "only https is allowed"), ("no address", "")] {
        let updater = Updater {
            source: ReleaseSource::new(base, "key"),
            ..world.updater(Origin::Deb)
        };
        let refused = refusal(&updater).await.to_string();
        assert!(refused.ends_with(why) && refused.contains(base), "{refused}");
    }
}

/// The connection ends in the middle of the list.
#[tokio::test]
async fn half_a_list_is_none() {
    let world = World::new().await;
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let base = format!("http://{}", listener.local_addr().unwrap());
    let updater = Updater {
        source: ReleaseSource::new(&base, "key"),
        ..world.updater(Origin::Deb)
    };
    let (refused, ()) = tokio::join!(refusal(&updater), async {
        let (mut connection, _) = listener.accept().await.unwrap();
        let mut request = [0; 4096];
        assert!(connection.read(&mut request).await.unwrap() > 0);
        let half = b"HTTP/1.1 200 OK\r\ncontent-length: 100\r\n\r\nhalf";
        connection.write_all(half).await.unwrap();
        connection.shutdown().await.unwrap();
    });
    let refused = refused.to_string();
    assert!(refused.starts_with(&format!("could not download {base}")), "{refused}");
}
