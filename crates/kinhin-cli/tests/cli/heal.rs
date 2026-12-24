//! `heal`: `HealCommandTests`.

use std::sync::Arc;

use serde_json::{Value, json};

use crate::status::FarFuture;
use crate::world::{Reply, Script, World};

const NO_DAEMON: &str = "no daemon running; the healing agent runs with the daemon (kinhin daemon install)";

fn event(id: &str, outcome: &str, more: &Value) -> Value {
    let mut event = json!({
        "id": id, "outcome": outcome, "source": "playbook", "detail": "a detail", "createdAt": 0.0, "updatedAt": 1.0,
        "signal": {"kind": "disk_pressure", "detail": "full"},
    });
    event.as_object_mut().unwrap().extend(more.as_object().unwrap().clone());
    event
}

fn world(status: Reply) -> World {
    World::with_daemon(&Script::new(&[("healing_status", status)]))
}

fn found(enabled: bool, automatic: bool, advisor: Option<&str>, events: &[Value]) -> World {
    let mut found = json!({"enabled": enabled, "automatic": automatic, "events": events});
    if let Some(advisor) = advisor {
        found["advisor"] = json!(advisor);
    }
    world(Ok(Some(found)))
}

#[tokio::test]
async fn what_waits_for_the_user_comes_first() {
    let advised = json!({"source": "advisor", "explanation": "the cache is old"});
    let events = [
        event("h-1", "succeeded", &json!({"explanation": "not from a model"})),
        event("h-2", "pending", &advised),
        event("h-3", "surfaced", &json!({"source": "advisor", "explanation": ""})),
        event("h-4", "running", &json!({})),
    ];
    let world = found(true, true, Some("ollama:small"), &events);
    let outcome = world.run(&["heal"]).await;
    assert_eq!((outcome.code, outcome.stderr.as_str()), (1, ""));
    let (text, days) = outcome.stdout.rsplit_once("succeeded ").unwrap();
    let expected = "healing: safe fixes run on their own; ollama:small advises on the rest

waiting for approval (kinhin heal approve ID):
  h-2  a detail
      advisor: the cache is old

needs you (kinhin heal dismiss ID once handled):
  h-3  a detail

recent:
  h-1  ";
    assert_eq!(text, expected);
    assert!(days.ends_with("d ago  a detail\n"), "{days}");

    let document = world.run(&["heal", "--json"]).await.json();
    assert_eq!(
        (&document["daemon"], &document["advisor"]),
        (&json!(true), &json!("ollama:small"))
    );
    assert_eq!(document["events"].as_array().unwrap().len(), 4);
    assert_eq!(document["pending"][0]["createdAt"], "2001-01-01T00:00:00Z");
    assert_eq!(document["surfaced"][0]["id"], "h-3");
    assert_eq!(document.get("message"), None);
    let quiet = world.run(&["heal", "--quiet"]).await;
    assert_eq!((quiet.code, quiet.stdout.as_str()), (1, ""));
}

#[tokio::test]
async fn nothing_to_do_is_good() {
    let outcome = found(true, false, None, &[]).run(&["heal"]).await;
    let expected = "healing: every fix waits for approval; rules only\nnothing to heal\n";
    assert_eq!((outcome.code, outcome.stdout.as_str()), (0, expected));
    let outcome = found(false, false, None, &[]).run(&["heal"]).await;
    let expected = "healing is off (healing.enabled: false in config.yaml)\n";
    assert_eq!((outcome.code, outcome.stdout.as_str()), (0, expected));
}

#[tokio::test]
async fn without_a_daemon_it_exits_with_1() {
    let world = World::new();
    for arguments in [&["heal"][..], &["heal", "approve", "h-1"]] {
        let outcome = world.run(arguments).await;
        assert_eq!((outcome.code, outcome.stdout), (1, format!("{NO_DAEMON}\n")));
    }
    assert_eq!(world.run(&["heal", "-q"]).await.stdout, "");
    let document = |enabled, automatic| {
        json!({
            "automatic": automatic, "daemon": false, "enabled": enabled, "events": [], "message": NO_DAEMON,
            "pending": [], "surfaced": [],
        })
    };
    let outcome = world.run(&["heal", "--json"]).await;
    assert_eq!((outcome.code, outcome.json()), (1, document(true, true)));
    world.write(
        "config.yaml",
        "docker: {image: runner}\nhealing: {enabled: false, auto: none}\n",
    );
    assert_eq!(world.run(&["heal", "--json"]).await.json(), document(false, false));
}

#[tokio::test]
async fn a_decision_goes_to_the_daemon() {
    let daemon = Script::new(&[]);
    let world = World::with_daemon(&daemon);
    let approved = world.run(&["heal", "approve", "h-1"]).await;
    let expected = "approved h-1; it runs in the background — follow it with kinhin heal\n";
    assert_eq!((approved.code, approved.stdout.as_str()), (0, expected));
    let dismissed = world.run(&["heal", "dismiss", "h-2"]).await;
    assert_eq!((dismissed.code, dismissed.stdout.as_str()), (0, "dismissed h-2\n"));
    assert_eq!(daemon.calls(), ["healing_approve", "healing_dismiss"]);

    for (why, code) in [
        ("'h-9' is not a healing event — see `kinhin heal`", 2),
        ("the fleet is stopped", 4),
    ] {
        let world = World::with_daemon(&Script::new(&[("healing_approve", Err(why))]));
        let outcome = world.run(&["heal", "approve", "h-9"]).await;
        assert_eq!((outcome.code, outcome.stderr), (code, format!("kinhin: {why}\n")));
    }
}

#[tokio::test]
async fn what_goes_wrong_has_its_exit_code() {
    assert_eq!(world(Err("no fleet yet")).run(&["heal"]).await.code, 4);
    let mut world = found(true, true, None, &[]);
    world.clock = Arc::new(FarFuture);
    assert_eq!(world.run(&["heal"]).await.code, 1);
    let mut world = World::new();
    world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    assert_eq!(world.run(&["heal", "--json"]).await.code, 1);
}
