//! What looks after a runner outside its guest, with this user's own files, processes and sockets. The programs are made up.

mod bytes;
mod command;
mod control;
mod helper;
mod host;
mod machine;
mod running;
mod shares;
mod sockets;

use kinhin_outside::layout::Layout;
use tempfile::TempDir;

/// The files of an instance in a folder that goes with the first value.
pub(crate) fn scratch() -> (TempDir, Layout) {
    let folder = tempfile::tempdir().unwrap();
    let root = folder.path().canonicalize().unwrap().join("kinhin-1-ab");
    std::fs::create_dir(&root).unwrap();
    let links = folder.path().to_str().unwrap();
    let layout = Layout::new(crate::instance(), root.to_str().unwrap(), links).unwrap();
    (folder, layout)
}
