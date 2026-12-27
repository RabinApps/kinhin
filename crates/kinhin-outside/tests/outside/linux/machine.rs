//! The files of this machine as the sandbox needs to know them.

use std::fs;
use std::os::unix::fs::symlink;
use std::os::unix::net::UnixListener;

use kinhin_outside::bubblewrap::{Entry, HostFiles as _};
use kinhin_outside::linux::machine::SystemFiles;

#[test]
fn the_files_of_this_machine_are_seen_as_they_are() {
    let folder = tempfile::tempdir().unwrap();
    let place = |name: &str| {
        folder
            .path()
            .canonicalize()
            .unwrap()
            .join(name)
            .to_str()
            .unwrap()
            .to_owned()
    };
    fs::write(place("file"), "").unwrap();
    symlink("file", place("link")).unwrap();
    let _socket = UnixListener::bind(place("socket")).unwrap();
    let entries = ["", "file", "link", "socket", "missing"].map(|name| SystemFiles.entry(&place(name)));
    let link = Entry::Link("file".to_owned());
    assert_eq!(
        entries,
        [Entry::Directory, Entry::File, link, Entry::Missing, Entry::Missing]
    );
    assert_eq!(SystemFiles.real_file(&place("link")), Some(place("file")));
    assert_eq!(
        [SystemFiles.real_file(&place("")), SystemFiles.real_file("/missing")],
        [None, None]
    );
    let loader = SystemFiles.interpreter("/bin/sh");
    assert!(
        loader.as_deref().is_some_and(|loader| loader.contains("/ld-")),
        "{loader:?}"
    );
    assert_eq!(SystemFiles.interpreter("/missing"), None);
}
