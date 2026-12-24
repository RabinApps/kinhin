//! What is left of a run, however it ends.

use std::fs;
use std::path::Path;

use kinhin_features::tasks::{Executor, SandboxExecutor};
use tokio_util::sync::CancellationToken;

use crate::world::{World, attempt, finish, finish_with, is_alive, secret, unique};

/// Starts processes that leave the group and the session of the script, and that do not end when they are asked to.
fn detach(marker: &str) -> String {
    format!(
        "for i in 1 2 3; do (setsid bash -c 'trap \"\" TERM HUP INT; exec -a {marker} sleep 300' >/dev/null 2>&1 &); done
         for i in 1 2 3 4 5 6 7 8 9; do [ $(pgrep -cf {marker}) -ge 3 ] && break; sleep 0.2; done"
    )
}

fn socket_folder(world: &World, run: &str) -> bool {
    let settings = fs::read_to_string(world.run_folder(run).join("srt.json")).unwrap();
    let start = settings.find("/tmp/kinhin-").unwrap();
    let path: String = settings[start..].chars().take_while(|letter| *letter != '"').collect();
    Path::new(&path).exists()
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn nothing_outlives_a_run_that_ends() {
    let world = World::new().await;
    let marker = unique("orphan");
    // The control: outside they do.
    world.outside(&detach(&marker));
    assert!(is_alive(&marker));
    world.outside(&format!("pkill -KILL -f {marker}"));
    let marker = unique("orphan");
    let execution = world.start(attempt("ends", &detach(&marker))).await.unwrap();
    assert!(socket_folder(&world, "ends"));
    let settings = fs::read_to_string(world.run_folder("ends/srt.json")).unwrap();
    let mut were_running = false;
    let (code, text) = finish_with(&*execution, &CancellationToken::new(), &mut |_| {}).await;
    assert_eq!(code, Ok(0), "{text}");
    were_running |= settings.contains("/tmp/kinhin-");
    assert!(were_running && !is_alive(&marker), "it outlived a run that ended");
    execution.destroy().await.unwrap();
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn nothing_outlives_a_cancelled_run() {
    let world = World::new().await;
    let marker = unique("orphan");
    let script = format!("{}; echo up; sleep 300", detach(&marker));
    let execution = world.start(attempt("cancelled", &script)).await.unwrap();
    let (cancel, mut was_alive) = (CancellationToken::new(), false);
    let (code, _) = finish_with(&*execution, &cancel, &mut |text| {
        if text.contains("up") && !cancel.is_cancelled() {
            was_alive = is_alive(&marker);
            cancel.cancel();
        }
    })
    .await;
    assert_eq!(code, Err("cancelled".to_owned()));
    assert!(was_alive, "control: they never ran");
    assert!(!is_alive(&marker), "it outlived a cancelled run");
    execution.destroy().await.unwrap();
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn nothing_outlives_a_run_whose_srt_is_killed() {
    let world = World::new().await;
    let marker = unique("orphan");
    let script = format!("{}; echo up; sleep 300", detach(&marker));
    let execution = world.start(attempt("killed", &script)).await.unwrap();
    let kill = format!("pkill -KILL -f '{}/srt.jso[n]'", world.run_folder("killed").display());
    let (mut was_alive, mut is_killed) = (false, false);
    let (code, _) = finish_with(&*execution, &CancellationToken::new(), &mut |text| {
        if text.contains("up") && !is_killed {
            was_alive = is_alive(&marker);
            world.outside(&kill);
            is_killed = true;
        }
    })
    .await;
    assert!(was_alive && code != Ok(0), "{code:?}");
    assert!(!is_alive(&marker), "it outlived a sandbox that was killed");
    let around = format!("{}|UNIX-LISTEN:/tmp/kinhin-", world.run_folder("killed").display());
    execution.destroy().await.unwrap();
    let left = world.outside("ps axww -o args");
    let folder = around.split('|').next().unwrap();
    assert!(!left.contains(folder), "{left}");
}

/// Nobody waits for the run any more, and `srt` is killed with that, as when kinhin and `srt` crash. The next one sweeps.
#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn the_next_kinhin_ends_what_a_crash_left() {
    let world = World::new().await;
    let marker = unique("orphan");
    let mut asked = attempt("crashed", &format!("{}; echo up; sleep 300", detach(&marker)));
    asked.secrets = secret("TOKEN", "decoy-value");
    let execution = world.start(asked).await.unwrap();
    let (stop, up) = (CancellationToken::new(), CancellationToken::new());
    let signal = up.clone();
    let running = tokio::spawn(async move {
        let mut watch = move |text: &str| {
            if text.contains("up") {
                signal.cancel();
            }
        };
        let never = CancellationToken::new();
        // Dropping this is the crash: nobody asks the run to end or removes its files.
        tokio::select! {
            _ = finish_with(&*execution, &never, &mut watch) => {}
            () = stop.cancelled() => {}
        }
    });
    up.cancelled().await;
    let live = SandboxExecutor(world.sandbox.clone());
    live.sweep().await;
    assert!(is_alive(&marker), "the sweep ended a run whose kinhin is alive");
    running.abort();
    let _ = running.await;
    let folder = world.run_folder("crashed");
    assert!(
        folder.join("secrets/TOKEN").exists() && socket_folder(&world, "crashed"),
        "control"
    );
    let settings = fs::read_to_string(folder.join("srt.json")).unwrap();
    live.sweep().await;
    assert!(!is_alive(&marker), "it outlived the sweep");
    assert!(!folder.exists());
    let start = settings.find("/tmp/kinhin-").unwrap();
    let sockets: String = settings[start..].chars().take_while(|letter| *letter != '"').collect();
    assert!(!Path::new(&sockets).exists());
    let left = world.outside("ps axww -o args");
    assert!(
        !left.contains(&sockets) && !left.contains(folder.to_str().unwrap()),
        "{left}"
    );
    // What is not of a sandboxed run stays.
    assert!(world.run_folder("sibling").exists());
}

#[tokio::test]
#[ignore = "needs scripts/rust/sandbox-test.sh"]
async fn a_cancelled_start_leaves_nothing() {
    let world = World::new().await;
    let cancel = CancellationToken::new();
    cancel.cancel();
    let executor = SandboxExecutor(world.sandbox.clone());
    let started = executor.start(attempt("early", "true"), &cancel).await;
    assert_eq!(started.err().unwrap().to_string(), "cancelled");
    assert!(!world.run_folder("early").exists());
    // The control.
    let execution = world.start(attempt("early", "true")).await.unwrap();
    assert_eq!(finish(&*execution, &CancellationToken::new()).await.0, Ok(0));
    execution.destroy().await.unwrap();
}
