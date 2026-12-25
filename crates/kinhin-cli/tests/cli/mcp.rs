//! `mcp`. `MCPCommandTests`, with the tools themselves.

use kinhin_core::paths::Platform;
use kinhin_domain::BuildKind;
use serde_json::{Value, json};

use crate::start::status;
use crate::world::{Script, World};

const SERVING: &str = "kinhin mcp: serving 13 tools on stdio (JSON-RPC over stdin/stdout)\n";
const SECRET: &str = "ghp_0123456789abcdefghijABCDEFGHIJ012345";

/// The answers to these lines.
async fn answers(world: &mut World, lines: &[&str]) -> Vec<Value> {
    world.answers = lines.join("\n");
    let outcome = world.run(&["mcp"]).await;
    assert_eq!(outcome.code, 0);
    assert!(outcome.stderr.starts_with(SERVING), "{}", outcome.stderr);
    let answers = outcome.stdout.lines();
    answers.map(|line| serde_json::from_str(line).unwrap()).collect()
}

/// What a tool says, and whether that is an error.
async fn call(world: &mut World, tool: &str, arguments: Value) -> (String, bool) {
    let params = json!({"name": tool, "arguments": arguments});
    let request = json!({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": params});
    let answer = answers(world, &[&request.to_string()]).await.remove(0);
    let result = &answer["result"];
    let text = result["content"][0]["text"].as_str();
    (
        text.unwrap_or_else(|| panic!("{answer}")).to_owned(),
        result["isError"] == true,
    )
}

async fn document(world: &mut World, tool: &str) -> Value {
    let (text, is_error) = call(world, tool, json!({})).await;
    assert!(!is_error, "{text}");
    serde_json::from_str(&text).unwrap()
}

/// The same bytes as Swift: `scripts/golden/expected/mcp.txt`. Only the version is another.
#[tokio::test]
async fn a_client_sees_what_swift_shows_it() {
    let golden = include_str!("../../../../scripts/golden/expected/mcp.txt").replace("\r\n", "\n");
    let (_, rest) = golden.split_once("stdin: ").unwrap();
    let (stdin, rest) = rest.split_once('\n').unwrap();
    let (_, rest) = rest.split_once("--- stdout\n").unwrap();
    let (expected, _) = rest.split_once("--- stderr\n").unwrap();
    let mut world = World::new();
    world.answers = serde_json::from_str(stdin).unwrap();
    let outcome = world.run(&["mcp"]).await;
    assert_eq!((outcome.code, outcome.stderr.as_str()), (0, SERVING));
    let mut found = outcome.stdout.lines();
    let mut expected = expected.lines();
    let [mut ours, mut theirs] = [&mut found, &mut expected].map(|lines| {
        let line = lines.next().unwrap();
        serde_json::from_str::<Value>(line).unwrap()
    });
    assert_eq!(ours["result"]["serverInfo"]["version"], env!("CARGO_PKG_VERSION"));
    for answer in [&mut ours, &mut theirs] {
        answer["result"]["serverInfo"]["version"].take();
    }
    assert_eq!(ours, theirs);
    let (found, expected): (Vec<_>, Vec<_>) = (found.collect(), expected.collect());
    assert_eq!(found, expected);
}

#[tokio::test]
async fn a_client_can_name_no_version() {
    let line = r#"{"jsonrpc":"2.0","id":"a","method":"initialize"}"#;
    let answer = answers(&mut World::new(), &[line]).await.remove(0);
    assert_eq!(
        (&answer["id"], &answer["result"]["protocolVersion"]),
        (&json!("a"), &json!("2025-06-18"))
    );
}

#[tokio::test]
async fn a_wrong_message_gets_an_error() {
    let deep = "[".repeat(200_000) + &"]".repeat(200_000);
    let flat = format!(r#"{{"id":1.5,"method":"ping","x":"\"{}\\"}}"#, "[{".repeat(200));
    let long = format!(r#"{{"id":1,"method":"{} \u001b[2J{SECRET}"}}"#, "x".repeat(1_000));
    let huge = "x".repeat(4 * 1024 * 1024 + 1);
    let cases = [
        // Neither an empty line nor a notification gets an answer.
        ("", None),
        ("   ", None),
        (r#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#, None),
        (r#"{"id":null,"method":"ping"}"#, None),
        ("{not json", Some((-32_700, json!(null)))),
        ("[]", Some((-32_600, json!(null)))),
        (r#"[{"id":1,"method":"ping"}]"#, Some((-32_600, json!(null)))),
        (r#"{"id":1}"#, Some((-32_600, json!(1)))),
        (r#"{"id":{"a":1}}"#, Some((-32_600, json!(null)))),
        (r#"{"id":[1],"method":"ping"}"#, Some((-32_600, json!(null)))),
        (r#"{"id":true,"method":"ping"}"#, Some((-32_600, json!(null)))),
        (&deep, Some((-32_600, json!(null)))),
        (&huge, Some((-32_600, json!(null)))),
        (&long, Some((-32_601, json!(1)))),
        (r#"{"id":7,"method":"resources/list"}"#, Some((-32_601, json!(7)))),
        (r#"{"id":6,"method":"tools/call"}"#, Some((-32_602, json!(6)))),
        (
            r#"{"id":6,"method":"tools/call","params":{}}"#,
            Some((-32_602, json!(6))),
        ),
        (
            r#"{"id":6,"method":"tools/call","params":{"name":"status","arguments":[]}}"#,
            Some((-32_602, json!(6))),
        ),
    ];
    let lines: Vec<_> = cases.iter().map(|(line, _)| *line).chain([flat.as_str()]).collect();
    let mut found = answers(&mut World::new(), &lines).await;
    assert_eq!(found.pop().unwrap(), json!({"jsonrpc": "2.0", "id": 1.5, "result": {}}));
    let expected: Vec<_> = cases.into_iter().filter_map(|(_, expected)| expected).collect();
    let codes: Vec<_> = found
        .iter()
        .map(|answer| (answer["error"]["code"].as_i64().unwrap(), answer["id"].clone()))
        .collect();
    assert_eq!(codes, expected);
    let text = json!(found).to_string();
    assert!(!text.contains(SECRET) && !text.contains("\\u001b"));
}

#[tokio::test]
async fn the_reading_tools_answer_with_the_documents_of_the_commands() {
    let mut fleet = status(true, false);
    fleet["queuedJobs"] = json!([{"name": format!("evil \u{1b}[31m{SECRET}"), "forge": "github"}]);
    fleet["records"] = json!([{"id": "vm-1", "phase": "busy", "createdAt": 0.0, "updatedAt": 0.0}]);
    let mut world = World::with_daemon(&Script::new(&[("status", Ok(Some(fleet)))]));
    world.write("logs/kinhin.log", &format!("one\ntoken {SECRET}\n"));
    world.write(
        "config.yaml",
        "docker: {image: runner}\nruntimes: {default: docker, tart: {enabled: false}}\n",
    );
    let fleet = document(&mut world, "status").await;
    assert_eq!(
        (&fleet["daemonRunning"], &fleet["fleet"]["running"]),
        (&json!(true), &json!(true))
    );
    let jobs = document(&mut world, "jobs").await;
    let name = jobs["jobs"]["queued"][0]["name"].as_str().unwrap();
    assert!(name.starts_with("evil ") && !name.contains(SECRET), "{name}");
    assert_eq!(document(&mut world, "pipeline").await, json!([{"vm": "vm-1"}]));
    let logs = document(&mut world, "logs").await;
    assert_eq!((&logs["count"], &logs["lines"][0]), (&json!(2), &json!("one")));
    assert!(!logs.to_string().contains(SECRET), "{logs}");
    assert!(document(&mut world, "doctor").await["checks"].is_array());
    assert!(document(&mut world, "setup_status").await["ready"].is_boolean());
    assert!(document(&mut world, "auth_status").await.is_object());
    let runtimes = document(&mut world, "runtimes").await;
    assert!(runtimes["availability"]["docker"].is_string(), "{runtimes}");
    let (quick, _) = call(&mut world, "runtimes", json!({"noHealth": true})).await;
    assert!(quick.contains(r#""availability": {}"#), "{quick}");
}

/// Each tool answers what its command prints with `--json`.
#[tokio::test]
async fn a_tool_and_its_command_agree() {
    let mut world = World::new();
    for (tool, command) in [
        ("status", &["status", "--json"][..]),
        ("jobs", &["jobs", "--json"]),
        ("setup_status", &["setup", "status", "--json"]),
        ("heal_status", &["heal", "--json"]),
    ] {
        let printed = world.run(command).await.json();
        assert_eq!(document(&mut world, tool).await, printed, "{tool}");
    }
}

#[tokio::test]
async fn the_fleet_is_paused_resumed_and_stopped() {
    let answers = [
        ("status", Ok(Some(status(true, false)))),
        ("status", Ok(Some(status(true, false)))),
        ("status", Ok(Some(status(true, true)))),
    ];
    for tool in ["pause", "resume", "stop"] {
        let script = Script::new(&answers);
        let mut world = World::with_daemon(&script);
        let (text, is_error) = call(&mut world, tool, json!({})).await;
        let message: Value = serde_json::from_str(&text).unwrap();
        assert!(!is_error && message["message"].is_string(), "{text}");
        assert!(script.calls().contains(&tool.to_owned()), "{:?}", script.calls());
        // Without a daemon there is nothing to stop, which is what was asked for.
        let (text, is_error) = call(&mut World::new(), tool, json!({})).await;
        assert_eq!(is_error, tool != "stop", "{text}");
        let mut refusing = World::with_daemon(&Script::new(&[(tool, Err("busy \u{1b}[31m")), ("status", Err("busy"))]));
        let (text, is_error) = call(&mut refusing, tool, json!({})).await;
        assert!(is_error && text.contains("busy") && !text.contains('\u{1b}'), "{text}");
    }
}

/// `testArgumentTypeConfusionIsAnInBandErrorNotACrash`
#[tokio::test]
async fn an_argument_of_another_kind_is_an_error() {
    let mut world = World::new();
    for limit in [
        "\"5\"",
        "5.5",
        "1e300",
        "-1e300",
        "true",
        "null",
        "[1]",
        "{\"a\":1}",
        "9223372036854775808",
    ] {
        let limit: Value = serde_json::from_str(limit).unwrap();
        let answer = call(&mut world, "logs", json!({"limit": limit})).await;
        assert_eq!(answer, ("'limit' must be an integer".to_owned(), true), "{limit}");
    }
    for (tool, arguments, why) in [
        ("runtimes", json!({"noHealth": 1}), "'noHealth' must be a boolean"),
        ("pipeline", json!({"vm": 1}), "'vm' must be a string"),
        ("pipeline", json!({"job": null}), "'job' must be a string"),
        (
            "pipeline",
            json!({}),
            "no daemon running; pipelines are read from a running daemon (kinhin daemon install)",
        ),
    ] {
        assert_eq!(call(&mut world, tool, arguments).await, (why.to_owned(), true));
    }
    let mut world = World::with_daemon(&Script::new(&[("status", Ok(Some(status(true, false))))]));
    let named = json!({"vm": "a\u{1b}[2Jb\u{9b}"});
    let (text, is_error) = call(&mut world, "pipeline", named).await;
    assert!(is_error && text.starts_with("no VM 'a"), "{text}");
    assert!(!text.contains(['\u{1b}', '\u{9b}']), "{text}");
}

#[tokio::test]
async fn the_log_is_never_longer_than_what_was_asked_for() {
    let mut world = World::new();
    world.write("logs/kinhin.log", &"a line\n".repeat(6_000));
    for (limit, count) in [
        (json!({}), 50),
        (json!({"limit": 3}), 3),
        (json!({"limit": 3.0}), 3),
        (json!({"limit": -4}), 1),
        (json!({"limit": 99_999}), 5_000),
    ] {
        let (text, _) = call(&mut world, "logs", limit).await;
        let logs: Value = serde_json::from_str(&text).unwrap();
        assert_eq!(
            (&logs["count"], logs["lines"].as_array().unwrap().len()),
            (&json!(count), count)
        );
    }
}

#[tokio::test]
async fn a_daemon_that_refuses_is_an_error_of_the_tool() {
    let healing = json!({"enabled": true, "automatic": true, "events": []});
    let replies = [("healing_status", Ok(Some(healing))), ("status", Err("busy"))];
    let mut world = World::with_daemon(&Script::new(&replies));
    let found = document(&mut world, "heal_status").await;
    assert_eq!((&found["daemon"], &found["enabled"]), (&json!(true), &json!(true)));
    let line = r#"{"id":1,"method":"tools/call","params":{"name":"status"}}"#;
    let refused = &answers(&mut world, &[line]).await[0];
    assert_eq!(refused["result"]["isError"], true);
    let mut refusing = World::with_daemon(&Script::new(&[("healing_status", Err("busy"))]));
    let (text, is_error) = call(&mut refusing, "heal_status", json!({})).await;
    assert!(is_error && text.contains("busy"), "{text}");
}

/// What a tool cannot do is told to the model, and is no error of the protocol.
#[tokio::test]
async fn a_tool_that_fails_says_why() {
    let mut world = World::new();
    world.write("config.yaml", "nonsense: 1\n");
    let (text, is_error) = call(&mut world, "runtimes", json!({})).await;
    assert!(is_error && text.starts_with("config.yaml can't be used — "), "{text}");
    world.clock = std::sync::Arc::new(crate::status::FarFuture);
    let (text, is_error) = call(&mut world, "status", json!({})).await;
    assert!(
        is_error && text.starts_with("the clock of this machine is wrong"),
        "{text}"
    );
}

#[tokio::test]
async fn the_daemon_is_installed_as_the_command_does() {
    let on = |platform, build| World {
        platform,
        build,
        ..World::new()
    };
    let mut linux = on(Platform::Linux, BuildKind::Release);
    let done = document(&mut linux, "daemon_install").await;
    assert_eq!(done, json!({"message": "daemon installed and started"}));
    assert!(
        linux
            .folder
            .path()
            .join("home/.config/systemd/user/kinhin.service")
            .exists()
    );
    let why = "refusing to install a systemd user unit for a debug build";
    for (mut world, why) in [
        (on(Platform::Linux, BuildKind::Debug), why),
        (
            on(Platform::Windows, BuildKind::Release),
            "kinhin cannot run as a service on Windows yet",
        ),
    ] {
        let (text, is_error) = call(&mut world, "daemon_install", json!({})).await;
        assert!(is_error && text.starts_with(why), "{text}");
    }
    linux
        .runner
        .on("restart", [kinhin_testkit::command::Reply::fails(1, "Unit not found.")]);
    let (text, is_error) = call(&mut linux, "daemon_install", json!({})).await;
    assert!(is_error && text.contains("Unit not found."), "{text}");
}

#[tokio::test]
async fn it_does_not_start_without_what_masks_tokens() {
    let mut world = World::new();
    world.redactor = || Err(regex::Error::Syntax("no such class".to_owned()));
    let outcome = world.run(&["mcp"]).await;
    assert_eq!((outcome.code, outcome.stdout.as_str()), (1, ""));
}
