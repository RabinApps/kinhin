//! A forge that makes each runner with a token of its own, as GitLab. `GitLabForgeTests`, the engine round trips.

use std::sync::atomic::Ordering;

use kinhin_domain::{Redactor as _, VmPhase};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, Setup, World};

scenarios!(
    each_runner_gets_the_token_it_was_made_with,
    runners_that_never_started_are_removed,
);

async fn started(setup: Setup) -> World {
    let world = setup.build();
    world.forge().deregisters.store(true, Ordering::SeqCst);
    world.forge().makes_runners.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world
}

// testEngineDeletesAStrictRunnerAfterItsJob
async fn each_runner_gets_the_token_it_was_made_with(mode: Mode) {
    let world = started(Setup::new(mode).config("max_runners: 1\nlabels: [big]")).await;
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    assert_eq!(world.forge().runner_names(), [name.as_str()]);
    let scripts = world.docker().scripts();
    let (_, token) = scripts[0]
        .split_once(" with  ")
        .expect("no shared token, and one of its own");
    // With the labels of the pool, not those of the account.
    assert!(token.starts_with(&format!("own-{name}-big+")), "{token}");
    assert!(token.contains("+kinhin-docker"), "{token}");
    let masked = world.redactor().redact(&format!("the server refused {token}"));
    assert!(!masked.contains(token), "{masked}");

    world.engine.pause();
    world.forge().retire(&name);
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
}

/// The forge made them before the script failed, and no guest will ever use them.
async fn runners_that_never_started_are_removed(mode: Mode) {
    for is_made in [false, true] {
        let world = started(Setup::new(mode).config("isolation: shared\nmax_runners: 1")).await;
        if is_made {
            let step = RuntimeOperation::ExecRegistration;
            world
                .docker()
                .control()
                .fail_next(step, || FakeError::new("it broke").into());
        } else {
            world
                .forge()
                .control()
                .fail_next(ForgeOperation::MintToken, || FakeError::new("it broke").into());
        }
        world.forge().queue(1);
        let name = world.until_one(VmPhase::Ready).await;
        assert!(world.logged("deleting instance (failed: it broke)"));
        assert_eq!(world.forge().runner_names(), [name]);
        world.stop_clean().await;
    }
}
