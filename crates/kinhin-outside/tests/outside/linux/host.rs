//! What a step uses of this machine, over the folders of a made-up instance.

use std::fs;
use std::io;
use std::path::Path;
use std::sync::Arc;

use kinhin_core::os::SystemOs;
use kinhin_outside::linux::host::Host;
use kinhin_outside::linux::shares::Shares;
use kinhin_outside::linux::volume::Mounts;
use kinhin_outside::request::Share;
use kinhin_outside::step::StepHost as _;

use super::scratch;
use crate::RUNNER;

struct Left(Option<u64>);

impl Mounts for Left {
    fn table(&self) -> io::Result<String> {
        Ok(String::new())
    }

    fn left(&self, _volume: &str, _root: &str) -> io::Result<Option<u64>> {
        self.0.map(Some).ok_or(io::ErrorKind::NotConnected.into())
    }
}

#[tokio::test]
async fn the_folders_and_the_disk_of_an_instance() {
    let (_folder, layout) = scratch();
    let shares = Shares::new(layout.clone(), RUNNER);
    let build = format!("{}/build", shares.runner_work());
    fs::create_dir_all(format!("{build}/left over")).unwrap();
    let host = |left| Host {
        layout: layout.clone(),
        shares: shares.clone(),
        mounts: Arc::new(Left(left)),
        os: Arc::new(SystemOs),
    };
    let fit = host(Some(7));
    let share = Share {
        name: "build".to_owned(),
        path: format!("{}/{RUNNER}/build", layout.linked_work()),
    };
    let folders = fit.share(&[share]).await.unwrap();
    assert_eq!(folders[0].path, build);
    fit.take_back().await.unwrap();
    fit.discard().await.unwrap();
    assert!(!Path::new(&format!("{build}/left over")).exists());
    let look = fit.look().await.unwrap();
    assert!(look.free > 0 && look.left == Some(7));
    host(None).look().await.unwrap_err();
}
