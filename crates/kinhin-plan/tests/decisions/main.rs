//! Decisions the Swift engine made and wrote down (`DecisionRecorder.swift`), made again here from the same input. Any
//! other answer fails.
//!
//! `Tests/Fixtures/decisions/plans.jsonl` is always replayed. To replay traces of a real fleet too, name their folder in
//! `KINHIN_REPLAY_DIR`. How to record: `docs/plans/rust-flutter/rust-core.md`, "Traces and shadow mode".
#![cfg(test)]

mod replay;
mod trace;

use std::path::{Path, PathBuf};

use replay::{Counts, Replay};
use serde_json::json;
use trace::Line;

/// The differences a failure shows. More of them say nothing new.
const SHOWN: usize = 10;

/// The format this reads.
const VERSION: u32 = 1;

/// Replays the trace in `path`, one engine's, from its first line to its last.
fn replay(path: &Path) -> (Counts, Vec<String>) {
    let text = std::fs::read_to_string(path).unwrap();
    let mut replay = Replay::default();
    let mut differences = Vec::new();
    for (number, line) in (1..).zip(text.lines()) {
        let at = || format!("{}:{number}", path.display());
        let line: Line = serde_json::from_str(line).unwrap_or_else(|error| panic!("{}: {error}", at()));
        assert_eq!(line.v, VERSION, "{}", at());
        if let Err(difference) = replay.check(line.decision) {
            differences.push(format!("{}\n{difference}", at()));
        }
    }
    (replay.counts, differences)
}

fn assert_same(differences: &[String]) {
    let shown = differences.iter().take(SHOWN).cloned().collect::<Vec<_>>().join("\n\n");
    assert!(
        differences.is_empty(),
        "{} decisions differ:\n{shown}",
        differences.len()
    );
}

#[test]
fn rust_decides_what_swift_decided() {
    let fixture = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/Fixtures/decisions/plans.jsonl");
    let (counts, differences) = replay(&fixture);
    assert_same(&differences);
    // An empty or cut fixture would pass without a look at anything.
    assert!(counts.plans >= 700, "{counts:?}");
    assert!(counts.disks >= 40, "{counts:?}");
    assert!(counts.cadences >= 40, "{counts:?}");
    assert!(counts.backoffs >= 40, "{counts:?}");
    assert!(counts.deviations <= 5, "{counts:?}");
}

#[test]
fn another_answer_is_a_difference() {
    let plan = |desired: i64| {
        let input = json!({"now": 0, "attached": [], "runnersPerVM": 1, "minRunners": 0, "maxRunners": 1, "capacity": 1,
            "runtimes": ["docker"], "defaultRuntime": "docker", "warmMaxAge": 60});
        json!({"v": 1, "kind": "plan",
            "body": {"input": input, "plan": {"desired": desired, "target": 0, "active": 0}}})
    };
    let cadence = |seconds: u32| {
        let body = json!({"base": 5, "idle": false, "paused": false, "now": 0, "seconds": seconds});
        json!({"v": 1, "kind": "cadence", "body": body})
    };
    let backoff = |held: u32| json!({"v": 1, "kind": "backoff", "body": {"runtime": "docker", "failures": 2, "holdSeconds": held}});
    let disk = |free: i64| {
        let slot = json!({"account": "main", "runtime": "docker"});
        json!({"v": 1, "kind": "disk", "body": {"freeGB": free, "reserveGB": 5,
            "slots": [{"slot": slot.clone(), "instanceGB": 10}], "admitted": [slot]}})
    };
    for (right, wrong) in [
        (plan(0), plan(1)),
        (cadence(5), cadence(6)),
        (backoff(30), backoff(0)),
        (disk(15), disk(14)),
    ] {
        let check = |line| Replay::default().check(serde_json::from_value::<Line>(line).unwrap().decision);
        assert_eq!(check(right), Ok(()));
        check(wrong).unwrap_err();
    }
}

#[test]
fn rust_decides_what_a_recorded_fleet_decided() {
    let Some(folder) = std::env::var_os("KINHIN_REPLAY_DIR").map(PathBuf::from) else {
        return;
    };
    let mut traces: Vec<_> = std::fs::read_dir(folder)
        .unwrap()
        .map(|entry| entry.unwrap().path())
        .collect();
    traces.retain(|path| path.extension().is_some_and(|extension| extension == "jsonl"));
    traces.sort();
    assert!(!traces.is_empty(), "no trace in KINHIN_REPLAY_DIR");
    let mut all = Counts::default();
    let mut differences = Vec::new();
    for trace in &traces {
        let (counts, found) = replay(trace);
        all.add(counts);
        differences.extend(found);
    }
    println!("{} traces: {all:?}, {} differences", traces.len(), differences.len());
    assert_same(&differences);
}
