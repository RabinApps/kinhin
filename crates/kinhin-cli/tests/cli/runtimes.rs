//! `runtimes`, on whatever system the tests run. What a Mac shows is tested beside the command.

use kinhin_core::host;
use serde_json::json;

use crate::start::status;
use crate::world::{Script, World};

const CONFIG: &str = "\
# mine
accounts: [{name: hub, forge: github, scope: acme/api}]
docker: {image: runner, cpus: 1, memory_gb: 1, max_slots: 1, platform: linux/amd64}
runtimes: {default: docker, tart: {enabled: false}}
";

fn world() -> World {
    let world = World::new();
    world.write("config.yaml", CONFIG);
    world
}

fn config(world: &World) -> String {
    std::fs::read_to_string(world.support().join("config.yaml")).unwrap()
}

#[tokio::test]
async fn the_runtimes_of_the_config_are_shown() {
    let world = world();
    let text = world.run(&["runtimes", "--no-health"]).await;
    assert_eq!((text.code, text.stderr.as_str()), (0, ""));
    let head = "kinhin runtimes — scope: acme/api (routed fleet)\n\nPools & capacity\n  🐳 Docker (Linux) — cap ";
    assert!(text.stdout.starts_with(head), "{}", text.stdout);
    assert!(text.stdout.contains("    health: (unavailable)\n"), "{}", text.stdout);
    assert!(text.stdout.ends_with("\nUnmatched jobs → docker\n"));
    let quick = world.run(&["runtimes", "--no-health", "--json"]).await.json();
    assert_eq!(
        (&quick["availability"], &quick["defaultRuntime"]),
        (&json!({}), &json!("docker"))
    );
    let looked = world.run(&["runtimes", "--json"]).await.json();
    assert!(looked["availability"]["docker"].is_string(), "{looked}");
    assert_eq!(looked["pools"][0]["health"], looked["availability"]["docker"]);
}

#[tokio::test]
async fn it_needs_a_config() {
    let world = World::new();
    let path = world.support().join("config.yaml");
    let missing = format!("kinhin: no config at {} — run: kinhin config init\n", path.display());
    let route = ["runtimes", "route", "add", "a/b", "docker"];
    for (arguments, code) in [
        (&["runtimes"][..], 3),
        (&route, 2),
        (&["runtimes", "size"], 2),
        (&["runtimes", "size", "docker", "--cpu", "2"], 2),
    ] {
        let outcome = world.run(arguments).await;
        assert_eq!((outcome.code, &outcome.stderr), (code, &missing));
    }
    world.write("config.yaml", "nonsense: 1\n");
    let broken = world.run(&["runtimes", "--json"]).await;
    assert_eq!(broken.code, 3);
    let why = broken.json()["error"].as_str().unwrap().to_owned();
    assert!(why.starts_with("config.yaml can't be used — "), "{why}");
}

/// `RuntimesRouteCommandTests`
#[tokio::test]
async fn a_route_is_added_and_removed() {
    let world = world();
    let added = world.run(&["runtimes", "route", "add", " acme/api ", "docker"]).await;
    let text = "✓ routed acme/api → docker\n  routes: 1\n";
    assert_eq!((added.code, added.stdout.as_str()), (0, text), "{added:?}");
    assert!(config(&world).starts_with("# mine\n"));
    let host = ["runtimes", "route", "add", "acme/api@Build All", "host"];
    let risky = world.run(&host).await;
    let noun = host::OS.noun();
    let why = format!(
        "kinhin: host routes run repo code directly on your {noun}, unisolated. Review the risk, then re-run with \
         --consent\n"
    );
    assert_eq!((risky.code, risky.stderr), (2, why));
    let sure = world.run(&[&host[..], &["--consent"]].concat()).await;
    let text = "✓ routed acme/api@Build All → host\n  routes: 2\n";
    assert_eq!((sure.code, sure.stdout.as_str()), (0, text), "{sure:?}");
    assert!(config(&world).contains("consent: true"), "{}", config(&world));
    for (pattern, rest) in [
        ("acme/api", "1"),
        ("acme/api@Build All", "(none — every job uses the default pool)"),
    ] {
        let removed = world.run(&["runtimes", "route", "remove", pattern]).await;
        let text = format!("✓ removed route {pattern}\n  routes: {rest}\n");
        assert_eq!((removed.code, removed.stdout), (0, text));
    }
}

#[tokio::test]
async fn a_wrong_route_changes_nothing() {
    let world = world();
    world.run(&["runtimes", "route", "add", "a/b", "docker"]).await;
    let before = config(&world);
    for (arguments, why) in [
        (&["add"][..], "missing pattern — e.g. owner/repo for a whole repo, or "),
        (&["remove"], "missing pattern — e.g. "),
        (
            &["add", "@Build", "docker"],
            "workflow routes look like owner/repo@Workflow Name — ",
        ),
        (
            &["add", "a/c@", "docker"],
            "workflow routes look like owner/repo@Workflow Name — ",
        ),
        (
            &["add", "a/c", "nosuch"],
            "unknown or missing runtime 'nosuch' — expected 'tart', ",
        ),
        (&["add", "a/c"], "unknown or missing runtime '' — "),
        (
            &["add", "a/c", "docker", "--consent"],
            "--consent applies to host routes only",
        ),
        (
            &["add", "a/b", "docker"],
            "a route for 'a/b' already exists — remove it first: kinhin runtimes route remove a/b",
        ),
        (&["remove", "a/c"], "no route for 'a/c'"),
        // There is no such section in the config.
        (&["add", "a/c", "appleContainer"], ""),
    ] {
        let outcome = world.run(&[&["runtimes", "route"], arguments].concat()).await;
        assert_eq!((outcome.code, outcome.stdout.as_str()), (2, ""), "{arguments:?}");
        assert!(outcome.stderr.starts_with(&format!("kinhin: {why}")), "{outcome:?}");
    }
    assert_eq!(config(&world), before);
}

#[tokio::test]
async fn a_daemon_hears_of_a_change() {
    let ways = [
        (
            Ok(None),
            "  daemon notified — routing reloaded\n",
            "  daemon notified — config reloaded\n",
            "",
        ),
        (
            Err("busy"),
            "  warning: daemon did not accept the reload — busy\n",
            "",
            "warning: saved, but the daemon did not accept the reload — busy\n",
        ),
    ];
    for (answer, route, size, warning) in ways {
        let script = Script::new(&[("reload_config", answer), ("status", Ok(Some(status(true, false))))]);
        let world = World::with_daemon(&script);
        world.write("config.yaml", CONFIG);
        let routed = world.run(&["runtimes", "route", "add", "a/b", "docker"]).await;
        assert!(routed.stdout.ends_with(&format!("  routes: 1\n{route}")), "{routed:?}");
        let resized = world.run(&["runtimes", "size", "docker", "--cpu", "2"]).await;
        let text = "✓ docker: 2 CPUs\n  running instances keep their size; new ones use this one\n";
        assert_eq!((resized.code, resized.stdout), (0, format!("{text}{size}")));
        assert_eq!(resized.stderr, warning);
        assert_eq!(script.calls(), ["reload_config", "reload_config"]);
        let quiet = world
            .run(&["runtimes", "size", "docker", "--memory", "3", "--json"])
            .await;
        assert_eq!((quiet.code, quiet.stderr.as_str()), (0, warning));
        assert!(!quiet.stdout.contains("notified"), "{quiet:?}");
    }
}

#[tokio::test]
async fn instances_get_another_size() {
    let world = world();
    let line = |cpus, memory| format!("  docker                           {cpus} CPUs, {memory} GB\n");
    assert_eq!(world.run(&["runtimes", "size"]).await.stdout, line(1, 1));
    let both = world
        .run(&["runtimes", "size", "docker", "--cpu", "2", "--memory", "3"])
        .await;
    let text = "✓ docker: 2 CPUs, 3 GB\n  running instances keep their size; new ones use this one\n";
    assert_eq!((both.code, both.stdout.as_str()), (0, text), "{both:?}");
    assert_eq!(world.run(&["runtimes", "size"]).await.stdout, line(2, 3));
    let row = json!({"cpus": 4, "memoryGB": 3, "runtime": "docker"});
    let one = world.run(&["runtimes", "size", "docker", "--cpu", "4", "--json"]).await;
    assert_eq!(one.json(), row);
    assert_eq!(world.run(&["runtimes", "size", "--json"]).await.json(), json!([row]));
    assert!(config(&world).starts_with("# mine\n"));
}

#[tokio::test]
async fn a_wrong_size_changes_nothing() {
    let world = world();
    for (arguments, why) in [
        (&["--cpu", "2"][..], "usage: kinhin runtimes size ["),
        (&["--pool", "big"], "usage: kinhin runtimes size ["),
        (&["docker"], "give the CPUs, the memory, or both"),
        (&["docker", "--cpu", "two"], "--cpu takes a whole number"),
        (&["docker", "--memory", "1.5"], "--memory takes a whole number"),
        (
            &["nosuch"],
            "unknown runtime 'nosuch' — expected tart, appleContainer, docker or hyperV",
        ),
        (&["docker", "--cpu", "0"], ""),
        (&["docker", "--cpu", "-1"], ""),
    ] {
        let outcome = world.run(&[&["runtimes", "size"], arguments].concat()).await;
        assert_eq!((outcome.code, outcome.stdout.as_str()), (2, ""), "{arguments:?}");
        assert!(outcome.stderr.starts_with(&format!("kinhin: {why}")), "{outcome:?}");
    }
    assert_eq!(config(&world), CONFIG);
}
