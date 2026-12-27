//! The whole helper with bubblewrap, for which a script stands in, and the sandbox that was noted.

use std::fs;
use std::path::Path;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::os::SystemOs;
use kinhin_outside::linux::cage::{LinuxCage, NotedSandbox};
use kinhin_outside::unix::cage::{Cage as _, Reaper as _};
use kinhin_outside::unix::processes::is_alive;
use kinhin_testkit::os::{Call, FaultyOs};

use crate::unix::fakes;
use crate::unix::helper::{Bench, script};
use crate::unix::scratch;

fn cage(program: &str) -> LinuxCage {
    LinuxCage {
        bubblewrap: program.to_owned(),
        // Any program will do: only the real bubblewrap would bind it.
        socat: "/bin/sh".to_owned(),
        os: Arc::new(SystemOs),
        patience: Duration::from_secs(10),
    }
}

/// Whose bubblewrap does `text`.
fn bench(text: Option<&str>) -> Bench {
    let mut bench = Bench::new();
    let usual = fakes::wrapper(&bench.layout);
    script(Path::new(&bench.launcher), text.unwrap_or(&usual));
    bench.cage = Arc::new(cage(&bench.launcher));
    bench.reaper = Arc::new(NotedSandbox);
    bench
}

#[tokio::test]
async fn the_sandbox_of_a_step_is_gone_before_the_next() {
    assert_eq!(NotedSandbox.missing().await, None);
    let mut bench = bench(None);
    let (task, asked) = bench.spawn();
    let mut earlier: Vec<Vec<u8>> = Vec::new();
    for step in 1..=2 {
        bench.until_up().await;
        // Noted a little later.
        let sandbox = || fs::read(bench.layout.sandbox_process()).ok();
        let new = |note: Vec<u8>| (!earlier.contains(&note)).then_some(note);
        bench.until(|_| sandbox().and_then(new).is_some()).await;
        earlier.extend(sandbox());
        if step == 1 {
            fs::write(format!("{}/over", bench.layout.root()), "").unwrap();
            bench.until(|_| is_gone(&earlier[0])).await;
        }
    }
    asked.cancel();
    task.await.unwrap().unwrap();
    assert!(is_gone(&earlier[1]));
    let said = bench.runner_log();
    assert!(
        said.contains("Finished executing step.") && said.contains("bye"),
        "{said}"
    );
}

fn is_gone(noted: &[u8]) -> bool {
    !is_alive(&serde_json::from_slice(noted).unwrap())
}

#[tokio::test]
async fn without_a_sandbox_nothing_starts() {
    let mut without_socat = bench(None);
    without_socat.cage = Arc::new(LinuxCage {
        socat: "/missing".to_owned(),
        ..cage(&without_socat.launcher)
    });
    assert!(without_socat.fails().await.contains("without socat"));

    // bubblewrap makes no sandbox, and does not care to be told to end.
    let deaf = "#!/bin/sh\ntrap '' TERM\necho 'bwrap: no namespace' >&2\nwhile :; do read -r line < /dev/zero; done\n";
    let mut deaf = bench(Some(deaf));
    deaf.cage = Arc::new(LinuxCage {
        patience: Duration::from_millis(300),
        ..cage(&deaf.launcher)
    });
    let why = deaf.fails().await;
    assert!(
        why.contains("did not start the runner's sandbox: 'bwrap: no namespace'. An ordinary user needs"),
        "{why}"
    );

    // It made one, but that cannot be noted. The script starts nothing before that one, which would be taken for it.
    let mut unnoted = bench(None);
    let (taken, starts) = (unnoted.layout.sandbox_process(), unnoted.folder.path().join("starts"));
    let text = format!(
        "#!/bin/sh\n: > '{}'\nwhile ! [ -d '{taken}' ]; do :; done\n(while :; do sleep 0.02; done) &\nwait\n",
        starts.display()
    );
    script(Path::new(&unnoted.launcher), &text);
    let (task, _asked) = unnoted.spawn();
    unnoted.until(|_| starts.exists()).await;
    fs::create_dir(taken).unwrap();
    let why = task.await.unwrap().unwrap_err().to_string();
    assert!(!why.contains("did not start"), "{why}");
}

#[test]
fn the_sandbox_has_an_etc_of_its_own() {
    let (_folder, layout) = scratch();
    let make = |cage: LinuxCage| cage.prepare(&layout);
    make(cage("bwrap")).unwrap();
    let old = format!("{}/old", layout.sandbox_etc());
    fs::write(&old, "").unwrap();
    make(cage("bwrap")).unwrap();
    assert!(!Path::new(&old).exists());
    let users = fs::read_to_string(format!("{}/passwd", layout.sandbox_etc())).unwrap();
    assert!(users.contains(&format!("{}/home", layout.link())), "{users}");

    for call in [Call::CreateDir, Call::Rename] {
        let faulty = FaultyOs::new();
        faulty.fail(call, 1, std::io::ErrorKind::PermissionDenied);
        make(LinuxCage {
            os: Arc::new(faulty),
            ..cage("bwrap")
        })
        .unwrap_err();
    }
    fs::remove_dir_all(layout.sandbox_etc()).unwrap();
    fs::write(layout.sandbox_etc(), "").unwrap();
    make(cage("bwrap")).unwrap_err();
}
