//! What a step uses of this machine, over the folders of a made-up instance.

use std::fs;
use std::io;
use std::path::Path;
use std::sync::Arc;

use kinhin_core::os::SystemOs;
use kinhin_outside::bubblewrap::Tools;
use kinhin_outside::linux::host::{Host, Place};
use kinhin_outside::linux::shares::Shares;
use kinhin_outside::linux::volume::Mounts;
use kinhin_outside::request::Share;
use kinhin_outside::step::StepHost as _;
use kinhin_testkit::command::{FakeRunner, Reply};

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
    let commands = Arc::new(FakeRunner::new());
    let host = |left, program: &str| Host {
        place: Arc::new(Place {
            layout: layout.clone(),
            program: program.to_owned(),
            runner_folder: RUNNER.to_owned(),
            tools: Tools {
                bubblewrap: "bwrap".to_owned(),
                socat: "/bin/sh".to_owned(),
                cli: "/cli".to_owned(),
            },
        }),
        shares: shares.clone(),
        mounts: Arc::new(Left(left)),
        os: Arc::new(SystemOs),
        commands: commands.clone(),
    };
    let fit = host(Some(7), "/program");
    let share = Share {
        name: "build".to_owned(),
        path: format!("{}/{RUNNER}/build", layout.linked_work()),
    };
    let folders = fit.share(&[share]).await.unwrap();
    assert_eq!(
        (folders[0].path.as_str(), Some(folders[0].inode)),
        (build.as_str(), fit.inode("build").await)
    );
    fit.take_back().await.unwrap();
    fit.discard().await.unwrap();
    assert!(!Path::new(&format!("{build}/left over")).exists());
    let look = fit.look().await.unwrap();
    assert!(look.free > 0 && look.left == Some(7));
    host(None, "/program").look().await.unwrap_err();

    commands.on("bash", [Reply::says(""), Reply::fails(1, "")]);
    fit.sweep().await.unwrap();
    let words = commands.calls().remove(0);
    let ends = [layout.temporary(), shares.runner_work().to_owned()];
    assert!(words[0] == "bwrap" && words.ends_with(&ends), "{words:?}");
    let failed = fit.sweep().await.unwrap_err().to_string();
    assert!(failed.ends_with("cleaning up after a step failed"), "{failed}");
    host(None, "/pro\ngram").sweep().await.unwrap_err();
}
