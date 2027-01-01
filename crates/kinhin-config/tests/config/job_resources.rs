//! `job_resources:`.

use kinhin_config::JobResourceLimits;

use crate::support::{assert_loads, assert_refused, config};

// Swift: JobSizingTests.testItIsOffByDefaultAndWithoutEnabled.
#[test]
fn jobs_choose_no_size_unless_it_is_switched_on() {
    assert_eq!(config("{}").job_resources, JobResourceLimits::default());
    let limits = |enabled, max_cpus, max_memory_gb| JobResourceLimits {
        enabled,
        max_cpus,
        max_memory_gb,
    };
    for (text, expected) in [
        ("job_resources: {max_cpus: 4}", limits(false, Some(4), None)),
        ("job_resources: {enabled: true}", limits(true, None, None)),
        (
            "job_resources: {enabled: true, max_cpus: 8, max_memory_gb: 32}",
            limits(true, Some(8), Some(32)),
        ),
    ] {
        assert_eq!(config(text).job_resources, expected, "{text}");
    }
}

// Swift: JobSizingTests.testBadLimitsAndUnknownKeysAreRejected.
#[test]
fn a_limit_below_one_is_refused() {
    assert_refused(&[
        (
            "job_resources: {max_cpus: 0}",
            "job_resources.max_cpus must be at least 1",
        ),
        (
            "job_resources: {max_memory_gb: -1}",
            "job_resources.max_memory_gb must be at least 1",
        ),
    ]);
}

// Swift: JobSizingTests, the labels and names that would mean two things.
#[test]
fn a_label_that_reads_as_a_size_is_refused_while_jobs_choose_theirs() {
    let label = |label: &str| {
        format!("the label '{label}' asks for a size: with job_resources on, kinhin adds such labels itself")
    };
    for (text, problem) in [
        (
            "placement: {sizes: {cpu-heavy: {cpus: 8}}}",
            "placement.sizes.cpu-heavy: with job_resources on, a size name does not start with cpu or memory"
                .to_owned(),
        ),
        ("labels: [self-hosted, kinhin-cpu-8]", label("kinhin-cpu-8")),
        ("image_labels: [kinhin-memory-8gb]", label("kinhin-memory-8gb")),
        (
            "container: {image: ci, pools: {big: {labels: [kinhin.cpu.x]}}}",
            label("kinhin.cpu.x"),
        ),
        (
            "accounts: [{name: a, forge: gitea, instance: 'https://git.example.com', scope: acme/api, labels: [kinhin_cpu_2, kinhin-cpu-3]}]",
            label("kinhin-cpu-3"),
        ),
    ] {
        assert_loads(&[text]);
        assert_refused(&[(&format!("{text}\njob_resources: {{enabled: true}}"), &problem)]);
    }
}
