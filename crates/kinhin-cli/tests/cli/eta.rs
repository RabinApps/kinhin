//! `eta`. `EtaCommandTests`.

use serde_json::{Value, json};

use crate::world::{Reply, Script, World};

const NO_DAEMON: &str = "no daemon running; kinhin eta works while a daemon is active";

async fn status(payload: Value) -> (String, Value) {
    let daemon = Script::new(&[("eta_status", Ok(Some(payload)))]);
    let world = World::with_daemon(&daemon);
    let shown = world.run(&["eta"]).await;
    assert_eq!((shown.code, shown.stderr.as_str()), (0, ""));
    let document = world.run(&["eta", "status", "--json"]).await;
    assert_eq!(document.code, 0);
    (shown.stdout, document.json())
}

#[tokio::test]
async fn without_a_daemon_nobody_knows() {
    let world = World::new();
    let shown = world.run(&["eta", "status"]).await;
    assert_eq!((shown.code, shown.stdout), (1, format!("{NO_DAEMON}\n")));
    let document = world.run(&["eta", "--json"]).await;
    assert_eq!(document.code, 1);
    let expected = json!({"enabled": false, "storeBuilt": false, "error": "no daemon running"});
    assert_eq!(document.json(), expected);
    for arguments in [&["eta", "-q"][..], &["eta", "--quiet", "status", "--json"]] {
        let quiet = world.run(arguments).await;
        assert_eq!((quiet.code, quiet.stdout.as_str()), (1, ""));
    }
}

#[tokio::test]
async fn the_status_says_how_far_the_history_is() {
    let (line, document) = status(json!({"enabled": false, "storeBuilt": false})).await;
    assert_eq!(line, "ETA: off\n");
    assert_eq!(document, json!({"enabled": false, "storeBuilt": false}));
    let start = |fields: Value| {
        let mut status = json!({"enabled": true, "storeBuilt": true});
        status
            .as_object_mut()
            .unwrap()
            .extend(fields.as_object().unwrap().clone());
        status
    };
    for (fields, built, recorded) in [
        (
            json!({"storeBuilt": false, "samples": 0, "minSamples": 5}),
            "not built",
            ", 0 of 5 finished jobs recorded",
        ),
        (
            json!({"samples": 3, "minSamples": 0}),
            "built",
            ", 3 finished jobs recorded",
        ),
        (json!({"samples": 3}), "built", ", 3 finished jobs recorded"),
        (json!({}), "built", ""),
    ] {
        let expected = format!("ETA: enabled, store {built}{recorded}, not enough samples for an estimate\n");
        assert_eq!(status(start(fields)).await.0, expected);
    }
}

#[tokio::test]
async fn the_status_says_when_the_queue_is_clear() {
    let clear = json!({
        "samples": 12, "typicalDurationSeconds": 90.0, "medianDurationSeconds": 80.5, "queueDepth": 4,
        "effectiveJobCapacity": 2, "estimatedClearSeconds": 46.4, "confidence": "low",
        "jobEstimates": [{"id": "1", "estimatedFinishSeconds": 1.0}],
    });
    let payload = json!({
        "enabled": true, "storeBuilt": true, "samples": 12, "minSamples": 5, "lookbackDays": 30, "queueClear": clear,
        "runningJobEstimates": [],
    });
    let (line, document) = status(payload).await;
    let expected = "ETA: 12 samples, 90.0 s typical, 80.5 s median — queue: 4 jobs, capacity: 2 jobs, 46.5 s to clear \
                    (confidence: low)\n";
    assert_eq!(line, expected);
    let expected = json!({
        "enabled": true, "storeBuilt": true, "samples": 12, "minSamples": 5, "lookbackDays": 30,
        "queueClear": {
            "samples": 12, "typicalDurationSeconds": 90.0, "medianDurationSeconds": 80.5, "queueDepth": 4,
            "effectiveJobCapacity": 2, "estimatedClearSeconds": 46.5, "confidence": "low",
        },
    });
    assert_eq!(document, expected);

    let clear = json!({"samples": 1, "queueDepth": 0, "effectiveJobCapacity": 0});
    let (line, _) = status(json!({"enabled": true, "storeBuilt": true, "queueClear": clear})).await;
    let expected = "ETA: 1 samples, no typical, no median — queue: 0 jobs, capacity: 0 jobs, not enough samples to \
                    estimate\n";
    assert_eq!(line, expected);
}

#[tokio::test]
async fn nothing_changes_without_yes() {
    let daemon = Script::new(&[]);
    let world = World::with_daemon(&daemon);
    let shown = world.run(&["eta", "clear"]).await;
    let expected = "would clear the ETA store's history (use --yes to confirm)\n";
    assert_eq!((shown.code, shown.stdout.as_str()), (0, expected));
    let shown = world.run(&["eta", "rebuild", "--quiet"]).await;
    let expected = "would rebuild the ETA store's history from finished-job timings (use --yes to confirm)\n";
    assert_eq!((shown.code, shown.stdout.as_str()), (0, expected));
    let document = world.run(&["eta", "clear", "--json"]).await.json();
    let expected = json!({"action": "clear", "result": "would", "message": "use --yes to confirm"});
    assert_eq!(document, expected);
    assert_eq!(daemon.calls(), [""; 0]);
}

#[tokio::test]
async fn the_history_is_cleared_and_rebuilt() {
    let rebuilt = |enabled: bool, rebuilt: bool| -> (&'static str, Reply) {
        ("eta_rebuild", Ok(Some(json!({"enabled": enabled, "rebuilt": rebuilt}))))
    };
    let daemon = Script::new(&[rebuilt(true, true), rebuilt(false, false), rebuilt(true, false)]);
    let world = World::with_daemon(&daemon);
    let cleared = world.run(&["eta", "clear", "--yes"]).await;
    assert_eq!(
        (cleared.code, cleared.stdout.as_str()),
        (0, "ETA store history cleared\n")
    );
    let rebuilt = world.run(&["eta", "rebuild", "--yes"]).await;
    assert_eq!(
        (rebuilt.code, rebuilt.stdout.as_str()),
        (0, "ETA store history rebuilt\n")
    );
    let off = world.run(&["eta", "--json", "rebuild", "--yes"]).await;
    let message = "nothing to rebuild: ETA is off; set eta.enabled: true in config.yaml to record finished-job timings";
    assert_eq!(
        off.json(),
        json!({"action": "rebuild", "result": "nothing", "message": message})
    );
    let nothing = world.run(&["eta", "rebuild", "--yes"]).await.stdout;
    assert!(nothing.ends_with("stored history is unchanged\n"), "{nothing}");
    let quiet = world.run(&["eta", "clear", "--yes", "-q"]).await;
    assert_eq!((quiet.code, quiet.stdout.as_str()), (0, ""));
    let calls = ["eta_clear", "eta_rebuild", "eta_rebuild", "eta_rebuild", "eta_clear"];
    assert_eq!(daemon.calls(), calls);
}

#[tokio::test]
async fn a_change_needs_a_daemon_that_does_it() {
    let world = World::new();
    for change in ["clear", "rebuild"] {
        let failed = world.run(&["eta", change, "--yes"]).await;
        assert_eq!((failed.code, failed.stderr), (4, format!("kinhin: {NO_DAEMON}\n")));
        let failed = world.run(&["eta", change, "--yes", "--json"]).await.json();
        assert_eq!(failed, json!({"code": 4, "error": NO_DAEMON}));
    }
    let broken = Err("the history cannot be read");
    let daemon = Script::new(&[
        ("eta_status", broken.clone()),
        ("eta_clear", broken.clone()),
        ("eta_rebuild", broken),
    ]);
    let world = World::with_daemon(&daemon);
    for arguments in [&["eta"][..], &["eta", "clear", "--yes"], &["eta", "rebuild", "--yes"]] {
        let failed = world.run(arguments).await;
        assert_eq!(failed.code, 4);
        assert!(failed.stderr.contains("the history cannot be read"), "{failed:?}");
    }
}
