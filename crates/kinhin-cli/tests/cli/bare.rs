//! `kinhin` without a command.

use crate::start::status;
use crate::world::{Script, World};

#[tokio::test]
async fn it_says_what_to_do_next() {
    let world = World::new();
    let nothing = world.run(&[]).await;
    assert_eq!((nothing.code, nothing.stderr.as_str()), (0, ""));
    assert!(nothing.stdout.starts_with("kinhin "), "{}", nothing.stdout);
    assert!(
        nothing.stdout.contains("\n  daemon   not running\n\nnext: kinhin "),
        "{}",
        nothing.stdout
    );
    // It only looks.
    assert!(!world.support().exists());

    let world = World::with_daemon(&Script::new(&[("status", Ok(Some(status(true, false))))]));
    let running = world.run(&[]).await;
    assert!(running.stdout.contains("\n  daemon   running\n"), "{}", running.stdout);
}

#[tokio::test]
async fn nothing_looks_around_without_what_masks_tokens() {
    let mut world = World::new();
    world.redactor = || Err(regex::Error::Syntax("no such class".to_owned()));
    for command in [&[][..], &["runtimes"]] {
        let outcome = world.run(command).await;
        assert_eq!((outcome.code, outcome.stdout.as_str()), (1, ""));
    }
}
