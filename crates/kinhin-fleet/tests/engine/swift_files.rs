//! The files of a Swift daemon while a job ran, in `tests/swift`. They are from a debug build of `kinhin` at commit
//! 237a9abe on Linux, with a real Gitea and Docker. Only the prefix of the instance name and the boot id were
//! replaced.

use std::path::{Path, PathBuf};

use kinhin_domain::{InstanceNaming, InstanceState, VmPhase};
use kinhin_fleet::RunStamp;

use crate::scenarios;
use crate::world::{Mode, Setup};

/// The instance in the file.
const THEIRS: &str = "kinhin-1798095765-727488a6";

fn fixture(name: &str) -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/swift").join(name)
}

scenarios!(a_job_that_swift_started_goes_on_and_is_cleaned_up);

async fn a_job_that_swift_started_goes_on_and_is_cleaned_up(mode: Mode) {
    let world = Setup::new(mode).config("isolation: shared\nmax_runners: 1").build();
    std::fs::copy(fixture("fleet.json"), world.file()).unwrap();
    let id = InstanceNaming::default().existing_instance_id(THEIRS).unwrap();
    world.docker().set_state(&id, InstanceState::Running);
    world.forge().queue(1);
    world.forge().take_job(THEIRS);

    let world = world.restarted();
    let found = world.engine.status().records;
    assert_eq!(found, world.stored(), "read whole");
    assert_eq!(found[0].running_jobs.as_ref().unwrap()[0].runner, THEIRS);
    world.engine.start().await.unwrap();
    assert_eq!(world.until_one(VmPhase::Busy).await, THEIRS);
    world.passes(2).await;
    assert_eq!(world.until_one(VmPhase::Busy).await, THEIRS);
    assert!(world.docker().scripts().is_empty(), "it is not registered again");
    world.stop_clean().await;
}

/// Swift writes the boot id without a line break.
#[tokio::test]
async fn the_run_stamp_of_swift_counts_in_its_boot() {
    let world = Setup::new(Mode::Threads).build();
    std::fs::copy(fixture("fleet-running"), world.folder.path().join("fleet-running")).unwrap();
    let stamp = |boot: &str| {
        let boot = Some(boot.to_owned());
        RunStamp::new(world.folder.path(), boot, world.os.clone(), world.log.clone())
    };
    assert!(stamp("11111111-2222-4333-8444-555555555555").ran_this_boot());
    assert!(!stamp("66666666-2222-4333-8444-555555555555").ran_this_boot());
}
