//! Jobs that choose the CPUs and memory of their instance (`job_resources:`). `JobResourcesEngineTests`.

use kinhin_domain::{InstanceSize, JobResources, RuntimeId, VmPhase};

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World};

scenarios!(
    a_job_gets_an_instance_of_its_size,
    a_size_that_cannot_be_had_starts_nothing_and_says_why,
    while_it_is_off_the_labels_mean_nothing,
    a_restart_keeps_the_size,
    an_idle_instance_goes_when_its_job_is_gone,
    a_general_job_goes_where_its_size_fits_and_stays_there,
    a_job_that_names_its_place_keeps_its_instance,
    a_pinned_job_with_a_size_goes_first,
);

const ON: &str = "isolation: shared\nmax_runners: 4\njob_resources: {enabled: true}";

fn sized(cpus: i64, memory_gb: i64) -> JobResources {
    JobResources {
        cpus: Some(cpus),
        memory_gb: Some(memory_gb),
    }
}

/// What the status says of the first job that waits.
fn why(world: &World) -> Option<String> {
    world.engine.status().queued_jobs.first()?.unservable.clone()
}

async fn a_job_gets_an_instance_of_its_size(mode: Mode) {
    let world = Setup::new(mode).config(ON).start().await;
    world
        .forge()
        .queue_labeled(&["self-hosted kinhin-cpu-6 kinhin-memory-12gb"]);
    world.until_one(VmPhase::Ready).await;
    let status = world.engine.status();
    let record = &status.records[0];
    assert_eq!(record.requested, Some(sized(6, 12)));
    assert_eq!(
        (record.cpus, record.memory_gb, record.runners),
        (Some(6), Some(12), Some(1))
    );
    let labels = record.registered_labels.as_deref().unwrap();
    assert!(
        labels.ends_with(&["kinhin-cpu-6".to_owned(), "kinhin-memory-12gb".to_owned()]),
        "{labels:?}"
    );
    let size = InstanceSize { cpus: 6, memory_gb: 12 };
    assert_eq!(world.docker().routes()[0].size, Some(size));
    assert_eq!(status.queued_jobs[0].resources, Some(sized(6, 12)));
    assert_eq!(why(&world), None);
    // The job has its instance.
    let first = world.names();
    world.passes(3).await;
    assert_eq!(world.names(), first);
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_size_that_cannot_be_had_starts_nothing_and_says_why(mode: Mode) {
    let world = Setup::new(mode)
        .config("isolation: shared\njob_resources: {enabled: true, max_cpus: 8}")
        .start()
        .await;
    for (label, reason) in [
        (
            "kinhin-cpu-9",
            "it asks for 9 CPUs, more than job_resources.max_cpus (8)",
        ),
        (
            "kinhin-cpu-lots",
            "'kinhin-cpu-lots' is not a size: write it like kinhin-cpu-4",
        ),
        (
            "kinhin-memory-500gb",
            "it asks for 500 GB of memory, but docker may use",
        ),
    ] {
        world.forge().queue_labeled(&[label]);
        world
            .until_so(label, |status| {
                let said = status.queued_jobs.first().and_then(|job| job.unservable.as_ref());
                said.is_some_and(|said| said.starts_with(reason))
            })
            .await;
        world.passes(2).await;
        let status = world.engine.status();
        assert_eq!(
            (status.records.len(), status.queue_depth),
            (0, 1),
            "{label}: it still waits"
        );
        let notice = world.alert("unservable-jobs").unwrap();
        assert!(notice.contains(&format!("job 0 cannot run: {reason}")), "{notice}");
    }
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn while_it_is_off_the_labels_mean_nothing(mode: Mode) {
    let world = Setup::new(mode)
        .config("isolation: shared\nmax_runners: 1")
        .start()
        .await;
    world.forge().queue_labeled(&["kinhin-cpu-6"]);
    world.passes(2).await;
    let status = world.engine.status();
    assert_eq!(status.queued_jobs[0].resources, None);
    assert!(status.records.iter().all(|record| record.requested.is_none()));
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_restart_keeps_the_size(mode: Mode) {
    let world = Setup::new(mode).config(ON).build();
    world.leave(VmPhase::Cloning, |record| {
        record.requested = Some(JobResources {
            cpus: Some(6),
            memory_gb: None,
        });
        (record.cpus, record.memory_gb) = (Some(6), Some(10));
    });
    world.forge().queue_labeled(&["kinhin-cpu-6"]);
    world.engine.start().await.unwrap();
    assert_eq!(world.until_one(VmPhase::Ready).await, OLD);
    let size = InstanceSize { cpus: 6, memory_gb: 10 };
    let routes = world.docker().routes();
    assert!(routes.iter().all(|route| route.size == Some(size)), "{routes:?}");
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn an_idle_instance_goes_when_its_job_is_gone(mode: Mode) {
    let world = Setup::new(mode).config(ON).start().await;
    world.forge().queue_labeled(&["kinhin-cpu-6"]);
    world.until_one(VmPhase::Ready).await;
    world.forge().queue(0);
    world.until_so("nothing", |status| status.records.is_empty()).await;
    world.stop_clean().await;
}

async fn a_general_job_goes_where_its_size_fits_and_stays_there(mode: Mode) {
    const POOLS: &str = "image: ci, platform: linux/arm64, pools: {small: {cpus: 2, memory_gb: 4, labels: [small], max: 1}, \
                         big: {cpus: 8, memory_gb: 16, labels: [big]}}";
    const FLEET: &str = "isolation: shared\nmax_runners: 4\nruntimes: {default: appleContainer}\n\
                         placement: {enabled: true}\njob_resources: {enabled: true}";
    let world = Setup::new(mode).container(POOLS).config(FLEET).start().await;
    world.forge().queue_labeled(&["kinhin kinhin-cpu-3"]);
    let name = world.until_one(VmPhase::Ready).await;
    let record = &world.engine.status().records[0];
    assert_eq!((record.pool.as_deref(), record.cpus), (Some("small"), Some(3)));
    // Its own instance fills that pool, which must not send the job on to the other one.
    world.passes(3).await;
    assert_eq!(world.names(), [name.as_str()]);
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_job_that_names_its_place_keeps_its_instance(mode: Mode) {
    const PLACED: &str =
        "isolation: shared\nmax_runners: 2\nplacement: {enabled: true}\njob_resources: {enabled: true}";
    let world = Setup::new(mode).config(PLACED).start().await;
    world
        .forge()
        .queue_labeled(&["kinhin-docker kinhin-cpu-3", "kinhin-linux"]);
    world.until_phase(VmPhase::Ready, 2).await;
    let mut names = world.names();
    world.passes(3).await;
    let mut after = world.names();
    names.sort();
    after.sort();
    assert_eq!(after, names);
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_pinned_job_with_a_size_goes_first(mode: Mode) {
    let one = "isolation: shared\nmax_runners: 1\njob_resources: {enabled: true}";
    let world = Setup::new(mode).config(one).start().await;
    world.forge().queue(1);
    let busy = world.until_busy().await;
    world.forge().queue_labeled(&["kinhin-cpu-2", "kinhin-cpu-5"]);
    world
        .until_so("the queue", |status| status.queued_jobs.len() == 2)
        .await;
    let second = world.engine.status().queued_jobs[1].id.clone();
    world.engine.pin_job(&second).unwrap();
    world.forge().finish_job(&busy, true);
    world.until_one(VmPhase::Ready).await;
    let record = &world.engine.status().records[0];
    assert_eq!((record.runtime_id(), record.cpus), (Some(RuntimeId::Docker), Some(5)));
    world.forge().queue(0);
    world.stop_clean().await;
}
