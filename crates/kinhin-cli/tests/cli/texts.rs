//! The help, wrong command lines and `logs`.

use serde_json::Value;

use crate::world::World;

#[tokio::test]
async fn the_help_says_that_this_is_an_early_version() {
    let world = World::new();
    let help = world.run(&["--help"]).await;
    assert_eq!((help.code, help.stderr.as_str()), (0, ""));
    assert!(
        help.stdout.contains("This is an early version of kinhin in Rust."),
        "{}",
        help.stdout
    );
    for command in [
        "daemon",
        "status",
        "start",
        "stop",
        "pause",
        "resume",
        "logs",
        "doctor",
        "heal",
        "eta",
        "alerts",
        "config",
        "image",
        "issue",
        "reset",
        "setup",
        "telemetry",
        "update",
        "video",
        "workflow",
    ] {
        assert!(help.stdout.contains(&format!("\n  {command} ")), "{command}");
        let own = world.run(&[command, "--help"]).await;
        assert_eq!(own.code, 0);
        assert!(own.stdout.contains(&format!("kinhin {command}")), "{command}");
    }
    for forge in [
        "GitHub",
        "GitLab",
        "Gitea",
        "Forgejo",
        "Buildkite",
        "Azure DevOps",
        "Bitbucket",
    ] {
        assert!(help.stdout.contains(forge), "{forge}");
    }
}

/// `scripts/golden/expected/version.txt`. The app and `install.sh` read it.
#[tokio::test]
async fn the_version_is_printed_as_swift_does() {
    let world = World::new();
    let text = concat!("kinhin ", env!("CARGO_PKG_VERSION"), "\n");
    for word in ["version", "--version", "-v"] {
        let version = world.run(&[word]).await;
        assert_eq!((version.code, version.stdout.as_str()), (0, text), "{word}");
    }
}

/// `ExitCodeTests`: 2, and nothing runs.
#[tokio::test]
async fn a_wrong_command_line_has_the_exit_code_2() {
    let world = World::new();
    for arguments in [
        &["status", "--nope"][..],
        &["nope"],
        &[],
        &["logs", "-n"],
        &["stop", "now"],
        &["daemon", "reinstall"],
        &["daemon", "install", "--force"],
        &["heal", "approve"],
        &["eta", "bogus"],
        &["telemetry", "bogus"],
        &["alerts"],
        &["alerts", "set-token"],
        &["config", "--force", "init"],
        &["reset", "--scope"],
        &["image"],
        &["image", "digest"],
        &["image", "update", "--check", "--apply"],
        &["image", "update", "--image", "ci", "--all"],
        &["image", "list", "--runtime", "podman"],
        &["image", "prepare", "--linux"],
        &["image", "delete"],
        &["update", "--check", "--yes"],
        &["update", "--check", "--restart-daemon"],
        // There is no way back to an older version.
        &["update", "--version", "v0.1.0"],
    ] {
        let outcome = world.run(arguments).await;
        assert_eq!((outcome.code, outcome.stdout.as_str()), (2, ""), "{arguments:?}");
        assert!(outcome.stderr.starts_with("kinhin: "), "{outcome:?}");
    }
    let document = world.run(&["status", "--json", "--nope"]).await;
    assert_eq!(document.code, 2);
    let document = document.json();
    assert_eq!(document["code"], 2);
    assert!(document["error"].as_str().unwrap().contains("--nope"), "{document}");
    assert!(matches!(&document, Value::Object(fields) if fields.len() == 2));
}

/// `SupportBundleTests.testTailKeepsTheNewestLines` and `scripts/golden/expected/logs.txt`.
#[tokio::test]
async fn logs_shows_the_newest_lines_without_credentials() {
    let world = World::new();
    let empty = world.run(&["logs"]).await;
    let folder = world.support().join("logs");
    assert_eq!(
        (empty.code, empty.stdout),
        (0, format!("no log lines yet; logs live at {}\n", folder.display()))
    );

    let mut log = "a line\n\n".repeat(5_002);
    log.push_str("token ghp_0123456789abcdefghijABCDEFGHIJ012345 \u{1b}]0;title\u{7}\n");
    world.write("logs/kinhin.log", &log);
    let cases = [
        ("2", 2),
        ("50", 50),
        ("many", 50),
        ("0", 1),
        ("-3", 1),
        ("99999", 5_000),
    ];
    for (count, lines) in cases {
        let outcome = world.run(&["logs", "-n", count]).await;
        assert_eq!((outcome.code, outcome.stdout.lines().count()), (0, lines), "{count}");
    }
    let newest = world.run(&["logs", "-n", "2"]).await.stdout;
    assert!(newest.starts_with("a line\ntoken "), "{newest}");
    assert!(
        !newest.contains("0123456789abcdef") && !newest.contains('\u{1b}'),
        "{newest}"
    );
}
