//! How this copy of kinhin was installed: the part `install` of the report. `DoctorReport+Install.swift`.
//!
//! It is advice and never decides whether the machine is ready. Whether there is a newer release is for `kinhin update` to
//! say, so that a look at the machine asks nobody on the network about it.

use std::collections::BTreeSet;
use std::env::{self, consts::EXE_SUFFIX};
use std::ffi::OsStr;
use std::fs;
use std::io::ErrorKind;
use std::path::{Path, PathBuf};

use kinhin_core::os::{FileKind, Os};
use kinhin_core::update::Origin;
use kinhin_domain::BuildKind;
use kinhin_schema::rpc::DoctorReplyInstall;

/// Where to look.
pub(crate) struct InstallPlace<'a> {
    pub(crate) os: &'a dyn Os,
    pub(crate) build: BuildKind,
    /// The program of this process, without symbolic links.
    pub(crate) program: &'a Path,
    /// The value of `PATH`.
    pub(crate) path: Option<&'a OsStr>,
    /// The program that the installed service runs, if there is one that says so.
    pub(crate) service: Option<String>,
}

/// What is known of the copy at `place`. `None` when this process does not know its own program.
pub(crate) fn install(place: InstallPlace<'_>) -> Option<DoctorReplyInstall> {
    let InstallPlace {
        os,
        build,
        program,
        path,
        service,
    } = place;
    if program.as_os_str().is_empty() {
        return None;
    }
    // As for `kinhin update`, which never replaces what a developer built.
    let origin = match build {
        BuildKind::Debug => Origin::Unmanaged,
        BuildKind::Release => Origin::detect(os, program),
    };
    // One that nobody may look at can still be there.
    let is_gone = |program: &String| {
        let found = os.metadata(Path::new(program));
        found.is_err_and(|error| error.kind() == ErrorKind::NotFound)
    };
    let missing_daemon_binary = service.filter(is_gone);
    let path_copies = Some(copies(os, path)).filter(|copies| copies.len() > 1);
    let gone = missing_daemon_binary
        .iter()
        .map(|program| format!("the daemon's binary is gone ({program}); run: kinhin daemon install"));
    let several = path_copies.iter().map(|copies| {
        let copies = copies.join(", ");
        format!("more than one kinhin on PATH: {copies}; the first one runs, so remove the others")
    });
    Some(DoctorReplyInstall {
        warnings: gone.chain(several).collect(),
        missing_daemon_binary,
        path: program.display().to_string(),
        path_copies,
        source: origin.source().to_owned(),
        version: env!("CARGO_PKG_VERSION").to_owned(),
    })
}

/// The first `kinhin` on `path` for each file that one leads to: two links to one program count once. What a relative entry
/// means depends on the folder of whoever types the command, so those are skipped.
fn copies(os: &dyn Os, path: Option<&OsStr>) -> Vec<String> {
    let folders = path
        .into_iter()
        .flat_map(env::split_paths)
        .filter(|folder| folder.is_absolute());
    let commands = folders.map(|folder| folder.join(format!("kinhin{EXE_SUFFIX}")));
    let is_program = |command: &PathBuf| {
        let is_file = os
            .metadata(command)
            .is_ok_and(|found| found.kind != FileKind::Directory);
        is_file && os.check_executable(command).is_ok()
    };
    let mut targets = BTreeSet::new();
    commands
        .filter(is_program)
        .filter(|command| fs::canonicalize(command).is_ok_and(|target| targets.insert(target)))
        .map(|command| command.display().to_string())
        .collect()
}

#[cfg(test)]
mod tests;
