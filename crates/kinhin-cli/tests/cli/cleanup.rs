//! `cleanup`: `CleanupCommandTests` and `scripts/golden/expected/cleanup.txt`. What it finds has its tests in
//! `kinhin-daemon`. Everything is in the folder of the test.

use serde_json::json;

use crate::image::{is_idle, stock, world as with_docker};
use crate::vm_image::mac;
use crate::world::{Script, World};

const RUNNER: &str = "kinhin-1797000000-00000001";
const CONFIG: &str = "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]\n\
                      docker: {image: mine}\nruntimes: {default: docker, tart: {enabled: false}}\nisolation: shared\n";
const NOT_YET: &str =
    "\nnothing was deleted; re-run with --yes to remove the above (stop the fleet first: kinhin stop)\n";

#[tokio::test]
async fn nothing_to_clean_up() {
    let world = World::new();
    for arguments in [
        &["cleanup", "--cache"][..],
        &["cleanup", "--cache", "--dry-run"],
        &["cleanup", "--cache", "--yes"],
    ] {
        let outcome = world.run(arguments).await;
        assert_eq!(
            (outcome.code, outcome.stdout.as_str()),
            (0, "nothing to clean up\n"),
            "{outcome:?}"
        );
    }
    let listed = world.run(&["cleanup", "--cache", "--json"]).await.json();
    let targets = json!({"vms": false, "image": false, "cache": true});
    assert_eq!((&listed["empty"], &listed["targets"]), (&json!(true), &targets));
}

#[tokio::test]
async fn the_cache_goes_only_with_yes() {
    let world = World::new();
    world.write("toolchain-cache/npm/file", "12345");
    let file = world.support().join("toolchain-cache/npm/file");
    let expected = format!("would remove the toolchain cache (0.0 MB)\n{NOT_YET}");
    for arguments in [&["cleanup", "--cache"][..], &["cleanup", "--cache", "--dry-run"]] {
        let outcome = world.run(arguments).await;
        assert_eq!((outcome.code, outcome.stdout), (0, expected.clone()));
        assert!(file.exists());
    }
    let listed = world.run(&["cleanup", "--cache", "--json"]).await.json();
    assert_eq!(listed["cacheBytes"], json!(5));

    let outcome = world.run(&["cleanup", "--cache", "--yes"]).await;
    let expected = "removing the toolchain cache (0.0 MB)\ndone\n";
    assert_eq!((outcome.code, outcome.stdout.as_str()), (0, expected), "{outcome:?}");
    assert!(!file.exists());
}

#[tokio::test]
async fn a_document_or_a_dry_run_deletes_nothing() {
    let world = World::new();
    world.write("toolchain-cache/npm/file", "12345");
    let outcome = world.run(&["cleanup", "--json", "--yes"]).await;
    let expected = "--json reports only; drop it to run `kinhin cleanup --yes` for real";
    assert!(outcome.code == 2 && outcome.stdout.contains(expected), "{outcome:?}");
    let outcome = world.run(&["cleanup", "--dry-run", "--yes"]).await;
    assert_eq!((outcome.code, outcome.stdout.as_str()), (2, ""));
    assert!(world.support().join("toolchain-cache/npm/file").exists());
}

/// The names of Swift, and one more: `notes`.
#[tokio::test]
async fn a_document_names_what_was_left() {
    let world = mac(&["vm", RUNNER, "kinhin-db"], "");
    let record = json!({"id": RUNNER, "phase": "busy", "createdAt": 0, "updatedAt": 0, "runtime": "tart"});
    world.write("state/fleet.json", &json!([record]).to_string());
    let listed = world.run(&["cleanup", "--vms", "--json"]).await.json();
    let notes = listed["notes"].as_array().unwrap();
    assert!(
        notes.iter().any(|note| note.as_str().unwrap().ends_with(": kinhin-db")),
        "{notes:?}"
    );
    let expected = json!({
        "empty": false, "willDelete": false, "targets": {"vms": true, "image": false, "cache": false},
        "vms": [RUNNER], "scratchVMs": [], "outsideRunners": [], "images": [],
        "summary": format!("would remove 1 runner instance(s): {RUNNER}"), "notes": notes,
    });
    assert_eq!(listed, expected);
    let shown = world.run(&["cleanup", "--vms"]).await;
    assert!(shown.stderr.contains(": kinhin-db"), "{shown:?}");
}

/// An image that something uses stays, and a script learns it.
#[tokio::test]
async fn what_could_not_go_is_said() {
    let world = with_docker(CONFIG);
    stock(&world);
    is_idle(&world);
    let listed = world.run(&["cleanup", "--image", "--json"]).await.json();
    assert_eq!(
        listed["images"],
        json!(["mine:latest", "old:latest", "busy:latest"]),
        "{listed}"
    );
    let outcome = world.run(&["cleanup", "--image", "--yes"]).await;
    assert_eq!(outcome.code, 1, "{outcome:?}");
    assert!(!outcome.stdout.contains("done"), "{outcome:?}");
    assert!(
        outcome
            .stderr
            .contains("the image busy:latest stays, because something uses it: one, two"),
        "{outcome:?}"
    );
    let end = "not everything was removed; see the warnings above\n";
    assert!(outcome.stderr.ends_with(end), "{outcome:?}");
}

/// Nothing goes when nobody can say that no fleet runs, or when there is no way to look.
#[tokio::test]
async fn a_refusal_is_a_failure() {
    let world = World::new();
    world.write("toolchain-cache/npm/file", "12345");
    // No file can be the lock.
    std::fs::create_dir_all(world.support().join("daemon.lock")).unwrap();
    let outcome = world.run(&["cleanup", "--cache", "--yes"]).await;
    assert_eq!(outcome.code, 4, "{outcome:?}");
    assert!(world.support().join("toolchain-cache/npm/file").exists());

    let mut world = World::new();
    world.redactor = || Err(regex::Error::Syntax("no".to_owned()));
    assert_ne!(world.run(&["cleanup"]).await.code, 0);
}

/// Whoever has the instances does not say so.
#[tokio::test]
async fn a_daemon_that_does_not_say_how_it_is_stops_it() {
    let world = World::with_daemon(&Script::new(&[("status", Err("busy"))]));
    let outcome = world.run(&["cleanup", "--vms"]).await;
    assert_eq!((outcome.code, outcome.stdout.as_str()), (4, ""), "{outcome:?}");

    // The cache can be looked at, but it may be in use.
    world.write("toolchain-cache/npm/file", "12345");
    let outcome = world.run(&["cleanup", "--cache", "--yes"]).await;
    assert_eq!(outcome.code, 4, "{outcome:?}");
    assert!(world.support().join("toolchain-cache/npm/file").exists());
}

/// `RunControlTests.testOrphanScanListsOnlyKinhinVMs`, `testOrphanScanReportsAFailingTartInsteadOfNoOrphans`
#[tokio::test]
async fn status_names_what_no_daemon_manages() {
    const OUTSIDE: &str = "kinhin-1797000000-00000002";
    const SCRATCH: &str = "kinhin-prepare-tmp-1797000000-00000004";
    let world = mac(&["vm", RUNNER, OUTSIDE, SCRATCH, "kinhin-db"], "");
    let record = |name: &str, runtime: &str, is_outside: bool| {
        json!({
            "id": name, "phase": "busy", "createdAt": 0, "updatedAt": 0, "runtime": runtime, "outsideRunner": is_outside,
        })
    };
    let records = json!([record(RUNNER, "tart", false), record(OUTSIDE, "tart", true)]);
    world.write("state/fleet.json", &records.to_string());
    let shown = world.run(&["status"]).await;
    let expected = format!(
        "orphaned kinhin instances (daemon not managing them):\n  {RUNNER}  tart\n  {OUTSIDE}  tart, its runner is on this \
         machine\n  {SCRATCH}  of an image that is being made, or was\n  kinhin-db  (no record says that kinhin made it)\n"
    );
    assert_eq!((shown.code, shown.stderr.as_str()), (1, ""));
    assert!(shown.stdout.ends_with(&expected), "{shown:?}");

    // Without a config that uses Tart nobody looks for its VMs.
    let world = World::new();
    world.write("state/fleet.json", &json!([record(RUNNER, "tart", false)]).to_string());
    let shown = world.run(&["status"]).await;
    assert_eq!((shown.code, shown.stdout.as_str()), (1, "daemon: not running\n"));
    let why = format!("warning: {RUNNER} may still be there: ");
    assert!(shown.stderr.starts_with(&why), "{shown:?}");

    world.write("state/fleet.json", "nonsense");
    let shown = world.run(&["status"]).await;
    assert_eq!((shown.code, shown.stdout.as_str()), (1, "daemon: not running\n"));
    let why = "warning: could not check for orphaned instances: ";
    assert!(shown.stderr.starts_with(why), "{shown:?}");
}
