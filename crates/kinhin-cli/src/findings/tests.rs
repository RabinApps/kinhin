//! `DoctorReportTextTests`, for the rows there are.

use kinhin_domain::{HostArch, OsVersion};
use serde_json::{Map, Value, json};

use super::*;

fn facts(os: HostOs) -> HostFacts {
    HostFacts {
        os,
        arch: HostArch::Arm64,
        memory_gb: 32,
        os_version: OsVersion {
            major: 26,
            minor: 1,
            patch: 0,
        },
    }
}

/// A machine on which nobody has set up anything.
fn nothing() -> Value {
    json!({
        "ready": false, "auth": {"accounts": [], "allGood": false, "forges": []},
        "checks": [
            {"id": "arch", "title": "Host", "ok": true, "detail": "fine"},
            {"id": "config", "title": "Config created", "ok": false, "detail": "not created yet"},
            {"id": "daemon", "title": "Daemon", "ok": true, "detail": "good"},
        ],
        "dockerAvailability": {"installed": true, "supported": true},
        "host": {"arm64": true, "freeDiskGB": 100, "logicalCores": 8, "memoryGB": 32},
        "notChecked": ["install", "storage"],
    })
}

fn text(changes: Value, os: HostOs) -> Vec<String> {
    let mut found = nothing();
    let fields = found.as_object_mut().unwrap();
    fields.extend(serde_json::from_value::<Map<String, Value>>(changes).unwrap());
    let found = findings(&serde_json::from_value(found).unwrap(), &facts(os));
    found.lines().map(str::to_owned).collect()
}

/// The lines that are not there without `changes`.
fn added(changes: Value) -> Vec<String> {
    let before = text(json!({}), HostOs::Linux);
    let after = text(changes, HostOs::Linux).into_iter();
    after.filter(|line| !before.contains(line)).collect()
}

#[test]
fn a_new_machine_says_what_to_do() {
    let expected = [
        "kinhin doctor",
        "  macOS:      26.1.0",
        "  arch:       arm64 ✓",
        "  cores:      8",
        "  memory:     32 GB",
        "  free disk:  100 GB",
        "  config:     not created yet ✗",
        "  fleet:      good ✓",
        "  token:      no accounts configured — add one: kinhin auth add NAME --github --scope OWNER/REPO",
        "  not checked: install, storage",
    ];
    assert_eq!(text(json!({}), HostOs::MacOs), expected);
    let machine = |os, arm64| {
        let host = json!({"arm64": arm64, "freeDiskGB": 1, "logicalCores": 1, "memoryGB": 1});
        text(json!({"host": host}), os)[1..3].to_vec()
    };
    assert_eq!(
        machine(HostOs::Linux, true),
        ["  os:         Linux", "  arch:       arm64 ✓"]
    );
    assert_eq!(
        machine(HostOs::Windows, false),
        ["  os:         Windows", "  arch:       x64 ✓"]
    );
    let wrong = "  arch:       NOT arm64 — kinhin requires Apple Silicon ✗";
    assert_eq!(machine(HostOs::MacOs, false)[1], wrong);
}

#[test]
fn docker_says_what_is_missing() {
    let docker = |more: Value| {
        let mut docker = json!({
            "ok": true, "state": "ready", "image": "runner", "imageFound": true, "platform": "linux/amd64",
        });
        docker
            .as_object_mut()
            .unwrap()
            .extend(more.as_object().unwrap().clone());
        added(json!({"docker": docker}))
    };
    assert_eq!(
        docker(json!({})),
        ["  docker:     ready ✓ (linux/amd64)", "  dock image: runner ✓"]
    );
    let more = json!({
        "imageFound": false, "versions": {"desktop": "4.40", "runc": "1.2"}, "runtimeSandbox": "gvisor",
        "sandboxFound": true, "note": "emulated",
    });
    let expected = [
        "  docker:     ready ✓ (linux/amd64)",
        "  dock image: runner NOT LOCAL — prepare with: kinhin image prepare --docker --target runner",
        "  dock vers:  Docker Desktop 4.40 · runc 1.2",
        "  sandbox:    gvisor ✓ (strict containers run under it)",
        "              ⚠ emulated",
    ];
    assert_eq!(docker(more), expected);
    let without = docker(json!({"runtimeSandbox": "gvisor", "sandboxFound": false}));
    assert!(
        without[2].starts_with("  sandbox:    gvisor NOT INSTALLED — "),
        "{without:?}"
    );
    assert_eq!(
        docker(json!({"ok": false, "fix": "start Docker"})),
        ["  docker:     start Docker"]
    );
    assert_eq!(docker(json!({"ok": false})), ["  docker:     ✗"]);
}

#[test]
fn each_account_has_a_row() {
    let account = |name: &str, stored| json!({"name": name, "forge": "gitea", "scope": "a/b", "stored": stored, "detail": "no token stored"});
    let accounts = json!([account("work", true), account("home", false)]);
    let auth = json!({"accounts": accounts, "allGood": false, "forges": []});
    let expected = [
        "  tok work:   stored ✓",
        "  tok home:   no token stored",
        "  tok check:  not checked — run with --check-tokens to verify each token against its forge",
    ];
    assert_eq!(added(json!({"auth": auth})), expected);
    let checks = json!([
        {"account": "work", "forge": "gitea", "ok": true, "message": "works"},
        {"account": "home", "forge": "gitea", "ok": false, "message": "401", "fix": "kinhin auth set"},
    ]);
    let expected = [
        "  tok check:  work: works ✓",
        "  tok check:  home: FAILED ✗ — 401",
        "              fix: kinhin auth set",
    ];
    assert_eq!(added(json!({"auth": auth, "tokenChecks": checks}))[2..], expected);
}

#[test]
fn the_room_and_the_webhooks_come_last() {
    let capacity = |fits, ignored| {
        let capacity = json!({
            "bindingConstraint": "memory", "fits": fits, "jobSlots": 3, "maxConcurrent": 2,
            "runnersPerVMIgnored": ignored,
        });
        added(json!({"capacity": capacity}))
    };
    let expected = [
        "  capacity:   up to 2 concurrent VM(s) (binding: memory)",
        "  job slots:  up to 3 concurrent jobs",
    ];
    assert_eq!(capacity(true, false), expected);
    let warned = capacity(false, true);
    assert!(
        warned[2].starts_with("  note: runners_per_vm has no effect here"),
        "{warned:?}"
    );
    assert!(
        warned[3].starts_with("  WARNING: a single VM does not fit"),
        "{warned:?}"
    );

    let pressure = json!({"freeGB": 5, "instanceDiskGB": 10, "reserveGB": 20, "runtime": "docker"});
    let expected = "  WARNING: disk pressure — 5 GB free, a new docker instance needs 10 GB + 20 GB reserve — the fleet \
                    holds spawns";
    assert_eq!(added(json!({"diskPressure": pressure})), [expected]);

    let webhooks = json!([
        {"name": "ops", "endpoint": "https://a.example", "format": "slack", "ok": true, "events": ["disk", "queue"]},
        {"name": "odd", "format": "generic", "ok": true},
        {"name": "new", "format": "generic", "ok": false, "problem": "no token", "fix": "store it"},
    ]);
    let expected = [
        "  alerts:     on ✓ ops → https://a.example (slack) [disk, queue]",
        "  alerts:     on ✓ odd → ? (generic)",
        "  alerts:     ON but new: no token ✗",
        "              store it",
    ];
    let alerts = json!({"enabled": true, "ok": false, "webhooks": webhooks});
    assert_eq!(added(json!({"alerts": alerts})), expected);
}
