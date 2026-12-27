//! `BakedImageStoreTests` in Swift. The records are made by bakes and checks, as nothing else makes them.

use std::fs;
use std::io;
use std::path::Path;
use std::sync::Arc;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use kinhin_core::clock::Clock;
use kinhin_domain::ToolchainsConfig;
use kinhin_images::{BakedImages, BaseImage, DockerBake};
use kinhin_testkit::command::Reply;
use kinhin_testkit::os::Call;
use tokio_util::sync::CancellationToken;

use crate::{Bench, bake, gitea};

async fn make(bench: &Bench, reference: &str, digest: Option<&str>) {
    let base = BaseImage {
        reference: reference.to_owned(),
        digest: digest.map(str::to_owned),
    };
    let order = DockerBake { base, ..bake() };
    bench
        .images
        .prepare(&order, &gitea(), &CancellationToken::new())
        .await
        .unwrap();
}

async fn digests(bench: &Bench) -> Vec<String> {
    bench.baked.of("docker:ci").await.unwrap().digests
}

#[tokio::test]
async fn the_last_three_versions_are_kept_each_once() {
    let bench = Bench::new();
    for digest in ["sha256:aa", "sha256:bb", "sha256:cc", "sha256:dd", "sha256:dd"] {
        make(&bench, "ubuntu:24.04", Some(digest)).await;
    }
    assert_eq!(digests(&bench).await, ["sha256:dd", "sha256:cc", "sha256:bb"]);
    make(&bench, "debian:13", Some("sha256:ee")).await;
    assert_eq!(digests(&bench).await, ["sha256:ee"]);
    make(&bench, "debian:13", None).await;
    assert!(digests(&bench).await.is_empty());
}

/// The sample that a Swift test writes and reads as well.
#[tokio::test]
async fn the_sample_of_swift_is_read() {
    let bench = Bench::new();
    let folder = bench.disk.path().join("state");
    fs::create_dir(&folder).unwrap();
    let sample = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/Fixtures/state/baked-images.json");
    fs::copy(sample, folder.join("baked-images.json")).unwrap();
    let image = bench.baked.of("xcode").await.unwrap();
    assert_eq!(image.source, "ghcr.io/acme/xcode:latest");
    assert_eq!(image.digests, ["sha256:aa"]);
    assert_eq!(image.toolchains.unwrap(), ["node@22"]);
}

#[tokio::test]
async fn the_file_is_the_one_swift_reads_and_writes() {
    let bench = Bench::new();
    let folder = bench.disk.path().join("state");
    fs::create_dir(&folder).unwrap();
    let file = folder.join("baked-images.json");
    let swift =
        r#"[{"image":"xcode","source":"ghcr.io/a/b:latest","digests":["sha256:aa"],"bakedAt":"2026-12-11T14:40:00Z"}]"#;
    fs::write(&file, swift).unwrap();
    let order = DockerBake {
        toolchains: Some(ToolchainsConfig::default()),
        ..bake()
    };
    bench
        .images
        .prepare(&order, &gitea(), &CancellationToken::new())
        .await
        .unwrap();
    let written = fs::read_to_string(&file).unwrap();
    let kept = swift.trim_end_matches(']');
    let added = r#",{"image":"docker:ci","source":"ubuntu:24.04","digests":[],"bakedAt":""#;
    assert!(written.starts_with(&format!("{kept}{added}")), "{written}");
    assert!(written.ends_with(r#"Z","toolchains":[]}]"#), "{written}");
}

#[tokio::test]
async fn a_file_that_cannot_be_read_is_moved_aside() {
    let bench = Bench::new();
    let folder = bench.disk.path().join("state");
    fs::create_dir(&folder).unwrap();
    fs::write(folder.join("baked-images.json"), "not json").unwrap();
    assert!(bench.baked.all().await.is_empty());
    assert_eq!(fs::read_dir(&folder).unwrap().count(), 1);
    assert!(!folder.join("baked-images.json").exists());
    assert_eq!(bench.logged().len(), 1);

    fs::write(folder.join("baked-images.json"), "not json").unwrap();
    bench.files.fail(Call::Rename, 1, io::ErrorKind::PermissionDenied);
    assert!(bench.baked.all().await.is_empty());
    assert_eq!(bench.logged().len(), 3);
}

#[tokio::test]
async fn a_record_that_cannot_be_written_does_not_fail_a_bake() {
    let bench = Bench::new();
    fs::write(bench.disk.path().join("state"), "a file").unwrap();
    bench.docker.on("run", [Reply::says("")]);
    make(&bench, "ubuntu:24.04", None).await;
    let last = bench.logged().pop().unwrap();
    assert!(
        last.starts_with("persisting 1 baked image record(s) failed: "),
        "{last}"
    );
}

/// A clock in the year 11000.
pub struct WrongClock;

impl Clock for WrongClock {
    fn wall(&self) -> SystemTime {
        UNIX_EPOCH + Duration::from_mins(4_750_000_000)
    }

    fn awake(&self) -> Duration {
        Duration::ZERO
    }

    fn elapsed(&self) -> Duration {
        self.awake()
    }
}

#[tokio::test]
async fn a_date_that_no_record_can_hold_is_not_written() {
    assert_eq!(WrongClock.elapsed(), Duration::ZERO);
    let mut bench = Bench::new();
    let state = bench.disk.path().join("state");
    let baked = BakedImages::new(&state, bench.files.clone(), Arc::new(WrongClock), bench.log.clone());
    bench.record_in(baked);
    make(&bench, "ubuntu:24.04", None).await;
    assert!(bench.baked.all().await.is_empty());
    assert!(!state.exists());
}
