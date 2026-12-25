//! `kinhin workflow test`. The jobs in these files need no container, or find none: how one runs has its tests in
//! `kinhin-features`.

use std::fs;

use serde_json::json;
use tokio::sync::mpsc;

use crate::world::World;

/// A matrix is left out, so this one needs no Docker.
const MATRIX: &str = "name: CI
jobs:
  unit:
    name: Unit tests
    runs-on: ubuntu-latest
    strategy: {matrix: {os: [a, b]}}
    steps: [{run: x}, {run: y}]
";

/// A machine without Docker and with this workflow in the current folder.
fn world(yaml: &str) -> World {
    let mut world = World::new();
    let nowhere = world.folder.path().join("no-docker");
    world.set("KINHIN_DOCKER_PATH", nowhere.to_str().unwrap());
    let folder = world.folder.path().join(".github").join("workflows");
    fs::create_dir_all(&folder).unwrap();
    // The home of a user is never copied, and this folder has it.
    fs::create_dir_all(world.folder.path().join(".github/.git")).unwrap();
    fs::write(folder.join("ci.yml"), yaml).unwrap();
    world
}

#[tokio::test]
async fn the_only_workflow_of_the_folder_is_listed() {
    let world = world(MATRIX);
    let listed = world.run(&["workflow", "test", "--list"]).await;
    assert_eq!((listed.code, listed.stderr.as_str()), (0, ""));
    let job = "  unit — Unit tests · 2 step(s) · matrix · runs-on: ubuntu-latest\n";
    assert_eq!(listed.stdout, format!("jobs:\n{job}"));
    let plain = "jobs: {a: {steps: [{run: x}]}}";
    fs::write(world.folder.path().join(".github/plain.yml"), plain).unwrap();
    let listed = world.run(&["workflow", "test", ".github/plain.yml", "--list"]).await;
    assert!(
        listed.stdout.starts_with("jobs:\n  a — a · 1 step(s) · runs-on: "),
        "{listed:?}"
    );
}

#[tokio::test]
async fn a_partial_result_has_to_be_accepted() {
    let world = world(MATRIX);
    let partial = world.run(&["workflow", "test"]).await;
    assert_eq!(partial.code, 1);
    let summary = "summary: partial · 1 job(s) · 1 skipped as unsupported\n";
    assert_eq!(partial.stdout, format!("  job 'unit': skipped\n{summary}"));
    assert!(
        partial
            .stderr
            .starts_with("  note: each job runs in a closed Docker container"),
        "{partial:?}"
    );
    assert!(partial.stderr.contains("\n  unsupported: unit: "), "{partial:?}");
    assert!(
        partial
            .stderr
            .ends_with("exit 1 (pass --lenient to accept skipped work)\n"),
        "{partial:?}"
    );
    let accepted = world.run(&["workflow", "test", "--lenient"]).await;
    assert_eq!(accepted.code, 0);
    assert!(
        accepted.stderr.ends_with("  partial result accepted (--lenient)\n"),
        "{accepted:?}"
    );
    let report = world.run(&["workflow", "test", "--json"]).await;
    assert_eq!(report.code, 1);
    let report = report.json();
    assert_eq!(
        (&report["outcome"], &report["workflowName"]),
        (&json!("partial"), &json!("CI"))
    );
    assert_eq!(report["jobs"][0]["skippedAsUnsupported"], json!(true));
}

#[tokio::test]
async fn what_cannot_be_tested_has_its_exit_code() {
    let mut world = world("jobs: {a: {steps: [{run: x}]}}");
    let nowhere = world.run(&["workflow", "test"]).await;
    // How it is said depends on what this machine has.
    assert_eq!(nowhere.code, 4, "{nowhere:?}");
    assert!(nowhere.stderr.contains("no container for the job 'a': "), "{nowhere:?}");
    let unknown = world.run(&["workflow", "test", "--job", "z"]).await;
    assert_eq!(
        (unknown.code, unknown.stderr.as_str()),
        (3, "kinhin: no job named or keyed 'z'; jobs: a\n")
    );
    let missing = world.run(&["workflow", "test", "no.yml", "--json"]).await;
    assert_eq!((missing.code, &missing.json()["code"]), (3, &json!(3)));
    assert_eq!(world.run(&["workflow", "test", "a", "b"]).await.code, 2);
    fs::remove_file(world.folder.path().join(".github/workflows/ci.yml")).unwrap();
    let none = world.run(&["workflow", "test"]).await;
    assert_eq!(none.code, 3);
    assert!(none.stderr.starts_with("kinhin: no workflow found in "), "{none:?}");
    world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    assert_ne!(world.run(&["workflow", "test"]).await.code, 0);
    world.is_deaf = true;
    assert_ne!(world.run(&["workflow", "test"]).await.code, 0);
}

#[tokio::test]
async fn a_request_to_end_does_not_undo_what_is_done() {
    let world = world(MATRIX);
    let (ask, asked) = mpsc::unbounded_channel();
    ask.send(()).unwrap();
    *world.interrupts.lock().unwrap() = Some(asked);
    assert_eq!(world.run(&["workflow", "test", "--lenient"]).await.code, 0);
}
