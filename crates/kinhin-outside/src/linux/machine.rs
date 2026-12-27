//! The files of this machine, as the sandbox needs to know them.

use std::fs::{self, File};

use crate::bubblewrap::{Entry, HostFiles};
use crate::elf;

/// The files of this machine.
#[derive(Clone, Copy, Debug)]
pub struct SystemFiles;

impl HostFiles for SystemFiles {
    fn entry(&self, path: &str) -> Entry {
        match fs::symlink_metadata(path) {
            Ok(info) if info.is_dir() => Entry::Directory,
            Ok(info) if info.is_file() => Entry::File,
            // Neither, and nothing: only a link says something.
            _ => {
                let target = fs::read_link(path)
                    .ok()
                    .and_then(|target| target.into_os_string().into_string().ok());
                target.map_or(Entry::Missing, Entry::Link)
            }
        }
    }

    fn real_file(&self, path: &str) -> Option<String> {
        let real = fs::canonicalize(path).ok().filter(|real| real.is_file());
        real.and_then(|real| real.into_os_string().into_string().ok())
    }

    fn interpreter(&self, path: &str) -> Option<String> {
        File::open(path)
            .ok()
            .and_then(|mut program| elf::interpreter(&mut program))
    }
}
