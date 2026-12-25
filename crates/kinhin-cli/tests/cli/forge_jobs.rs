//! `requeue` and `skip`.

use serde_json::json;

use crate::world::{Script, World};

#[tokio::test]
async fn the_queued_jobs_of_a_forge_are_requeued_or_skipped() {
    let script = Script::new(&[]);
    let world = World::with_daemon(&script);
    for (command, would, did) in [("requeue", "requeue", "requeued"), ("skip", "skip", "skipped")] {
        // Without `--yes` it only says so.
        let dry = world.run(&[command, "github"]).await;
        let text = format!("would {would} the queued jobs of 'GitHub' (use --yes to confirm)\n");
        assert_eq!((dry.code, dry.stdout), (0, text));
        let done = world.run(&[command, "github", "--yes"]).await;
        assert_eq!(
            (done.code, done.stdout),
            (0, format!("{did} queued jobs for 'GitHub'\n"))
        );
    }
    assert_eq!(script.calls(), ["requeue_queued_jobs", "skip_queued_jobs"]);
    assert_eq!(
        script.requests(),
        [json!({"forge": "github"}), json!({"forge": "github"})]
    );
}

#[tokio::test]
async fn it_says_why_it_cannot() {
    let world = World::new();
    let unknown = world.run(&["skip", "sourcehut", "--yes"]).await;
    assert_eq!(unknown.code, 2);
    let text = "kinhin: unknown forge 'sourcehut'; available: github, ";
    assert!(unknown.stderr.starts_with(text), "{unknown:?}");
    assert!(unknown.stderr.ends_with(", or add one in config first\n"));
    let alone = world.run(&["requeue", "gitea", "--yes"]).await;
    let text = "kinhin: no daemon running; requeue/skip works while a daemon is active\n";
    assert_eq!((alone.code, alone.stderr.as_str()), (4, text));
    let refusing = World::with_daemon(&Script::new(&[("skip_queued_jobs", Err("not now"))]));
    let refused = refusing.run(&["skip", "gitea", "--yes"]).await;
    assert_eq!(refused.code, 4);
    assert!(refused.stderr.contains("not now"), "{refused:?}");
}
