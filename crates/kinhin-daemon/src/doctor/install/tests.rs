//! `InstallSectionTests`.

use kinhin_core::os::SystemOs;
use kinhin_testkit::os::{Call, FaultyOs};

use super::*;

/// A folder with programs called `kinhin`.
struct Folder(tempfile::TempDir);

impl Folder {
    fn new() -> Self {
        Self(tempfile::tempdir().unwrap())
    }

    /// The program in the folder `name`, made with `scripts/app-package/`'s word about its package if there is one.
    fn program(&self, name: &str, package: Option<&str>) -> PathBuf {
        let folder = self.0.path().join(name);
        fs::create_dir_all(&folder).unwrap();
        if let Some(package) = package {
            fs::write(folder.join("install-method"), package).unwrap();
        }
        let program = folder.join(format!("kinhin{EXE_SUFFIX}"));
        fs::write(&program, "").unwrap();
        make_executable(&program, true);
        program
    }

    /// `PATH` with these folders.
    fn path(&self, names: &[&str]) -> std::ffi::OsString {
        env::join_paths(names.iter().map(|name| self.0.path().join(name))).unwrap()
    }
}

#[cfg(unix)]
fn make_executable(program: &Path, is_executable: bool) {
    use std::os::unix::fs::PermissionsExt;
    let mode = if is_executable { 0o755 } else { 0o644 };
    fs::set_permissions(program, fs::Permissions::from_mode(mode)).unwrap();
}

/// Windows has no such permission.
#[cfg(windows)]
fn make_executable(_program: &Path, _is_executable: bool) {}

fn look(program: &Path, build: BuildKind, path: Option<&OsStr>, service: Option<String>) -> DoctorReplyInstall {
    let place = InstallPlace {
        os: &SystemOs,
        build,
        program,
        path,
        service,
    };
    install(place).unwrap()
}

#[test]
fn a_release_says_which_package_it_came_in() {
    let folder = Folder::new();
    let program = folder.program("bin", Some("deb"));
    let path = folder.path(&["bin"]);
    let service = Some(program.display().to_string());
    let found = look(&program, BuildKind::Release, Some(&path), service);
    let expected = DoctorReplyInstall {
        missing_daemon_binary: None,
        path: program.display().to_string(),
        path_copies: None,
        source: "deb".to_owned(),
        version: env!("CARGO_PKG_VERSION").to_owned(),
        warnings: Vec::new(),
    };
    assert_eq!(found, expected);
    // What a developer built belongs to nobody, whatever lies beside it.
    let source = |program: &Path, build| look(program, build, None, None).source;
    assert_eq!(source(&program, BuildKind::Debug), "unmanaged");
    assert_eq!(source(&folder.program("own", None), BuildKind::Release), "unmanaged");
}

#[test]
fn a_process_that_does_not_know_its_program_says_nothing() {
    let place = InstallPlace {
        os: &SystemOs,
        build: BuildKind::Release,
        program: Path::new(""),
        path: None,
        service: Some("/gone/kinhin".to_owned()),
    };
    assert_eq!(install(place), None);
}

#[test]
fn a_service_whose_program_is_gone_is_named() {
    let folder = Folder::new();
    let program = folder.program("bin", None);
    let gone = folder.0.path().join("old").join("kinhin").display().to_string();
    let found = look(&program, BuildKind::Release, None, Some(gone.clone()));
    assert_eq!(found.missing_daemon_binary.as_ref(), Some(&gone));
    let warning = format!("the daemon's binary is gone ({gone}); run: kinhin daemon install");
    assert_eq!(found.warnings, [warning]);
}

/// Then it can still be there.
#[test]
fn a_program_that_nobody_may_look_at_is_not_gone() {
    let os = FaultyOs::new();
    os.fail(Call::Metadata, 1, ErrorKind::PermissionDenied);
    let place = InstallPlace {
        os: &os,
        build: BuildKind::Debug,
        program: Path::new("/usr/bin/kinhin"),
        path: None,
        service: Some("/gone/kinhin".to_owned()),
    };
    let found = install(place).unwrap();
    assert_eq!((found.missing_daemon_binary, found.warnings), (None, Vec::new()));
}

/// `testKinhinsOnPath`
#[test]
fn several_programs_on_the_path_are_named_in_its_order() {
    let folder = Folder::new();
    let first = folder.program("b", None);
    let second = folder.program("a", None);
    // Neither a folder with that name nor a missing one is a program.
    fs::create_dir_all(folder.0.path().join("c").join(format!("kinhin{EXE_SUFFIX}"))).unwrap();
    let path = folder.path(&["b", "c", "missing", "a", "b"]);
    let found = look(&first, BuildKind::Release, Some(&path), None);
    let copies = [&first, &second].map(|program| program.display().to_string());
    assert_eq!(found.path_copies.as_deref(), Some(&copies[..]));
    let warning = format!(
        "more than one kinhin on PATH: {}, {}; the first one runs, so remove the others",
        copies[0], copies[1]
    );
    assert_eq!(found.warnings, [warning]);

    let alone = folder.path(&["a", "a"]);
    let found = look(&first, BuildKind::Release, Some(&alone), None);
    assert_eq!((found.path_copies, found.warnings), (None, Vec::new()));
    // A relative entry means another folder for each caller.
    let relative = env::join_paths([Path::new("bin"), first.parent().unwrap()]).unwrap();
    assert_eq!(copies_of(&relative), 1);
}

fn copies_of(path: &OsStr) -> usize {
    super::copies(&SystemOs, Some(path)).len()
}

#[cfg(unix)]
#[test]
fn a_link_is_no_second_program_and_neither_is_a_file_that_cannot_run() {
    let folder = Folder::new();
    let program = folder.program("a", None);
    let links = folder.0.path().join("links");
    fs::create_dir(&links).unwrap();
    std::os::unix::fs::symlink(&program, links.join("kinhin")).unwrap();
    make_executable(&folder.program("text", None), false);
    assert_eq!(copies_of(&folder.path(&["links", "a", "text"])), 1);
}
