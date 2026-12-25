//! `placement:`, for what `placeGeneralJobs` does in Swift.

use std::collections::BTreeSet;

use kinhin_domain::VmPhase;

use crate::scenarios;
use crate::world::{Mode, Setup, World};

scenarios!(
    a_general_job_leaves_the_room_to_those_that_name_their_place,
    a_general_job_goes_to_a_place_that_can_start,
    a_general_job_can_name_what_an_image_has,
    a_general_job_that_no_target_serves_says_so,
);

const POOLS: &str = "image: ci, platform: linux/arm64, pools: {small: {cpus: 2, memory_gb: 4, labels: [small], max: 1}, \
                     big: {cpus: 8, memory_gb: 16, labels: [big]}}";
const FLEET: &str = "isolation: shared\nmax_runners: 4\nruntimes: {default: tart, budget: {appleContainer: 0.5}}\n\
                     labels: [self-hosted, macos]\nimage: base\nplacement: {enabled: true, sizes: {large: {cpus: 8}}}";

fn mac(mode: Mode) -> Setup {
    Setup::new(mode).container(POOLS).tart("see below").config(FLEET)
}

/// The pool of each instance, `-` for a VM.
fn places(world: &World) -> Vec<String> {
    let records = world.engine.status().records.into_iter();
    let mut places: Vec<_> = records
        .map(|record| record.pool.unwrap_or_else(|| "-".to_owned()))
        .collect();
    places.sort();
    places
}

async fn a_general_job_leaves_the_room_to_those_that_name_their_place(mode: Mode) {
    let world = mac(mode).start().await;
    world
        .forge()
        .queue_labeled(&["kinhin", "kinhin-macos self-hosted", "small", "small macos"]);
    world.until_phase(VmPhase::Ready, 3).await;
    world.passes(2).await;
    // The job that names the small one has it. It has one place, so the general one went on to the next.
    assert_eq!(places(&world), ["-", "big", "small"]);
    let status = world.engine.status();
    assert_eq!(
        status.queued_jobs.iter().filter(|job| job.unservable.is_some()).count(),
        1
    );
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_general_job_goes_to_a_place_that_can_start(mode: Mode) {
    let world = mac(mode).build();
    *world.apple().without_image.lock().unwrap() = Some(BTreeSet::from(["small".to_owned()]));
    world.engine.start().await.unwrap();
    world.forge().queue_labeled(&["kinhin"]);
    world.until_one(VmPhase::Ready).await;
    world.passes(2).await;
    assert_eq!(places(&world), ["big"]);
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_general_job_can_name_what_an_image_has(mode: Mode) {
    let fleet =
        "image: base\nimages: [{name: xcode, labels: [xcode]}]\nruntimes: {default: tart}\nplacement: {enabled: true}";
    let setup = || Setup::new(mode).tart(fleet).config("isolation: shared\nmax_runners: 4");
    let world = setup().start().await;
    world.forge().queue_labeled(&["kinhin-macos xcode"]);
    world.until_one(VmPhase::Ready).await;
    assert_eq!(world.engine.status().records[0].image.as_deref(), Some("xcode"));
    world.forge().queue(0);
    world.stop_clean().await;

    // Without a list of the images nobody knows whether that one is there.
    let world = setup().build();
    *world.tart().without_image.lock().unwrap() = None;
    world.engine.start().await.unwrap();
    world.forge().queue_labeled(&["kinhin-macos xcode"]);
    let alert = world.until_alert("unservable-jobs").await;
    assert!(alert.contains("no target can serve [kinhin-macos, xcode]"), "{alert}");
    assert_eq!(world.names(), [""; 0]);
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_general_job_that_no_target_serves_says_so(mode: Mode) {
    let world = mac(mode).start().await;
    world.forge().queue_labeled(&["kinhin-macos-large"]);
    let why = "no target can serve [kinhin-macos-large]: check placement.sizes, the pools' sizes and that their images \
               are prepared";
    let alert = world.until_alert("unservable-jobs").await;
    assert_eq!(alert, format!("jobs wait that no runner here could take: {why}"));
    assert_eq!(world.engine.status().queued_jobs[0].unservable.as_deref(), Some(why));
    world.passes(2).await;
    assert_eq!(places(&world), [""; 0]);
    world.forge().queue(0);
    world.stop_clean().await;
}
