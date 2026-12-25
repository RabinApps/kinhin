use serde_json::{Value, json};

use super::added;

fn with(base: Value, more: &Value) -> Value {
    let mut base = base;
    let fields = more.as_object().unwrap().clone();
    base.as_object_mut().unwrap().extend(fields);
    base
}

#[test]
fn tart_says_how_to_repair_it() {
    let tart = |state: &str, reason: Value, commands: &[&str]| {
        let mut tart = json!({"state": state, "ok": state == "healthy", "repairCommands": commands});
        if !reason.is_null() {
            tart = with(tart, &json!({"reason": reason}));
        }
        added(json!({"tart": tart}))
    };
    let repair = &["kinhin setup repair tart"][..];
    assert_eq!(
        tart("healthy", Value::Null, &[]),
        ["  tart:       installed and launches ✓"]
    );
    let install = "  tart:       NOT FOUND ✗ — install with: kinhin setup repair tart";
    assert_eq!(tart("missing", Value::Null, repair), [install]);
    assert_eq!(
        tart("missing", json!("too old"), &[]),
        ["  tart:       NOT FOUND ✗ (too old)"]
    );
    let expected = [
        "  tart:       BROKEN ✗ (it crashed)",
        "              repair with: kinhin setup repair tart",
    ];
    assert_eq!(tart("broken", json!("it crashed"), repair), expected);
    let slow = "  tart:       NO ANSWER ✗ (it is slow)";
    assert_eq!(tart("timedOut", json!("it is slow"), &[]), [slow]);
}

#[test]
fn the_containers_of_a_mac_have_rows() {
    let container = |more: Value| {
        let base = json!({"state": "ready", "ok": true, "image": "runner", "imageFound": true});
        added(json!({"container": with(base, &more)}))
    };
    let ready = "  container:  apple container ready ✓ (Linux microVM runners)";
    assert_eq!(container(json!({})), [ready, "  cont image: runner ✓"]);
    let missing = "  cont image: runner NOT LOCAL — prepare with: kinhin image prepare --container --target runner";
    assert_eq!(container(json!({"imageFound": false})), [ready, missing]);
    let broken = container(json!({"ok": false, "state": "broken", "fix": "it sleeps"}));
    assert_eq!(broken, ["  container:  it sleeps"]);

    let pool = |more: Value| {
        let base = json!({
            "name": "big", "image": "a", "imageFound": true, "cpus": 4, "memoryGB": 8, "docker": false, "fits": true,
            "budgetCPU": 6, "budgetMemoryGB": 24, "platform": "linux/arm64",
        });
        with(base, &more)
    };
    let small = json!({"name": "small", "imageFound": false, "max": 2, "docker": true, "fits": false});
    let pools = json!([pool(json!({})), pool(small)]);
    let expected = [
        ready,
        "  cont pool:  big (4 CPU, 8 GB, linux/arm64): a ✓",
        "  cont pool:  small (4 CPU, 8 GB, max 2, docker, linux/arm64): a NOT LOCAL — prepare with: kinhin image \
         prepare --container --pool small ✗ never fits the Apple container budget (6 CPU, 24 GB): lower its \
         cpus/memory_gb or the reserve",
    ];
    assert_eq!(container(json!({"pools": pools})), expected);
    let asleep = container(json!({"pools": [pool(json!({}))], "ok": false, "fix": "it sleeps"}));
    assert_eq!(asleep[1], "  cont pool:  big (4 CPU, 8 GB, linux/arm64): a");
}

#[test]
fn a_pool_without_room_has_a_row() {
    let checks = json!([{"id": "room-docker", "title": "Room for a runner", "ok": false, "detail": "no room"}]);
    assert_eq!(added(json!({"checks": checks})), ["  room:       no room ✗"]);
}

#[test]
fn the_images_say_what_they_take() {
    let found = added(json!({
        "imageTotalGB": {"docker": 65, "tart": 0, "other": 1},
        "imagePrune": {"count": 2, "reclaimGB": 7, "command": "kinhin image prune"},
    }));
    let expected = [
        "  images:     tart <1 GB · docker 65 GB",
        "  prune:      2 unused image(s) (up to 7 GB allocated) — review with: kinhin image prune",
    ];
    assert_eq!(found, expected);
    let unknown = json!({"imagePrune": {"count": 1, "command": "kinhin image prune"}});
    assert_eq!(
        added(unknown),
        ["  prune:      1 unused image(s) — review with: kinhin image prune"]
    );
}

#[test]
fn the_folders_say_whether_they_can_be_used() {
    let paths = json!([
        {"key": "tart_home", "path": "/Volumes/big/tart", "mountPoint": "/Volumes/big", "ok": true},
        {"key": "container_app_root", "path": "/apple", "ok": true},
        {"key": "toolchain_cache_path", "path": "/away/x", "ok": false, "problem": "not mounted", "fix": "mount it"},
    ]);
    let expected = [
        "  storage:    tart_home /Volumes/big/tart on /Volumes/big ✓",
        "  storage:    container_app_root /apple ✓",
        "  storage:    toolchain_cache_path /away/x NOT READY ✗ — not mounted",
        "              mount it",
    ];
    assert_eq!(added(json!({"storage": {"ok": false, "paths": paths}})), expected);
}

#[test]
fn the_base_of_the_vms_has_a_row() {
    let base = |state: &str, pinned: bool, more: Value| {
        let base = json!({"reference": "base", "state": state, "ok": true, "pinned": pinned});
        added(json!({"tartBaseImage": with(base, &more)}))
    };
    let none = || json!({});
    assert_eq!(base("known", false, none()), ["  base image: base ✓ (pre-configured)"]);
    assert_eq!(base("known", true, none()), ["  base image: base ✓ (pinned)"]);
    assert_eq!(base("local", false, none()), ["  base image: base ✓ (local VM)"]);
    let foreign = ["  base image: base ✓", "              ⚠ unknown"];
    assert_eq!(base("unknown", false, json!({"warning": "unknown"})), foreign);
    let bad = ["  base image: base NOT USABLE ✗", "              name another"];
    assert_eq!(base("unknown", false, json!({"ok": false, "fix": "name another"})), bad);
}

#[test]
fn softnet_has_a_row_where_there_are_vms() {
    let softnet = |more: Value| {
        let base = json!({
            "ok": true, "warnings": [], "insecureHTTPAccounts": [], "refusedAccounts": [],
            "isolation": {"overrides": {}, "runnerSandbox": false, "unisolated": [], "untrustedDefault": "strict"},
        });
        let lines = added(json!({"security": with(base, &more)})).into_iter();
        lines.filter(|line| line.contains("softnet:")).collect::<Vec<_>>()
    };
    let state = |enabled, required, installed| json!({"softnetEnabled": enabled, "softnetRequired": required, "softnetInstalled": installed});
    assert_eq!(softnet(json!({})), [""; 0]);
    for (found, expected) in [
        (
            state(true, true, true),
            "on ✓ (runner VMs are isolated from each other and the LAN)",
        ),
        (
            state(false, true, true),
            "on for strict VMs only (other runner VMs share one network)",
        ),
        (state(false, false, false), "off (runner VMs share one network)"),
        (
            state(true, true, false),
            "REQUIRED but softnet is NOT INSTALLED ✗ — VMs that need it will not boot",
        ),
    ] {
        assert_eq!(softnet(found), [format!("  softnet:    {expected}")]);
    }
}
