//! `stop`, `pause` and `resume`: `RunControlTests` and `scripts/golden/expected/{no-daemon,daemon-control}.txt`.

use serde_json::json;

use crate::world::{Script, World};

const NOTHING_TO_STOP: &str = "no daemon running; nothing to stop (if `kinhin start` runs elsewhere, Ctrl-C it there)";
const NOTHING_TO_PAUSE: &str = "no daemon running; pause/resume works while a daemon is active";

#[tokio::test]
async fn without_a_daemon_the_exit_code_is_1() {
    let world = World::new();
    for (action, message) in [
        ("stop", NOTHING_TO_STOP),
        ("pause", NOTHING_TO_PAUSE),
        ("resume", NOTHING_TO_PAUSE),
    ] {
        let text = world.run(&[action]).await;
        assert_eq!((text.code, text.stdout), (1, format!("{message}\n")));
        let document = world.run(&[action, "--json"]).await;
        assert_eq!(document.code, 1);
        assert_eq!(
            document.json(),
            json!({"action": action, "message": message, "ok": false})
        );
        for quiet in ["--quiet", "-q"] {
            let nothing = world.run(&[action, quiet]).await;
            assert_eq!(
                (nothing.code, nothing.stdout, nothing.stderr),
                (1, String::new(), String::new())
            );
        }
    }
}

#[tokio::test]
async fn the_daemon_does_it() {
    let daemon = Script::new(&[]);
    let world = World::with_daemon(&daemon);
    for (action, message) in [
        ("stop", "daemon fleet stopped"),
        ("pause", "fleet paused"),
        ("resume", "fleet resumed"),
    ] {
        let text = world.run(&[action]).await;
        assert_eq!((text.code, text.stdout), (0, format!("{message}\n")));
        let document = world.run(&[action, "--json"]).await;
        assert_eq!(document.code, 0);
        assert_eq!(
            document.json(),
            json!({"action": action, "message": message, "ok": true})
        );
    }
    assert_eq!(daemon.calls(), ["stop", "stop", "pause", "pause", "resume", "resume"]);
}

#[tokio::test]
async fn a_refusal_has_the_exit_code_4() {
    let daemon = Script::new(&[("pause", Err("not now")), ("stop", Ok(None))]);
    let world = World::with_daemon(&daemon);
    let text = world.run(&["pause"]).await;
    assert_eq!(
        (text.code, text.stdout, text.stderr),
        (4, String::new(), "kinhin: not now\n".to_owned())
    );
    let document = world.run(&["pause", "--json"]).await;
    assert_eq!(document.code, 4);
    assert_eq!(document.json(), json!({"code": 4, "error": "not now"}));
}
