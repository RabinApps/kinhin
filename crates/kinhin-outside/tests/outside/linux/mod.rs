//! What only Linux does, with this user's own files, processes and sockets. The programs are made up.

mod bytes;
mod command;
mod confine;
mod control;
mod helper;
mod host;
mod machine;
mod processes;
mod running;
mod shares;
mod sockets;
mod volume;

use kinhin_outside::layout::Layout;
use tempfile::TempDir;

/// The files of an instance in a folder that goes with the first value.
fn scratch() -> (TempDir, Layout) {
    let folder = tempfile::tempdir().unwrap();
    let root = folder.path().canonicalize().unwrap().join("kinhin-1-ab");
    std::fs::create_dir(&root).unwrap();
    let links = folder.path().to_str().unwrap();
    let layout = Layout::new(crate::instance(), root.to_str().unwrap(), links).unwrap();
    (folder, layout)
}
