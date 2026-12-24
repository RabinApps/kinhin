//! `FleetStatusFormatterTests`.

use serde_json::{Value, json};

use super::*;

const NOW: f64 = 800_000_000.0;

/// The report of a status with these fields besides the ones every status has.
fn lines(fields: &Value) -> String {
    let mut status = json!({
        "running": true, "paused": false, "queueDepth": 0, "desired": 0, "capacityCap": 0, "jobCapacity": 0,
        "records": [], "updatedAt": NOW,
    });
    for (name, value) in fields.as_object().unwrap() {
        status[name] = value.clone();
    }
    let status: FleetStatus = serde_json::from_value(status).unwrap();
    report(&status, Timestamp::from_reference_seconds(NOW).unwrap())
}

/// The line of an instance that has run for 90 seconds.
fn instance(fields: &Value) -> String {
    let mut record = json!({"id": "vm", "phase": "busy", "createdAt": NOW - 90.5, "updatedAt": NOW});
    for (name, value) in fields.as_object().unwrap() {
        record[name] = value.clone();
    }
    let text = lines(&json!({"records": [record]}));
    text.split_once("VMs:\n").unwrap().1.to_owned()
}

#[test]
fn a_status_with_nothing_special_has_these_lines() {
    let slots = "job slots: 4 concurrent jobs (VM cap × runners_per_vm, where isolation allows it)";
    let expected = format!(
        "engine:    stopped\nrepo:      (see config)   queue: 3   desired: 2   capacity cap: 4\n{slots}\nno VMs"
    );
    let fields = json!({"running": false, "queueDepth": 3, "desired": 2, "capacityCap": 4, "jobCapacity": 4});
    assert_eq!(lines(&fields), expected);
}

#[test]
fn each_line_is_there_when_it_says_something() {
    let paused = json!({"paused": true, "autoResume": true});
    let cadence = json!({"paused": true, "autoResume": true, "pollInterval": 20});
    let api = |reset: f64| json!({"pollSlowdown": "API budget low", "rateLimitResetAt": reset});
    let host = |cpu: Value| json!({"host": {"cpuPercent": cpu, "memoryUsedGB": 21.04, "memoryTotalGB": 63.9}});
    let shown = [
        (json!({}), "engine:    running"),
        (json!({"paused": true}), "engine:    paused"),
        (json!({"running": false, "paused": true}), "engine:    stopped"),
        (
            json!({"draining": true}),
            "draining:  no new instances or task runs while a restart waits (`kinhin resume` lifts it)",
        ),
        (json!({"runningTasks": 2}), "tasks:     2 running"),
        (
            paused,
            "auto-resume: on — the fleet releases itself when the queue is empty",
        ),
        (
            cadence,
            "auto-resume: on — re-checks the queue every 20s and resumes once it's empty",
        ),
        (
            json!({"queuePolledAt": NOW - 5.5, "pollInterval": 20}),
            "queue age:  5s old",
        ),
        (
            json!({"queuePolledAt": NOW - 25.0, "pollInterval": 20}),
            "queue age:  25s old (stale — a forge poll failed or the engine is stopped)",
        ),
        (
            json!({"queuePolledAt": NOW - 25.0, "pollInterval": 20, "currentPollInterval": 60, "pollSlowdown": "idle"}),
            "queue age:  25s old · checking every 60s (idle)",
        ),
        // The clocks disagree.
        (json!({"queuePolledAt": NOW + 9.0}), "queue age:  0s old"),
        (host(json!(33.6)), "host:      CPU 34% · RAM 21.0/64 GB"),
        (host(Value::Null), "host:      RAM 21.0/64 GB"),
        (
            api(NOW + 60.0),
            "rate limit: forge API budget is running low; polling is slowed until it resets at 06:14 UTC",
        ),
        (
            json!({"queueDepth": 5, "queueByRepo": {"acme/api": 1, "acme/web": 3, "acme/app": 1}}),
            "queue by repo: acme/web ×3, acme/api ×1, acme/app ×1",
        ),
        (
            json!({"queueByRepo": {"a/a": 0, "a/b": 0}}),
            "queue by repo: a/a ×0, a/b ×0",
        ),
        (
            json!({"lastError": "github unreachable"}),
            "last error: github unreachable",
        ),
    ];
    for (fields, expected) in shown {
        let text = lines(&fields);
        assert!(text.lines().any(|line| line == expected), "{expected}\n{text}");
    }
    let hidden = [
        (
            json!({"draining": false, "runningTasks": 0, "autoResume": true}),
            ["draining", "tasks:", "auto-resume"],
        ),
        (
            json!({"paused": true, "autoResume": false}),
            ["auto-resume", "queue age", "last error"],
        ),
        (api(NOW - 1.0), ["rate limit"; 3]),
        (
            json!({"pollSlowdown": "idle", "rateLimitResetAt": NOW + 60.0}),
            ["rate limit"; 3],
        ),
        (
            json!({"queueByRepo": {"a/a": 0}, "runningByRepo": {"a/a": 1}}),
            ["by repo"; 3],
        ),
        (
            json!({"queueDepth": 1, "queueByRepo": {}, "runningByRepo": {}}),
            ["by repo"; 3],
        ),
    ];
    for (fields, absent) in hidden {
        let text = lines(&fields);
        assert!(absent.iter().all(|absent| !text.contains(absent)), "{text}");
    }
}

#[test]
fn jobs_are_counted_by_repository_while_an_instance_is_active() {
    let record = |phase: &str| json!({"id": "vm", "phase": phase, "createdAt": NOW, "updatedAt": NOW});
    let with = |phase: &str| lines(&json!({"records": [record(phase)], "runningByRepo": {"a/a": 1}}));
    assert!(with("busy").contains("running by repo: a/a ×1"));
    assert!(!with("deleting").contains("running by repo"));
    assert!(!with("failed").contains("running by repo"));
}

#[test]
fn an_instance_has_one_line() {
    let stamp = |runner: &str, job: &str| json!({"runner": runner, "job": job});
    let usage = |fields: Value| json!({"usage": fields});
    let cases = [
        (json!({}), ""),
        (
            json!({"platform": "gitea", "ip": "10.0.0.2", "pool": "big"}),
            " [gitea]  ip=10.0.0.2  pool=big|",
        ),
        (json!({"platform": "github"}), ""),
        (
            json!({"job": "build", "repos": ["a/a", "a/b"]}),
            "  job=build  repos=a/a,a/b",
        ),
        (json!({"repos": []}), ""),
        (json!({"runningJobs": [stamp("r1", "one")], "job": "old"}), "  job=one"),
        (
            json!({"runningJobs": [stamp("r1", "one"), stamp("r2", "two")]}),
            "  jobs=r1:one,r2:two",
        ),
        (json!({"unattributedReason": "no name"}), "  job unknown: no name"),
        (
            usage(json!({"cpuPercent": 120.4, "memoryUsedMB": 3_277, "memoryLimitMB": 8_192})),
            "  CPU 120% · RAM 3.2/8 GB",
        ),
        (
            usage(json!({"memoryUsedMB": 512, "memoryLimitMB": 1_536})),
            "  RAM 0.5/1.5 GB",
        ),
        (usage(json!({"memoryUsedMB": 512, "memoryLimitMB": 0})), "  RAM 0.5 GB"),
        (usage(json!({})), ""),
        (
            json!({"error": "é".repeat(130)}),
            &format!("  error={}", "é".repeat(120)),
        ),
    ];
    for (fields, expected) in cases {
        // What stands before the uptime ends with a `|` here.
        let (before, after) = expected.split_once('|').unwrap_or(("", expected));
        assert_eq!(
            instance(&fields),
            format!("  vm  busy{before}  up=90s{after}"),
            "{fields}"
        );
    }
}
