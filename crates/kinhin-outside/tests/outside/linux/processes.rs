//! Processes that the tests start themselves, and nobody else's.

use std::time::Duration;

use kinhin_core::os::SystemOs;
use kinhin_outside::linux::processes::{end_sandbox, note_sandbox, sandbox_of};
use kinhin_outside::unix::processes::is_alive;

use crate::unix::processes::Started;
use crate::unix::scratch;

#[tokio::test]
async fn the_sandbox_that_was_noted_ends() {
    let (_folder, layout) = scratch();
    // None was started.
    end_sandbox(&layout).await.unwrap();
    let started = Started::new("sleep 1000 & echo ready; wait");
    let bubblewrap = started.identity();
    let sandbox = sandbox_of(&bubblewrap, Duration::from_secs(10)).await.unwrap();
    note_sandbox(&SystemOs, &layout, &sandbox).unwrap();
    end_sandbox(&layout).await.unwrap();
    assert!(!is_alive(&sandbox));
    assert!(!std::path::Path::new(&layout.sandbox_process()).exists());

    let alone = Started::new("echo ready; read line");
    assert_eq!(sandbox_of(&alone.identity(), Duration::from_millis(30)).await, None);
    // Nobody could end one that is not noted.
    std::fs::remove_dir_all(layout.root()).unwrap();
    note_sandbox(&SystemOs, &layout, &sandbox).unwrap_err();
}
