//! `issue` and `doctor --bundle`: `IssueCommandTests` and `SupportBundleTests`.

use std::fs;

use kinhin_core::paths::Platform;
use kinhin_testkit::command::Reply;
use serde_json::json;

use crate::world::World;

const PAGE: &str = "https://github.com/RabinApps/kinhin/issues/new/choose";

#[tokio::test]
async fn the_page_for_a_report_is_opened_or_shown() {
    let mut world = World::new();
    let shown = world.run(&["issue", "--print"]).await;
    assert_eq!((shown.code, shown.stdout), (0, format!("{PAGE}\n")));
    assert_eq!(
        world.run(&["issue", "--print", "--json"]).await.json(),
        json!({"url": PAGE})
    );
    let failed = format!("Could not open a browser. Submit an issue at:\n{PAGE}\n");
    // A Linux without a desktop.
    world.platform = Platform::Linux;
    assert_eq!(world.run(&["issue"]).await.stdout, failed);
    assert!(world.runner.calls().is_empty());

    world.set("DISPLAY", ":0");
    world.runner.on(PAGE, [Reply::says(""), Reply::fails(3, "no browser")]);
    assert_eq!(world.run(&["issue"]).await.stdout, format!("Opened {PAGE}\n"));
    let refused = world.run(&["issue"]).await;
    assert_eq!((refused.code, refused.stdout), (0, failed));
    world.platform = Platform::MacOs;
    world.run(&["issue"]).await;
    world.platform = Platform::Windows;
    world.run(&["issue"]).await;
    world.set("SystemRoot", "D:/Windows");
    world.run(&["issue"]).await;
    let calls = world.runner.calls();
    let programs: Vec<_> = calls.iter().map(|call| call[0].replace('\\', "/")).collect();
    let windows = ["C:/Windows/System32/rundll32.exe", "D:/Windows/System32/rundll32.exe"];
    assert_eq!(
        programs,
        ["xdg-open", "xdg-open", "/usr/bin/open", windows[0], windows[1]]
    );
    assert_eq!(calls[4][1..], ["url.dll,FileProtocolHandler", PAGE]);
}

/// Put together here, so that no scanner takes them for real ones.
fn credentials() -> [(String, &'static str); 5] {
    [
        (
            format!("ghp_{}", "abcdefghijklmnopqrstuvwxyz0123456789"),
            "abcdefghijklmnop",
        ),
        ("https://user:hunter2hunter2@git.example/x".to_owned(), "hunter2hunter2"),
        ("Authorization: token s3cr3tvalue123".to_owned(), "s3cr3tvalue123"),
        (
            format!(
                "https://hooks.slack.com/services/{}",
                "T000AAAA/B000BBBB/XXXXsecretXXXX1234"
            ),
            "XXXXsecret",
        ),
        (
            "-----BEGIN RSA PRIVATE KEY-----\nMIIEowsecretbody\nmoreBody123\n-----END RSA PRIVATE KEY-----".to_owned(),
            "moreBody123",
        ),
    ]
}

#[tokio::test]
async fn a_bundle_has_all_parts_and_no_credentials() {
    let mut world = World::new();
    let nowhere = world.folder.path().join("docker").display().to_string();
    world.set("KINHIN_DOCKER_PATH", &nowhere);
    let secrets = credentials().map(|(text, _)| text).join("\n");
    world.write("config.yaml", &secrets);
    let lines: Vec<_> = (1..=400).map(|line| format!("line {line}\n")).collect();
    world.write("logs/kinhin.log", &format!("{}\n{secrets}\n", lines.join("\n")));

    let done = world.run(&["doctor", "--bundle", "report.txt"]).await;
    assert_eq!((done.code, done.stderr.as_str()), (0, ""));
    let file = world.folder.path().join("report.txt");
    let said = format!(
        "wrote {} — review it, then attach it to your issue (tokens are redacted)\n",
        file.display()
    );
    assert_eq!(done.stdout, said);
    let text = fs::read_to_string(&file).unwrap();
    for part in [
        "kinhin =====\nversion ",
        "doctor =====\n",
        "config.yaml =====\n",
        "log (last 300 lines) =====\nline ",
    ] {
        assert!(text.contains(&format!("===== {part}")), "{part}: {text}");
    }
    for (_, secret) in credentials() {
        assert!(!text.contains(secret), "{secret}: {text}");
    }
    assert!(
        text.contains("\nline 400\n") && !text.contains("\nline 100\n"),
        "{text}"
    );
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        assert_eq!(fs::metadata(&file).unwrap().permissions().mode() & 0o777, 0o600);
    }
}

/// A machine where nothing is set up yet, and one where the doctor itself cannot work.
#[tokio::test]
async fn a_bundle_is_written_whatever_is_missing() {
    let mut world = World::new();
    let nowhere = world.folder.path().join("docker").display().to_string();
    world.set("KINHIN_DOCKER_PATH", &nowhere);
    assert_eq!(world.run(&["doctor", "--bundle"]).await.code, 0);
    let names = fs::read_dir(world.folder.path()).unwrap();
    let names = names.map(|entry| entry.unwrap().file_name().into_string().unwrap());
    let name = names
        .into_iter()
        .find(|name| name.starts_with("kinhin-support-"))
        .unwrap();
    assert!(name.ends_with("Z.txt") && !name.contains(':'), "{name}");
    let text = fs::read_to_string(world.folder.path().join(name)).unwrap();
    assert!(
        text.contains("(no config file)") && text.ends_with("(no log file yet)\n"),
        "{text}"
    );
    assert!(text.contains("=====\nkinhin doctor\n"), "{text}");

    let refused = world.run(&["doctor", "--bundle", "nowhere/report.txt"]).await;
    assert_eq!((refused.code, refused.stdout.as_str()), (4, ""));
    assert!(
        refused.stderr.starts_with("kinhin: could not write "),
        "{}",
        refused.stderr
    );
    let both = world.run(&["doctor", "--bundle", "--quiet"]).await;
    assert_eq!(both.code, 2);
    world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    assert_eq!(world.run(&["doctor", "--bundle"]).await.code, 1);
    // Nothing is written that could not be masked.
    world.redactor = || Err(regex::Error::Syntax("no such class".to_owned()));
    let refused = world.run(&["doctor", "--bundle", "open.txt"]).await;
    assert!(refused.stderr.contains("cannot mask credentials"), "{}", refused.stderr);
    assert!(!world.folder.path().join("open.txt").exists());
}
