//! What the tests of the views have in common.

use std::future::pending;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use kinhin_core::clock::Clock;
use tokio::sync::mpsc::unbounded_channel;
use tokio::time::sleep;

use crate::world::{Outcome, World};

/// A clock that stands still, at this many seconds after 2001-01-01, where the dates of the RPC begin.
pub struct Fixed(pub u64);

impl Clock for Fixed {
    fn wall(&self) -> SystemTime {
        UNIX_EPOCH + Duration::from_secs(978_307_200 + self.0)
    }

    fn awake(&self) -> Duration {
        Duration::ZERO
    }

    fn elapsed(&self) -> Duration {
        Duration::ZERO
    }
}

/// Runs a view and presses Ctrl-C after so many seconds. The clock of the test has to be paused.
pub async fn left_after(world: &World, seconds: u64, arguments: &[&str]) -> Outcome {
    let (interrupt, asked) = unbounded_channel();
    *world.interrupts.lock().unwrap() = Some(asked);
    tokio::spawn(async move {
        sleep(Duration::from_secs(seconds)).await;
        // The command can have ended by itself.
        interrupt.send(()).ok();
        // The other end takes a sender that is gone for a mistake.
        pending::<()>().await;
        drop(interrupt);
    });
    world.run(arguments).await
}

/// The views in `text`, each of which begins with an empty screen.
pub fn screens(text: &str) -> Vec<&str> {
    text.split("\u{1b}[2J\u{1b}[H").skip(1).collect()
}
