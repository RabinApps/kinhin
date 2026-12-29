//! `RecipeHistoryTests`

use std::io::{ErrorKind, sink};
use std::sync::Arc;

use kinhin_core::clock::SystemClock;
use kinhin_core::log::{Log, LogOptions};
use kinhin_features::recipes::{ProServer, RecipeHistory};
use kinhin_testkit::os::{Call, FaultyOs};

use crate::redactor;

#[test]
fn the_newest_version_that_was_seen_is_remembered() {
    let folder = tempfile::tempdir().unwrap();
    let state = folder.path().join("state");
    let clock = Arc::new(SystemClock::new());
    let (log, _writer) = Log::new(LogOptions::default(), redactor(), clock.clone(), Box::new(sink()));
    let os = Arc::new(FaultyOs::new());
    let history = RecipeHistory::new(&state, os.clone(), clock, log);
    let (here, other) = (
        ProServer::new(ProServer::PUBLIC),
        ProServer::new("https://pro.example.test"),
    );
    let (here, other) = (here.unwrap(), other.unwrap());
    assert_eq!(history.last_seen("xcode", "w", &here), 0);
    history.record(3, "Xcode", "w", &here);
    history.record(2, "xcode", "w", &here);
    assert_eq!(history.last_seen("XCODE", "w", &here), 3);
    for (name, workspace, server) in [("ci", "w", &here), ("xcode", "v", &here), ("xcode", "w", &other)] {
        assert_eq!(history.last_seen(name, workspace, server), 0);
    }

    os.fail(Call::Rename, 1, ErrorKind::PermissionDenied);
    history.record(9, "xcode", "w", &here);
    assert_eq!(history.last_seen("xcode", "w", &here), 3);

    history.forget("xcode", "w", &here);
    assert_eq!(history.last_seen("xcode", "w", &here), 0);

    std::fs::write(state.join("recipe-versions.json"), "[").unwrap();
    assert_eq!(history.last_seen("xcode", "w", &here), 0);
}
