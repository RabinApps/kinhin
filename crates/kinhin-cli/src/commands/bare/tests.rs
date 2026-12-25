use serde_json::json;

use super::*;

/// What the doctor says of these checks: whether each is good, what repairs it, and its detail.
fn found(ready: bool, checks: &[(bool, Option<&str>, &str)]) -> DoctorReply {
    let check = |(ok, action, detail): &(bool, Option<&str>, &str)| {
        let mut check = json!({"id": detail, "title": "Docker", "ok": ok, "detail": detail});
        if let Some(action) = action {
            check["action"] = json!(action);
        }
        check
    };
    let checks: Vec<_> = checks.iter().map(check).collect();
    let reply = json!({
        "ready": ready, "blockedTasks": [], "auth": {"accounts": [], "allGood": false, "forges": []},
        "checks": checks, "dockerAvailability": {"installed": true, "supported": true},
        "host": {"arm64": true, "freeDiskGB": 100, "logicalCores": 8, "memoryGB": 32}, "notChecked": [],
    });
    serde_json::from_value(reply).unwrap()
}

/// `BareStatusTests`
#[test]
fn the_first_thing_that_fails_comes_next() {
    let good = (true, None, "it is there");
    let cases = [
        (
            found(
                false,
                &[good, (false, Some("install_docker"), "missing"), (false, None, "x")],
            ),
            false,
            "2 of 3 checks need attention",
            "kinhin setup repair docker\n      Docker: missing",
        ),
        (
            found(false, &[(false, None, "odd")]),
            true,
            "1 of 1 checks need attention",
            "kinhin doctor\n      Docker: odd",
        ),
        (
            found(false, &[good]),
            false,
            "0 of 1 checks need attention",
            "kinhin setup status\n      something outside the checklist needs attention",
        ),
        (
            found(true, &[good]),
            true,
            "ready (1 of 1 checks)",
            "kinhin status\n      the fleet is running",
        ),
        (
            found(true, &[good]),
            false,
            "ready (1 of 1 checks)",
            "kinhin start\n      everything is ready; start the fleet (Ctrl-C to stop)",
        ),
    ];
    for (found, is_running, setup, next) in cases {
        let daemon = if is_running { "running" } else { "not running" };
        let (noun, version) = (host::OS.noun(), VERSION);
        let expected = format!(
            "kinhin {version} — autoscaling CI runners on your {noun}\n\n  setup    {setup}\n  daemon   {daemon}\n\nnext: \
             {next}\n\n`kinhin help` lists every command; `kinhin <command> --help` shows its options."
        );
        assert_eq!(text(&found, is_running), expected);
    }
}

#[test]
fn a_long_reason_has_several_lines() {
    let lines = wrapped(&"four ".repeat(40));
    let lengths: Vec<_> = lines.iter().map(|line| line.chars().count()).collect();
    assert_eq!(lengths, [100, 100, 15]);
    assert_eq!(wrapped(" "), [""; 0]);
}
