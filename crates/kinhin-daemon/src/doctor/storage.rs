//! The folders that the config puts on another disk: `DoctorReport+Storage.swift`.

use kinhin_core::storage::StorageState;
use kinhin_schema::rpc::{DoctorReplyCheck, DoctorReplyStorage, DoctorReplyStoragePath};

use super::check;

/// `None` when the config names no such folder.
pub(super) fn section(found: &[StorageState]) -> Option<DoctorReplyStorage> {
    let paths: Vec<_> = found.iter().map(path).collect();
    (!paths.is_empty()).then(|| DoctorReplyStorage {
        ok: paths.iter().all(|path| path.ok),
        paths,
    })
}

fn path(state: &StorageState) -> DoctorReplyStoragePath {
    let problem = state.problem.as_ref();
    DoctorReplyStoragePath {
        fix: problem.map(|problem| problem.fix.clone()),
        key: state.place.key().to_owned(),
        mount_point: state.mount_point.as_ref().map(|folder| folder.display().to_string()),
        ok: problem.is_none(),
        path: state.path.display().to_string(),
        problem: problem.map(|problem| problem.problem.clone()),
    }
}

/// A row for each one that cannot be used, for a client that only reads the rows. Swift has none.
pub(super) fn checks(found: &[StorageState]) -> impl Iterator<Item = DoctorReplyCheck> {
    let problems = found.iter().filter_map(|state| state.problem.as_ref());
    problems.map(|problem| {
        let id = format!("storage-{}", problem.place.key());
        check(&id, "Storage folder ready", false, problem.to_string(), None)
    })
}
