//! What a step uses of this machine, over the folders of a made-up instance.

use std::fs;
use std::io;
use std::path::Path;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_core::os::SystemOs;
use kinhin_outside::Error;
use kinhin_outside::layout::Layout;
use kinhin_outside::request::Share;
use kinhin_outside::step::StepHost as _;
use kinhin_outside::unix::cage::Disks;
use kinhin_outside::unix::host::{Host, left_on};
use kinhin_outside::unix::shares::Shares;

use super::scratch;
use crate::RUNNER;

struct Left(Option<u64>);

#[async_trait]
impl Disks for Left {
    async fn create(&self, _layout: &Layout, _limit: u64) -> Result<(), Error> {
        Ok(())
    }

    async fn remove(&self, _layout: &Layout) -> Result<(), Error> {
        Ok(())
    }

    fn left(&self, _layout: &Layout) -> io::Result<Option<u64>> {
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
        disks: Arc::new(Left(left)),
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

/// `/dev` is a disk of its own on Linux and on a Mac.
#[test]
fn a_disk_is_told_from_the_folder_where_it_belongs() {
    assert!(left_on("/dev", "/").unwrap().is_some());
    assert_eq!(left_on("/", "/").unwrap(), None);
    assert_eq!(left_on("/no such folder", "/").unwrap(), None);
    left_on("/dev/null/below a file", "/").unwrap_err();
}
