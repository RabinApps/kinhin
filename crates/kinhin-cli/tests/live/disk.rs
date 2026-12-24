//! A small disk that a scenario fills to its last byte.

use std::fs::{self, File};
use std::io::{ErrorKind, Write};
use std::path::{Path, PathBuf};

use crate::docker::run;

/// An own file system in memory. It says that it is large, so that kinhin starts runners there.
pub struct SmallDisk {
    folder: PathBuf,
}

impl SmallDisk {
    /// `None` when this user cannot make one.
    pub fn mount(folder: &Path) -> Option<Self> {
        let is_root = run("id", &["-u"]).unwrap().trim() == "0";
        if !is_root || !cfg!(target_os = "linux") {
            return None;
        }
        fs::create_dir_all(folder).unwrap();
        let path = folder.to_str().unwrap();
        run("mount", &["-t", "tmpfs", "-o", "size=20g", "tmpfs", path]).unwrap();
        Some(Self {
            folder: folder.to_owned(),
        })
    }

    fn resize(&self, size: &str) {
        let option = format!("remount,size={size}");
        run("mount", &["-o", &option, self.folder.to_str().unwrap()]).unwrap();
    }

    fn ballast(&self) -> PathBuf {
        self.folder.join("ballast")
    }

    /// Leaves no byte free.
    pub fn fill(&self) {
        self.resize("1m");
        let mut file = File::create(self.ballast()).unwrap();
        let error = loop {
            if let Err(error) = file.write_all(&[b'x'; 1024]) {
                break error;
            }
        };
        assert_eq!(error.kind(), ErrorKind::StorageFull);
    }

    pub fn make_room(&self) {
        fs::remove_file(self.ballast()).unwrap();
        self.resize("20g");
    }
}

impl Drop for SmallDisk {
    fn drop(&mut self) {
        // Lazy: a daemon that is being killed may still have its log open.
        let _ = run("umount", &["-l", self.folder.to_str().unwrap()]);
    }
}
