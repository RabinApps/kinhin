//! Why jobs wait that only another config helps. Found on a Mac, where nothing said it.

use kinhin_domain::RuntimeId;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;

use crate::scenarios;
use crate::world::{Mode, Setup};

scenarios!(
    a_pool_without_room_names_the_key_that_gives_it,
    vms_without_room_have_one_reason,
    a_job_that_no_pool_can_run_starts_nothing,
);

const NODE: &str = "image: tools, cpus: 2, memory_gb: 7, pools: {node: {labels: [node]}}";
const TART: &str =
    "isolation: shared\nmax_runners: 4\nruntimes: {default: tart}\nlabels: [self-hosted, macos]\nimage: base";

async fn a_pool_without_room_names_the_key_that_gives_it(mode: Mode) {
    let world = Setup::new(mode)
        .container(NODE)
        .tart("see below")
        .config(TART)
        .start()
        .await;
    let source = "no-room:appleContainer/node";
    world.passes(1).await;
    assert_eq!(world.alert(source), None);
    world.forge().queue_labeled(&["node", "node"]);
    let notice = "container pool node has no room: one instance takes 2 CPUs and 7 GB of memory, more than its share of \
                  this machine. Raise `runtimes.budget.appleContainer`, or lower the size in `container.pools.node`; its \
                  jobs wait";
    assert_eq!(world.until_alert(source).await, notice);
    assert!(world.logged(notice));
    assert_eq!(world.names(), [""; 0]);
    // A queue that cannot be read is no empty one.
    let down = || FakeError::new("down").into();
    let control = world.forge().control();
    control.fail_always(ForgeOperation::QueuedJobs, down);
    world.until_alert("queue:main").await;
    world.passes(2).await;
    assert_eq!(world.alert(source).as_deref(), Some(notice));
    control.fail_after(ForgeOperation::QueuedJobs, usize::MAX, down);
    world.forge().queue(0);
    world
        .until_so("no alert", |status| {
            status.alerts.iter().all(|alert| alert.source != source)
        })
        .await;
    world.stop_clean().await;
}

async fn vms_without_room_have_one_reason(mode: Mode) {
    let world = Setup::new(mode)
        .tart("image: base\nimages: [{name: xcode, labels: [xcode]}]\nruntimes: {default: tart}\nreserve: {cpu: 64}")
        .config("isolation: shared\nmax_runners: 4")
        .start()
        .await;
    world.forge().queue_labeled(&["xcode", "self-hosted"]);
    let alert = world.until_alert("no-room:tart").await;
    assert!(alert.contains("Lower `reserve`") && alert.contains("`vm`"), "{alert}");
    world.passes(1).await;
    assert_eq!(world.engine.status().alerts.len(), 1);
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_job_that_no_pool_can_run_starts_nothing(mode: Mode) {
    let world = Setup::new(mode)
        .container(NODE)
        .tart("see below")
        .config(TART)
        .start()
        .await;
    world
        .forge()
        .queue_labeled(&["node macos", "macos x64", "kinhin-container x64"]);
    let alert = world.until_alert("unservable-jobs").await;
    let reasons = ["kinhin-container, x64", "macos, x64", "node, macos"]
        .map(|labels| format!("no pool has runners with all of [{labels}]"));
    assert_eq!(
        alert,
        format!("jobs wait that no runner here could take: {}", reasons.join("; "))
    );
    assert!(world.logged(&alert));
    world.passes(2).await;
    assert_eq!(world.names(), [""; 0]);
    let job = &world.engine.status().queued_jobs[0];
    assert_eq!((job.pool, job.image.as_deref()), (RuntimeId::Tart, None));
    assert_eq!(job.unservable.as_ref(), Some(&reasons[2]));
    world.forge().queue(0);
    world.stop_clean().await;
}
