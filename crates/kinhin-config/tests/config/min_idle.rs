//! `min_idle` of every pool and image, and how they fit the fleet together.

use crate::support::{assert_loads, assert_refused, config};

// Swift: MinIdleConfigTests.testDefaultsToOffEverywhere, testParsesEveryKey,
// testTheSynthesizedDefaultImageEntryCarriesNoFloor.
#[test]
fn every_floor_is_read_and_is_zero_when_left_out() {
    let floors = |text: &str| {
        let config = config(text);
        let container = config.container.unwrap().pools()[0].min_idle;
        (
            config.image.min_idle,
            config.images[0].min_idle,
            container,
            config.docker.unwrap().min_idle,
        )
    };
    let without = "images: [{name: xcode, labels: [xcode]}]\ncontainer: {image: c}\ndocker: {image: c}";
    assert_eq!(floors(without), (0, 0, 0, 0));
    let with = "max_runners: 10\nimage_min_idle: 1\nimages: [{name: m, labels: [macos-27], min_idle: 1}]\ncontainer: \
                {image: c, min_idle: 2}\ndocker: {image: c, min_idle: 3}";
    assert_eq!(floors(with), (1, 1, 2, 3));

    let labelled = config("image_labels: [mac]\nimage_min_idle: 1");
    assert_eq!(labelled.image.min_idle, 1);
    assert_eq!(labelled.labelled_images()[0].min_idle, 0);
}

// Swift: MinIdleConfigTests' and MinIdleValidationTests' rejections.
#[test]
fn a_floor_that_can_never_be_kept_is_refused() {
    assert_refused(&[
        ("image_min_idle: -1", "image_min_idle must be >= 0"),
        (
            "images: [{name: xcode, labels: [x], min_idle: -1}]",
            "images[0].min_idle must be >= 0",
        ),
        ("container: {image: c, min_idle: -1}", "container.min_idle must be >= 0"),
        ("docker: {image: c, min_idle: -1}", "docker.min_idle must be >= 0"),
        (
            "max_runners: 2\nimage_min_idle: 3",
            "image_min_idle (3) plus warm_pool (0) must be <= max_runners (2)",
        ),
        (
            "max_runners: 2\nwarm_pool: 1\nimage_min_idle: 2",
            "image_min_idle (2) plus warm_pool (1) must be <= max_runners (2)",
        ),
        (
            "max_runners: 3\nimages: [{name: xcode, labels: [x], warm_pool: 2, min_idle: 2}]",
            "images: xcode min_idle (2) plus its warm_pool (2) must be <= max_runners (3)",
        ),
        (
            "max_runners: 2\ncontainer: {image: c, min_idle: 3}",
            "container.min_idle (3) must be <= max_runners (2)",
        ),
        (
            "max_runners: 2\ncontainer: {pools: {big: {image: c, min_idle: 3}}}",
            "container.pools.big.min_idle (3) must be <= max_runners (2)",
        ),
        (
            "max_runners: 2\ndocker: {image: d, max_slots: 8, min_idle: 3}",
            "docker.min_idle (3) must be <= max_runners (2)",
        ),
        (
            "max_runners: 6\ndocker: {image: d, max_slots: 1, min_idle: 2}",
            "docker.min_idle (2) must be <= docker.max_slots (1)",
        ),
        (
            "max_runners: 4\nimage_min_idle: 1\ncontainer: {image: c, min_idle: 2}\ndocker: {image: d, max_slots: 4, \
             min_idle: 2}",
            "min_idle across image_min_idle, images:, container: (every pool) and docker: (5) must be <= max_runners \
             (4)",
        ),
        (
            "max_runners: 6\nimage_min_idle: 1\nimages: [{name: a, labels: [a], min_idle: 1}, {name: b, labels: [b], \
             min_idle: 1}]",
            "min_idle on macOS Tart images (image_min_idle and images:) adds up to 3, but a Mac runs at most 2 macOS \
             VMs at once, so the fleet could never keep that many idle",
        ),
    ]);
}

// Swift: MinIdleConfigTests.testHugeFloorsAreRejectedRatherThanOverflowing.
#[test]
fn huge_floors_do_not_overflow() {
    assert_refused(&[
        (
            "max_runners: 9223372036854775807\nwarm_pool: 1\nimage_min_idle: 9223372036854775807",
            "image_min_idle (9223372036854775807) plus warm_pool (1) must be <= max_runners (9223372036854775807)",
        ),
        (
            "max_runners: 9223372036854775807\nimages: [{name: x, labels: [x], warm_pool: 1, min_idle: \
             9223372036854775807}]",
            "images: x min_idle (9223372036854775807) plus its warm_pool (1) must be <= max_runners \
             (9223372036854775807)",
        ),
        (
            "max_runners: 9223372036854775807\nimage_min_idle: 9223372036854775807\ncontainer: {image: c, min_idle: \
             9223372036854775807}",
            "min_idle across image_min_idle, images:, container: (every pool) and docker: (more than \
             9223372036854775807) must be <= max_runners (9223372036854775807)",
        ),
    ]);
}

// Swift: MinIdleValidationTests.testLinuxTartImagesAreNotBoundByTheMacOSLimit, testAConfigWithinEveryLimitHasNoIssues,
// testWithPoolsTheSectionsOwnFloorIsOnlyADefault and the switched-off pools.
#[test]
fn what_cannot_run_or_is_only_a_default_does_not_count() {
    let linux = "ghcr.io/cirruslabs/ubuntu:latest";
    assert_loads(&[
        &format!(
            "max_runners: 10\nimages: [{{name: m, labels: [m], min_idle: 2}}, {{name: l, base_image: '{linux}', labels: \
             [l], min_idle: 2}}]"
        ),
        "max_runners: 3\ncontainer: {image: c, min_idle: 3, pools: {a: {min_idle: 1, labels: [a]}, b: {min_idle: 1, \
         labels: [b]}}}",
        "max_runners: 2\ncontainer: {pools: {small: {image: c}, big: {image: c, labels: [big], min_idle: 5, enabled: \
         false}}}\ndocker: {image: d, max_slots: 8, min_idle: 5, enabled: false}",
        "max_runners: 2\nimage_min_idle: 5\nimages: [{name: a, labels: [a], min_idle: 5}]\ncontainer: {image: \
         c}\nruntimes: {default: appleContainer, tart: {enabled: false}}",
    ]);
}
