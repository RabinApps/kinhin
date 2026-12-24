//! What the machine refuses, and programs that do not do their work.

use std::fs;
use std::io::ErrorKind;
use std::time::Duration;

use kinhin_domain::Runtime;
use kinhin_testkit::os::Call;

use kinhin_core::os::Os;
use kinhin_runtimes::Error;

use crate::bench::{Bench, Line, all_ended, id, provider, register_with};

pub async fn a_process_that_does_not_do_its_work_is_an_error() {
    let disk = tempfile::tempdir().unwrap();
    let mut bench = Bench::on(disk.path(), String::new());
    bench.provision().await.unwrap();
    bench.settings.start_limit = Duration::from_secs(1);
    for (program, reason) in [
        ("quits", "the process that looks after the runner ended"),
        ("silent", "timed out"),
        ("junk", "invalid utf-8 sequence of 1 bytes from index 0"),
    ] {
        bench.settings.supervisor = bench.install(program);
        let error = bench.register(bench.runners(&["job"])).await.unwrap_err().to_string();
        assert_eq!(error, format!("host: starting a runner failed: {reason}"), "{program}");
    }
    // There, and no program. A Mac would have its shell run an empty file.
    bench.settings.supervisor = disk.path().join("damaged.exe");
    fs::write(&bench.settings.supervisor, "#!/no/such/program\n").unwrap();
    bench.files.set_mode(&bench.settings.supervisor, 0o700).unwrap();
    let error = bench.register(bench.runners(&["job"])).await.unwrap_err().to_string();
    assert!(error.starts_with("host: starting a runner failed"), "{error}");
    bench.teardown().await;
}

/// The daemon runs on when an update removes its program.
pub async fn an_update_can_remove_the_running_program() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let mut bench = Bench::on(disk.path(), line.address());
    let program = bench.settings.supervisor.clone();
    let removed = disk.path().join("versions/1/kinhin");
    bench.settings.supervisor.clone_from(&removed);
    let error = bench.provision().await.unwrap_err();
    assert!(matches!(provider(&error), Error::SupervisorMissing(path) if *path == removed));
    assert!(
        error.to_string().ends_with("Restart the daemon: kinhin daemon restart"),
        "{error}"
    );
    assert!(!bench.folder().exists());

    bench.settings.updated_supervisor = Some(program);
    assert!(bench.start(&["alone"]).await.succeeded());
    let programs = line.expect(&["agent"]);
    bench.settings.updated_supervisor = None;
    assert!(bench.register(bench.runners(&["alone"])).await.is_err());
    bench.teardown().await;
    assert!(all_ended(programs));
}

pub async fn a_runner_that_cannot_start_is_an_error() {
    let (disk, line) = (tempfile::tempdir().unwrap(), Line::open());
    let bench = Bench::on(disk.path(), line.address());
    bench.provision().await.unwrap();
    // Each stands in the way of a file. The last one is written when the runner runs already.
    for (name, starts) in [
        ("kinhin-processes.json", false),
        ("daemon.log", false),
        ("daemon.pid", true),
    ] {
        let mut registration = bench.runners(&["alone"]);
        register_with(&mut registration, &["makes-folder", name]);
        let error = bench.register(registration).await.expect_err(name).to_string();
        assert!(error.starts_with("host: starting a runner failed"), "{name}: {error}");
        if starts {
            // It may have been ended before it connected.
            tokio::time::sleep(Duration::from_millis(500)).await;
            assert!(line.waiting().is_none_or(|(_, program)| all_ended(vec![program])));
        }
    }
    let mut registration = bench.runners(&["alone"]);
    register_with(&mut registration, &["moves-away"]);
    let error = bench.register(registration).await.unwrap_err().to_string();
    assert!(error.starts_with("host: starting a runner failed"), "{error}");
    bench.teardown().await;
}

pub async fn the_disk_can_fail_at_every_step() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    let runtime = bench.runtime();
    let fail = |call, nth| bench.files.fail(call, nth, ErrorKind::PermissionDenied);

    fail(Call::CreateDir, 1);
    assert!(bench.provision().await.is_err());
    bench.provision().await.unwrap();
    // The folder of the runner, the one in it, and its files.
    for (call, nth) in [
        (Call::CreateDir, 1),
        (Call::CreateDir, 2),
        (Call::Rename, 1),
        (Call::ReadDir, 1),
    ] {
        fail(call, nth);
        let error = bench.register(bench.runners(&["job"])).await.unwrap_err().to_string();
        assert!(error.starts_with("host: "), "{call:?}: {error}");
    }
    let runner = bench.folder().join("gitea-1");
    fs::create_dir_all(&runner).unwrap();
    fs::write(runner.join("kinhin-processes.json"), "{").unwrap();
    fs::write(runner.join("daemon.pid"), "1").unwrap();
    // No answer is not the answer that nothing is there.
    for nth in 1..=2 {
        fail(Call::Open, nth);
        assert!(runtime.state(&id()).await.is_err(), "{nth}");
    }
    fail(Call::ReadDir, 1);
    assert!(runtime.states(&[id()]).await.is_err());
    fail(Call::ReadDir, 1);
    assert!(runtime.existing_instance_ids().await.is_err());
    fail(Call::ReadDir, 1);
    assert!(runtime.teardown(&id()).await.is_err());
    assert!(bench.folder().exists());
    bench.teardown().await;
}

pub async fn a_folder_that_cannot_be_removed_is_an_error() {
    let disk = tempfile::tempdir().unwrap();
    let bench = Bench::on(disk.path(), String::new());
    bench.provision().await.unwrap();
    fs::remove_dir(bench.folder()).unwrap();
    // Not a folder, so listing it fails, and nothing is removed.
    fs::write(bench.folder(), "").unwrap();
    assert!(bench.runtime().teardown(&id()).await.is_err());
    assert!(bench.folder().exists());
}
