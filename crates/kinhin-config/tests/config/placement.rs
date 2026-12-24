//! `placement:` and `eta:`.

use std::collections::BTreeMap;

use kinhin_config::{Eta, Placement, Size};

use crate::support::{assert_loads, assert_refused, config};

// Swift: PlacementTests.testPlacementIsOffByDefault and its configs.
#[test]
fn sizes_say_what_a_runner_needs() {
    let config = config(
        "placement: {enabled: true, sizes: {large: {cpus: 8, memory_gb: 16}, roomy: {disk_gb: 80}}, exclude: [tart, \
         big]}",
    );
    let large = Size {
        cpus: 8,
        memory_gb: 16,
        disk_gb: None,
    };
    let roomy = Size {
        cpus: 0,
        memory_gb: 0,
        disk_gb: Some(80),
    };
    let expected = Placement {
        enabled: true,
        sizes: BTreeMap::from([("large".to_owned(), large), ("roomy".to_owned(), roomy)]),
        exclude: vec!["tart".to_owned(), "big".to_owned()],
    };
    assert_eq!(config.placement, expected);
}

// Swift: PlacementTests.testReservedAndEmptySizesAreRejected.
#[test]
fn a_size_that_means_something_else_or_nothing_is_refused() {
    assert_loads(&["placement: {}", "placement: {sizes: {hostile: {cpus: 1}}}"]);
    assert_refused(&[
        (
            "placement: {sizes: {linux-big: {cpus: 2}}}",
            "placement.sizes.linux-big: a size name uses lowercase letters, digits and '-', and does not start with \
             container, docker, host, linux, macos",
        ),
        (
            "placement: {sizes: {docker: {cpus: 2}}}",
            "placement.sizes.docker: a size name uses lowercase letters, digits and '-', and does not start with \
             container, docker, host, linux, macos",
        ),
        (
            "placement: {sizes: {Large: {cpus: 2}}}",
            "placement.sizes.Large: a size name uses lowercase letters, digits and '-', and does not start with \
             container, docker, host, linux, macos",
        ),
        (
            "placement: {sizes: {'': {cpus: 2}}}",
            "placement.sizes.: a size name uses lowercase letters, digits and '-', and does not start with \
             container, docker, host, linux, macos",
        ),
        (
            "placement: {sizes: {large: {}}}",
            "placement.sizes.large needs cpus, memory_gb or disk_gb",
        ),
        (
            "placement: {sizes: {large: {cpus: 0}}}",
            "placement.sizes.large.cpus must be at least 1",
        ),
        (
            "placement: {sizes: {large: {memory_gb: 0}}}",
            "placement.sizes.large.memory_gb must be at least 1",
        ),
        (
            "placement: {sizes: {large: {disk_gb: 0}}}",
            "placement.sizes.large.disk_gb must be at least 1",
        ),
    ]);
}

// Not in Swift: docs/plans/rust-flutter/rust-core.md, "Queue ETA".
#[test]
fn estimates_are_off_and_have_bounds() {
    let eta = |keys: &str| config(&format!("eta: {{{keys}}}")).eta;
    let default = Eta {
        enabled: false,
        lookback_days: 30,
        max_samples: 2000,
        min_samples: 20,
    };
    assert_eq!(eta(""), default);
    let full = Eta {
        enabled: true,
        lookback_days: 365,
        max_samples: 10,
        min_samples: 10,
    };
    assert_eq!(
        eta("enabled: true, lookback_days: 365, max_samples: 10, min_samples: 10"),
        full
    );
    assert_refused(&[
        (
            "eta: {lookback_days: 0}",
            "eta.lookback_days must be between 1 and 365, got 0",
        ),
        (
            "eta: {lookback_days: 366}",
            "eta.lookback_days must be between 1 and 365, got 366",
        ),
        (
            "eta: {max_samples: 9}",
            "eta.max_samples must be between 10 and 10000, got 9",
        ),
        (
            "eta: {max_samples: 10001}",
            "eta.max_samples must be between 10 and 10000, got 10001",
        ),
        (
            "eta: {min_samples: 0}",
            "eta.min_samples must be between 1 and 500, got 0",
        ),
        (
            "eta: {min_samples: 501}",
            "eta.min_samples must be between 1 and 500, got 501",
        ),
        (
            "eta: {max_samples: 19}",
            "eta.max_samples (19) must be >= eta.min_samples (20)",
        ),
        (
            "eta: {enable: true}",
            "unknown key 'eta.enable' — did you mean 'eta.enabled'?. Unknown keys are rejected so a typo cannot \
             silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
    ]);
}
