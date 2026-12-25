//! `watch`.

use std::sync::Arc;

use serde_json::json;

use crate::live::{Fixed, left_after, screens};
use crate::start::status;
use crate::status::FarFuture;
use crate::world::{Script, World};

#[tokio::test(start_paused = true)]
async fn the_status_is_shown_until_the_user_leaves() {
    let mut busier = status(true, false);
    busier["queueDepth"] = json!(3);
    let answers = [
        ("status", Ok(Some(status(true, false)))),
        ("status", Err("busy")),
        ("status", Ok(Some(busier))),
    ];
    let world = World::with_daemon(&Script::new(&answers));
    let outcome = left_after(&world, 5, &["watch"]).await;
    assert_eq!((outcome.code, outcome.stderr.as_str()), (0, ""));
    let screens = screens(&outcome.stdout);
    assert_eq!(screens.len(), 3, "{outcome:?}");
    assert!(screens[0].starts_with("\nengine:    running\n"), "{}", screens[0]);
    assert!(screens[0].ends_with("\n(refreshing every 2s — Ctrl-C to exit)\n"));
    let refused = "\ndaemon error: daemon rejected the request: busy (retrying every 2s — Ctrl-C to exit)\n";
    assert_eq!(screens[1], refused);
    assert!(screens[2].contains("queue: 3 "), "{}", screens[2]);
}

#[tokio::test(start_paused = true)]
async fn a_daemon_can_come_back() {
    let mut world = World::new();
    world.clock = Arc::new(Fixed(0));
    let outcome = left_after(&world, 3, &["watch"]).await;
    assert_eq!(outcome.code, 0);
    assert_eq!(
        screens(&outcome.stdout),
        ["\ndaemon not running…\n", "\ndaemon not running…\n"]
    );
}

#[tokio::test]
async fn it_needs_a_clock_and_ctrl_c() {
    let mut world = World::new();
    world.is_deaf = true;
    let deaf = world.run(&["watch"]).await;
    assert_eq!((deaf.code, deaf.stdout.as_str()), (1, ""), "{deaf:?}");
    world.is_deaf = false;
    world.clock = Arc::new(FarFuture);
    let lost = world.run(&["watch"]).await;
    assert_eq!((lost.code, lost.stdout.as_str()), (1, ""), "{lost:?}");
}
