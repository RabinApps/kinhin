//! `QueuePinTests`, "Pinned image".

use kinhin_domain::RuntimeId::Tart;
use kinhin_plan::scale::Plan;

use crate::support::{fleet, named};

#[test]
fn the_first_new_instance_clones_the_pinned_jobs_image() {
    for (xcode_jobs, pinned, expected) in [
        // Two jobs for the base image, one for xcode.
        (1, "xcode", Some("xcode")),
        (2, "", None),
        // No job waits for it: the base image has the most.
        (1, "macos-27", None),
    ] {
        let mut input = fleet(4, &[Tart], &[("github", &[(Tart, 3)])]);
        input.image_demand = named(&[("xcode", xcode_jobs)]);
        input.pins.runtimes = vec![Tart];
        input.pins.images = vec![pinned.to_owned()];
        let plan = Plan::make(&input);
        assert_eq!(plan.slots[0].runtime, Tart);
        assert_eq!(plan.slots[0].image.as_deref(), expected, "{pinned:?}");
    }
}
