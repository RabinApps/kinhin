//! `OutsideRunnerSharesTests` and what a hostile step could leave in its folders.

use std::fs;
use std::os::unix::fs::{MetadataExt as _, PermissionsExt as _, symlink};
use std::os::unix::net::UnixListener;
use std::path::{Path, PathBuf};
use std::process::Command;

use kinhin_outside::layout::Layout;
use kinhin_outside::linux::shares::Shares;
use kinhin_outside::request::{SHARE_NAMES, Share};
use tempfile::TempDir;

use super::scratch;
use crate::RUNNER;

struct Bench {
    folder: TempDir,
    layout: Layout,
    shares: Shares,
}

impl Bench {
    fn new() -> Self {
        let (folder, layout) = scratch();
        let shares = Shares::new(layout.clone(), RUNNER);
        for name in SHARE_NAMES {
            fs::create_dir_all(format!("{}/{name}", shares.runner_work())).unwrap();
        }
        Self { folder, layout, shares }
    }

    fn work(&self, name: &str) -> PathBuf {
        Path::new(self.shares.runner_work()).join(name)
    }

    /// As the runner spells it.
    fn ask(&self, name: &str) -> Share {
        Share {
            name: name.to_owned(),
            path: format!("{}/{RUNNER}/{name}", self.layout.linked_work()),
        }
    }
}

fn names(folder: impl AsRef<Path>) -> Vec<String> {
    let entries = fs::read_dir(folder).unwrap();
    let mut names: Vec<_> = entries
        .map(|entry| entry.unwrap().file_name().into_string().unwrap())
        .collect();
    names.sort();
    names
}

fn set_mode(path: &Path, mode: u32) {
    fs::set_permissions(path, fs::Permissions::from_mode(mode)).unwrap();
}

#[test]
fn a_share_is_the_folder_where_it_belongs() {
    let bench = Bench::new();
    let folders = bench.shares.open(&[bench.ask("build"), bench.ask("cache")]).unwrap();
    let expected = ["build", "cache"].map(|name| {
        let path = bench.work(name);
        let inode = fs::metadata(&path).unwrap().ino();
        (name.to_owned(), path.to_str().unwrap().to_owned(), inode)
    });
    let folders: Vec<_> = folders
        .into_iter()
        .map(|folder| (folder.name, folder.path, folder.inode))
        .collect();
    assert_eq!(folders, expected);
    assert_eq!(bench.shares.inode("build"), Some(folders[0].2));

    let refused = |share: &Share| {
        let why = bench.shares.open(std::slice::from_ref(share)).unwrap_err().to_string();
        assert_eq!(
            why,
            format!("kinhin refuses this: sharing '{}'", share.path.escape_debug())
        );
    };
    for path in ["/etc", "../../etc", ""] {
        refused(&Share {
            name: "build".to_owned(),
            path: path.to_owned(),
        });
    }
    // The real path is right, and still not how the runner says it.
    let path = bench.work("build").to_str().unwrap().to_owned();
    let name = "build".to_owned();
    refused(&Share { name, path });
    for name in ["home", "build/..", ""] {
        refused(&bench.ask(name));
    }
    // A name for a folder that is gone, a file, or a link, also further up.
    fs::remove_dir(bench.work("ssh")).unwrap();
    refused(&bench.ask("ssh"));
    fs::write(bench.work("ssh"), "").unwrap();
    refused(&bench.ask("ssh"));
    fs::remove_dir(bench.work("cache")).unwrap();
    symlink("/etc", bench.work("cache")).unwrap();
    refused(&bench.ask("cache"));
    assert_eq!(bench.shares.inode("cache"), None);
    let moved = bench.folder.path().join("moved");
    fs::rename(bench.shares.runner_work(), &moved).unwrap();
    symlink(&moved, bench.shares.runner_work()).unwrap();
    refused(&bench.ask("build"));
}

/// The runner's scripts are in `tmp`: what the guest does to them must not reach the runner.
#[test]
fn a_guest_gets_a_copy_of_tmp() {
    let bench = Bench::new();
    let tmp = bench.work("tmp");
    fs::create_dir(tmp.join("inner")).unwrap();
    fs::write(tmp.join("inner/script.sh"), "echo 1").unwrap();
    set_mode(&tmp.join("inner/script.sh"), 0o700);
    symlink("/etc/passwd", tmp.join("link")).unwrap();
    let _socket = UnixListener::bind(tmp.join("socket")).unwrap();

    let copy = PathBuf::from(bench.layout.guest_temporary());
    // Twice: the copy of the start before goes first.
    for _ in 0..2 {
        let folders = bench.shares.open(&[bench.ask("tmp")]).unwrap();
        assert_eq!(Path::new(&folders[0].path), copy);
        assert_eq!(Some(folders[0].inode), bench.shares.inode("tmp"));
        assert_eq!(names(&copy), ["inner", "link"]);
        assert_eq!(fs::read_link(copy.join("link")).unwrap(), Path::new("/etc/passwd"));
        assert_eq!(
            fs::metadata(copy.join("inner/script.sh")).unwrap().mode() & 0o777,
            0o700
        );
        fs::write(copy.join("inner/script.sh"), "rm -rf /").unwrap();
        fs::write(copy.join("more"), "").unwrap();
    }
    assert_eq!(fs::read_to_string(tmp.join("inner/script.sh")).unwrap(), "echo 1");
    bench.shares.take_back().unwrap();
    assert!(!copy.exists());
    // Without one there is nothing to do.
    bench.shares.take_back().unwrap();

    let deep: PathBuf = std::iter::repeat_n("d", 66).collect();
    fs::create_dir_all(tmp.join(deep)).unwrap();
    let why = bench.shares.open(&[bench.ask("tmp")]).unwrap_err().to_string();
    assert_eq!(why, "the runner's tmp is too deep");
    fs::remove_dir_all(tmp.join("d")).unwrap();
    let odd = std::os::unix::ffi::OsStringExt::from_vec(vec![b'a', 0xFF]);
    let odd: std::ffi::OsString = odd;
    fs::write(tmp.join(odd), "").unwrap();
    let why = bench.shares.open(&[bench.ask("tmp")]).unwrap_err().to_string();
    assert_eq!(why, "a name in the runner's tmp is no text");
}

#[test]
fn the_logs_of_the_caches_go_back_and_nothing_else() {
    let bench = Bench::new();
    let tmp = bench.work("tmp");
    let outside = bench.folder.path().join("secret");
    fs::write(&outside, "secret").unwrap();
    let logs =
        ["Plain", "Missing", "Link", "Pipe", "Folder", "Into", "Large"].map(|name| format!("cacheTeardown{name}.log"));
    for name in logs
        .iter()
        .filter(|name| !name.contains("Missing") && !name.contains("Into"))
    {
        fs::write(tmp.join(name), "old text").unwrap();
    }
    // The runner reads what is behind this one.
    symlink(&outside, tmp.join(&logs[5])).unwrap();
    fs::write(tmp.join("script.sh"), "mine").unwrap();
    bench.shares.open(&[bench.ask("tmp")]).unwrap();

    let copy = PathBuf::from(bench.layout.guest_temporary());
    for name in &logs {
        let _ = fs::remove_file(copy.join(name));
    }
    for name in [&logs[0], &logs[1], &logs[5]] {
        fs::write(copy.join(name), "new").unwrap();
    }
    symlink(&outside, copy.join(&logs[2])).unwrap();
    assert!(
        Command::new("mkfifo")
            .arg(copy.join(&logs[3]))
            .status()
            .unwrap()
            .success()
    );
    fs::create_dir(copy.join(&logs[4])).unwrap();
    fs::write(copy.join(&logs[6]), vec![b'x'; 5 << 20]).unwrap();
    fs::write(copy.join("script.sh"), "yours").unwrap();
    fs::write(copy.join("cacheTeardown.txt"), "").unwrap();
    bench.shares.take_back().unwrap();

    let read = |name: &str| fs::read_to_string(tmp.join(name)).unwrap();
    assert_eq!(read(&logs[0]), "new");
    assert!(!tmp.join(&logs[1]).exists());
    for name in &logs[2..5] {
        assert_eq!(read(name), "old text");
    }
    assert_eq!(fs::read_to_string(&outside).unwrap(), "secret");
    assert_eq!(read(&logs[6]).len(), 4 << 20);
    assert_eq!(read("script.sh"), "mine");
}

#[test]
fn a_step_leaves_nothing_whatever_it_made() {
    let bench = Bench::new();
    let build = bench.work("build");
    let inode = bench.shares.inode("build");
    let outside = bench.folder.path().join("outside");
    fs::create_dir(&outside).unwrap();
    fs::write(outside.join("mine"), "").unwrap();
    symlink(&outside, build.join("link")).unwrap();
    fs::hard_link(outside.join("mine"), build.join("hard")).unwrap();
    let odd: std::ffi::OsString = std::os::unix::ffi::OsStringExt::from_vec(vec![b'a', 0xFF]);
    fs::create_dir(build.join(odd)).unwrap();
    // Closed for its owner, inside of another closed one.
    fs::create_dir_all(build.join("closed/inner")).unwrap();
    fs::write(build.join("closed/inner/file"), "").unwrap();
    set_mode(&build.join("closed/inner"), 0);
    set_mode(&build.join("closed"), 0o100);
    // More names than are read at once.
    for number in 0..1500 {
        fs::write(build.join(number.to_string()), "").unwrap();
    }
    // Deeper than it opens folders.
    let deep: PathBuf = std::iter::repeat_n("d", 200).collect();
    fs::create_dir_all(build.join(&deep)).unwrap();
    fs::write(build.join(&deep).join("file"), "").unwrap();
    fs::write(bench.work("tmp/script.sh"), "").unwrap();
    fs::remove_dir(bench.work("ssh")).unwrap();

    bench.shares.discard().unwrap();
    assert_eq!(names(&build), Vec::<String>::new());
    // The runner's sandbox has this very folder mounted.
    assert_eq!(bench.shares.inode("build"), inode);
    assert_eq!(names(&outside), ["mine"]);
    assert_eq!(names(bench.work("tmp")), ["script.sh"]);
}
