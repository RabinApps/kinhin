//! `container:` and its pools.

use kinhin_config::{Container, InnerDocker, Pool};
use kinhin_domain::LinuxPlatform::{self, Amd64, Arm64};

use crate::support::{assert_loads, assert_refused, config, texts};

fn container(text: &str) -> Container {
    config(text).container.unwrap()
}

/// The pool called `name`.
fn pool(container: &Container, name: &str) -> Pool {
    let mut pools = container.pools().iter();
    pools.find(|pool| pool.name.as_deref() == Some(name)).unwrap().clone()
}

/// A pool that says nothing but its image, on a Mac.
fn plain(name: Option<&str>, image: &str) -> Pool {
    Pool {
        name: name.map(str::to_owned),
        image: image.to_owned(),
        base_image: None,
        cpus: 4,
        memory_gb: 8,
        disk_gb: None,
        labels: None,
        fleet_labels: true,
        min_idle: 0,
        max: None,
        docker: None,
        flags: Vec::new(),
        platform: Arm64,
        enabled: true,
        is_default: false,
        provision_script: None,
        toolchains: None,
    }
}

#[test]
fn pools_are_found_by_their_image_and_by_what_a_record_says() {
    let config = "container: {pools: {a: {image: ci, labels: [a]}, b: {image: 'ci:latest', labels: [b]}, c: {image: \
                  other, labels: [c], default: true}}}";
    let container = container(config);
    let names: Vec<_> = container
        .pools_with("ci")
        .filter_map(|pool| pool.name.as_deref())
        .collect();
    assert_eq!(names, ["a", "b"]);
    for (recorded, expected) in [(Some("b"), "b"), (Some("gone"), "c"), (None, "c")] {
        assert_eq!(container.pool_or_default(recorded).name.as_deref(), Some(expected));
    }
}

const DOCKER: InnerDocker = InnerDocker {
    cache: true,
    build_cache: false,
    build_cache_gb: None,
};

/// A small pool and a big one, which share the keys of the section.
const TWO_POOLS: &str = "max_runners: 10\ncontainer:\n  cpus: 2\n  memory_gb: 7\n  disk_gb: 20\n  docker: true\n  \
                         provision_script: /all.sh\n  pools:\n    linux: {image: ci, labels: [linux], min_idle: 1}\n    \
                         big: {image: big, labels: [linux, big], cpus: 4, memory_gb: 12, disk_gb: 40, flags: ['--shm-size', 2g], max: 2, \
                         base_image: 'debian:12', platform: linux/amd64, fleet_labels: false, provision_script: /big.sh}";

// Swift: ContainerPoolsConfigTests.testASectionWithoutPoolsIsItsOneUnnamedPool.
#[test]
fn a_section_without_pools_is_the_one_pool() {
    let minimal = container("container: {image: ci}");
    assert_eq!(minimal.pools(), [plain(None, "ci")]);
    assert_eq!(minimal.registry_cache_ttl_hours, 336);

    let full = container(
        "max_runners: 5\ncontainer: {image: ci, cpus: 3, memory_gb: 6, disk_gb: 20, labels: [linux], fleet_labels: no, \
         min_idle: 1, docker: true, flags: ['--init'], platform: linux/amd64, base_image: 'ubuntu:24.04', \
         provision_script: /setup.sh, registry_cache_ttl_hours: 0}",
    );
    let expected = Pool {
        base_image: Some("ubuntu:24.04".to_owned()),
        cpus: 3,
        memory_gb: 6,
        disk_gb: Some(20),
        labels: Some(texts(&["linux"])),
        fleet_labels: false,
        min_idle: 1,
        docker: Some(DOCKER),
        flags: texts(&["--init"]),
        platform: Amd64,
        provision_script: Some("/setup.sh".to_owned()),
        ..plain(None, "ci")
    };
    assert_eq!(full.pools(), std::slice::from_ref(&expected));
    assert_eq!(full.default_pool(), &expected);
    assert_eq!(full.registry_cache_ttl_hours, 0);
}

// Swift: ContainerPoolsConfigTests.testPoolsInheritTheSectionKeysTheyLeaveOut,
// testAPoolTakesItsOwnProvisionScriptOrTheSections, ContainerDiskTests, ContainerPlatformConfigTests.
#[test]
fn a_pool_has_from_the_section_what_it_does_not_say() {
    let container = container(TWO_POOLS);
    let linux = Pool {
        cpus: 2,
        memory_gb: 7,
        disk_gb: Some(20),
        labels: Some(texts(&["linux"])),
        min_idle: 1,
        docker: Some(DOCKER),
        provision_script: Some("/all.sh".to_owned()),
        ..plain(Some("linux"), "ci")
    };
    let big = Pool {
        base_image: Some("debian:12".to_owned()),
        disk_gb: Some(40),
        labels: Some(texts(&["linux", "big"])),
        fleet_labels: false,
        memory_gb: 12,
        docker: Some(DOCKER),
        flags: texts(&["--shm-size", "2g"]),
        max: Some(2),
        platform: Amd64,
        provision_script: Some("/big.sh".to_owned()),
        ..plain(Some("big"), "big")
    };
    // By name.
    assert_eq!(container.pools(), [big, linux]);
    assert_eq!(container.section.image, "ci", "the image of the default pool");
}

// Swift: ContainerPoolsConfigTests.testTheSectionImageIsTheDefaultForPoolsWithoutOne,
// testTheSectionsMinIdleIsADefaultNotAnExtraFloor.
#[test]
fn a_pool_without_an_image_has_the_sections() {
    let container = container("container: {image: base, min_idle: 1, pools: {a: {labels: [a]}, b: {image: other}}}");
    let images: Vec<_> = container
        .pools()
        .iter()
        .map(|pool| (&*pool.image, pool.min_idle))
        .collect();
    assert_eq!(images, [("base", 1), ("other", 1)]);
    assert_eq!(container.section.image, "base");
}

// Swift: ContainerPoolsConfigTests.testTheDefaultPoolHasTheFewestLabelsThenTheFirstName and
// ContainerPoolDefaultConfigTests.
#[test]
fn jobs_that_no_pool_claims_go_to_the_default_one() {
    for (pools, expected) in [
        ("b: {labels: [x]}, a: {labels: [y]}", "a"),
        ("a: {labels: [x]}, z: {}", "z"),
        ("a: {labels: [x, y, z], default: true}, b: {labels: [x]}", "a"),
        ("a: {labels: [x, y], default: false}, b: {labels: [x]}", "b"),
        (
            "a: {labels: [x], default: true, enabled: false}, b: {labels: [x, y]}",
            "b",
        ),
        ("a: {labels: [x], enabled: false}, b: {labels: [x, y]}", "b"),
        (
            "a: {labels: [x], enabled: false}, b: {labels: [x, y], default: true, enabled: false}",
            "b",
        ),
    ] {
        let container = container(&format!("container: {{image: i, pools: {{{pools}}}}}"));
        assert_eq!(container.default_pool().name.as_deref(), Some(expected), "{pools}");
    }
}

// Swift: PoolEnabledConfigTests.testNamedPoolSwitchAndSectionSwitch, testDisabledSectionsKeepTheirSettings.
#[test]
fn a_pool_and_the_section_can_be_off() {
    let enabled = |text: &str| -> Vec<String> {
        let container = container(text);
        container
            .enabled_pools()
            .map(|pool| pool.name.clone().unwrap_or_default())
            .collect()
    };
    let one_off = "container: {image: i, pools: {small: {labels: [s]}, big: {labels: [b], enabled: false}}}";
    assert_eq!(enabled(one_off), ["small"]);
    let all_off = "container: {image: i, enabled: false, pools: {small: {labels: [s], enabled: true}}}";
    assert_eq!(enabled(all_off), Vec::<String>::new());
    let section_off = container("container: {image: i, cpus: 6, enabled: false}");
    assert_eq!((section_off.section.cpus, section_off.enabled_pools().count()), (6, 0));
}

// Swift: ContainerDockerCacheConfigTests, ContainerCacheOptionsConfigTests.
#[test]
fn docker_in_a_container_is_a_switch_or_its_options() {
    let docker = |value: &str| {
        container(&format!("container: {{image: i, docker: {value}}}"))
            .section
            .docker
    };
    for (value, expected) in [
        ("true", Some(DOCKER)),
        ("yes", Some(DOCKER)),
        ("{}", Some(DOCKER)),
        ("{cache: true}", Some(DOCKER)),
        ("{cache: false}", Some(InnerDocker { cache: false, ..DOCKER })),
        (
            "{build_cache: true, build_cache_gb: 5}",
            Some(InnerDocker {
                build_cache: true,
                build_cache_gb: Some(5),
                ..DOCKER
            }),
        ),
        ("false", None),
        ("", None),
    ] {
        assert_eq!(docker(value), expected, "{value}");
    }
}

// Swift: ContainerDockerCacheConfigTests.testPoolsInheritTheSectionsWholeDockerValue.
#[test]
fn a_pool_has_all_of_the_sections_docker_or_none_of_it() {
    let container = container(
        "container: {image: i, docker: {cache: false}, pools: {inherits: {labels: [a]}, on: {labels: [b], docker: true}, \
         off: {labels: [c], docker: false}}}",
    );
    let docker = |name: &str| pool(&container, name).docker;
    assert_eq!(docker("inherits"), Some(InnerDocker { cache: false, ..DOCKER }));
    assert_eq!(docker("on"), Some(DOCKER));
    assert_eq!(docker("off"), None);
}

// Swift: ContainerPlatformConfigTests.testPoolsInheritThePlatformAndMayOverrideIt,
// testPoolsWithTheSameLabelsAreFineOnDifferentPlatforms.
#[test]
fn pools_with_the_same_labels_can_differ_in_their_platform() {
    let container = container(
        "container: {platform: linux/amd64, labels: [linux], pools: {x64: {image: a}, arm: {image: b, platform: \
         linux/arm64}}}",
    );
    let platforms: Vec<LinuxPlatform> = container.pools().iter().map(|pool| pool.platform).collect();
    assert_eq!(platforms, [Arm64, Amd64]);
}

// Swift: ToolchainTargetsTests, for what a container's runners register with.
#[test]
fn toolchains_add_their_labels_and_are_inherited() {
    let container = container(
        "container: {image: i, toolchains: {specs: [node@22]}, pools: {a: {labels: [a]}, b: {image: b, labels: [b], \
         toolchains: {specs: [go]}}, c: {image: c, toolchains: {specs: []}}}}",
    );
    let labels = |name: &str| pool(&container, name).advertised_labels();
    assert_eq!(labels("a"), Some(texts(&["a", "node", "node-22"])));
    assert_eq!(labels("b"), Some(texts(&["b"])));
    assert_eq!(labels("c"), None);
}

// Swift: ContainerPoolsConfigTests.testTheSectionKeysAreStillCheckedWithPools and the refusals of the other tests of
// `container:`.
#[test]
fn a_bad_section_is_refused() {
    assert_refused(&[
        (
            "container: {}",
            "container.image must not be empty (a Linux OCI image baked with runner agents)",
        ),
        (
            "container: {image: '', pools: {a: {image: i}}}",
            "container.image must not be empty (a Linux OCI image baked with runner agents)",
        ),
        (
            "container: {image: '--privileged'}",
            "container.image '--privileged' is not a valid image reference (letters, digits and . _ / : @ + -; no \
             leading dash)",
        ),
        (
            "container: {image: 'img --rm'}",
            "container.image 'img --rm' is not a valid image reference (letters, digits and . _ / : @ + -; no \
             leading dash)",
        ),
        (
            "container: {cpus: 0, pools: {a: {image: i}}}",
            "container.cpus must be >= 1",
        ),
        (
            "container: {image: i, memory_gb: 1}",
            "container.memory_gb must be >= 2",
        ),
        ("container: {image: i, disk_gb: 0}", "container.disk_gb must be >= 1"),
        (
            "container: {image: i, platform: linux/riscv64}",
            "container.platform must be linux/arm64 or linux/amd64, got \"linux/riscv64\"",
        ),
        (
            "container: {image: i, registry_cache_ttl_hours: -1}",
            "container.registry_cache_ttl_hours must be between 0 (cached layers never expire) and 87600, got -1",
        ),
        (
            "container: {image: i, registry_cache_ttl_hours: 87601}",
            "container.registry_cache_ttl_hours must be between 0 (cached layers never expire) and 87600, got 87601",
        ),
        (
            "container: {image: i, base_image: '-bad'}",
            "container.base_image must not start with '-' (an image like ubuntu:24.04 or debian:12)",
        ),
        (
            "container: {flags: ['--rm'], pools: {a: {image: i}}}",
            "container.flags must not set --rm: kinhin already removes each runner container when it stops",
        ),
        (
            "container: {image: i, provision_script: ' '}",
            "container.provision_script must not be empty (remove the key or point it at a script file)",
        ),
        (
            "container: {image: i, docker: sometimes}",
            "container.docker: must be true, false or a mapping such as { cache: false }",
        ),
        (
            "container: {image: i, docker: [cache]}",
            "container.docker: must be true, false or a mapping such as { cache: false }",
        ),
        (
            "container: {image: i, docker: {cache: sometimes}}",
            "container.docker.cache must be Bool",
        ),
        (
            "container: {image: i, docker: {cahce: false}}",
            "unknown key 'container.docker.cahce' — did you mean 'container.docker.cache'?. Unknown keys are \
             rejected so a typo cannot silently fall back to a default; remove the key, or prefix a top-level note \
             with 'x-'",
        ),
        (
            "container: {image: i, docker: {build_cache_gb: 0}}",
            "container.docker.build_cache_gb must be >= 1",
        ),
        (
            "container: {image: i, labels: [node], toolchains: {specs: [node@22]}}",
            "container.labels must not include 'node': kinhin adds it from this target's toolchains",
        ),
        (
            "container: {image: i, toolchains: {specs: [dotnet@8]}}",
            "container.toolchains: toolchains.specs: 'dotnet@8' names a version that dotnet's Linux installer \
             ignores; write 'dotnet'",
        ),
    ]);
}

// Swift: ContainerPoolsConfigTests.testEachPoolKeyIsCheckedUnderItsOwnPath, testPoolNamesMustBeLabelSafe,
// testAPoolNeedsAnImageFromItselfOrTheSection, testAnEmptyPoolsMapIsRejected,
// testAnUnknownPoolKeyIsRejectedWithASuggestion, testAPoolsBlankProvisionScriptIsRejected.
#[test]
fn a_bad_pool_is_refused() {
    assert_loads(&[
        "container: {image: i, pools: {a-1: {}}}",
        "container: {image: i, pools: {aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa: {}}}",
    ]);
    assert_refused(&[
        (
            "container: {image: i, pools: {}}",
            "container.pools must name at least one pool (remove it to run the container: section as one pool)",
        ),
        (
            "container: {image: i, pools: {Big: {}}}",
            "container.pools: 'Big' is not a valid pool name: use lowercase letters, digits and '-', starting and \
             ending with a letter or digit, at most 32 characters (it becomes the runner label \
             kinhin-container-<name>)",
        ),
        (
            "container: {image: i, pools: {'-big': {}}}",
            "container.pools: '-big' is not a valid pool name: use lowercase letters, digits and '-', starting and \
             ending with a letter or digit, at most 32 characters (it becomes the runner label \
             kinhin-container-<name>)",
        ),
        (
            "container: {image: i, pools: {big-: {}}}",
            "container.pools: 'big-' is not a valid pool name: use lowercase letters, digits and '-', starting and \
             ending with a letter or digit, at most 32 characters (it becomes the runner label \
             kinhin-container-<name>)",
        ),
        (
            "container: {image: i, pools: {aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa: {}}}",
            "container.pools: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' is not a valid pool name: use lowercase letters, \
             digits and '-', starting and ending with a letter or digit, at most 32 characters (it becomes the \
             runner label kinhin-container-<name>)",
        ),
        (
            "container: {pools: {a: {labels: [a]}}}",
            "container.pools.a.image is required when container.image is not set",
        ),
        (
            "container: {pools: {a: {image: '-x'}}}",
            "container.pools.a.image '-x' is not a valid image reference (letters, digits and . _ / : @ + -; no \
             leading dash)",
        ),
        (
            "container: {image: i, pools: {a: {cpu: 4}}}",
            "unknown key 'container.pools.a.cpu' — did you mean 'container.pools.a.cpus'?. Unknown keys are rejected \
             so a typo cannot silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
    ]);
}

// Swift: ContainerPoolsConfigTests.testEachPoolKeyIsCheckedUnderItsOwnPath.
#[test]
fn a_bad_value_in_a_pool_is_refused_by_its_own_key() {
    assert_refused(&[
        (
            "container: {image: i, pools: {a: {cpus: 0}}}",
            "container.pools.a.cpus must be >= 1",
        ),
        (
            "container: {image: i, pools: {a: {memory_gb: 1}}}",
            "container.pools.a.memory_gb must be >= 2",
        ),
        (
            "container: {image: i, pools: {a: {disk_gb: 0}}}",
            "container.pools.a.disk_gb must be >= 1",
        ),
        (
            "container: {image: i, pools: {a: {min_idle: -1}}}",
            "container.pools.a.min_idle must be >= 0",
        ),
        (
            "container: {image: i, pools: {a: {max: 0}}}",
            "container.pools.a.max must be >= 1",
        ),
        (
            "container: {image: i, pools: {a: {min_idle: 3, max: 2}}}",
            "container.pools.a.min_idle (3) must be <= container.pools.a.max (2)",
        ),
        (
            "container: {image: i, pools: {a: {platform: linux/riscv64}}}",
            "container.pools.a.platform must be linux/arm64 or linux/amd64, got \"linux/riscv64\"",
        ),
        (
            "container: {image: i, pools: {a: {flags: ['--cpus', '2']}}}",
            "container.pools.a.flags must not set --cpus: kinhin sets it from cpus",
        ),
        (
            "container: {image: i, pools: {a: {base_image: '-bad'}}}",
            "container.pools.a.base_image must not start with '-' (an image like ubuntu:24.04 or debian:12)",
        ),
        (
            "container: {image: i, pools: {a: {labels: ['']}}}",
            "container.pools.a.labels must not contain empty labels",
        ),
        (
            "container: {image: i, pools: {a: {provision_script: ' '}}}",
            "container.pools.a.provision_script must not be empty (remove the key or point it at a script file)",
        ),
        (
            "container: {image: i, pools: {a: {docker: {build_cache_gb: 0}}}}",
            "container.pools.a.docker.build_cache_gb must be >= 1",
        ),
        (
            "container: {image: i, pools: {a: {docker: {mirror: true}}}}",
            "unknown key 'container.pools.a.docker.mirror'. Unknown keys are rejected so a typo cannot silently fall \
             back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "container: {image: i, pools: {a: {labels: [Go], toolchains: {specs: [go@1.27]}}}}",
            "container.pools.a.labels must not include 'Go': kinhin adds it from this target's toolchains",
        ),
        (
            "container: {image: i, labels: [go], pools: {a: {toolchains: {specs: [go@1.27]}}}}",
            "container.labels (inherited by container.pools.a) must not include 'go': kinhin adds it from this \
             target's toolchains",
        ),
        (
            "container: {image: i, pools: {a: {toolchains: {specs: [dotnet@8]}}}}",
            "container.pools.a.toolchains: toolchains.specs: 'dotnet@8' names a version that dotnet's Linux \
             installer ignores; write 'dotnet'",
        ),
    ]);
}

// Swift: ContainerPoolsConfigTests.testTwoPoolsWithTheSameLabelsAreRejected, testOneImageCannotBeBakedFromTwoBases,
// testOneImageCannotBeBakedWithTwoProvisionScripts, ContainerPoolDefaultConfigTests.testTwoMarkedPoolsAreRejected,
// ContainerPlatformConfigTests.testTheLoaderRejects.
#[test]
fn two_pools_have_to_get_along() {
    assert_loads(&[
        // Toolchains that install nothing are like none.
        "container: {image: i, pools: {a: {labels: [a], toolchains: {specs: [], brew: []}}, b: {labels: [b]}}}",
        "container: {image: i, pools: {a: {labels: [a], toolchains: {stacks: [expo], specs: [node]}}, b: {labels: [b], \
         toolchains: {stacks: [expo], specs: [node]}}}}",
    ]);
    assert_refused(&[
        (
            "container: {image: i, pools: {a: {labels: [x, Y]}, b: {labels: [y, X]}}}",
            "container.pools a and b have the same labels and platform, so jobs could not tell them apart (give each \
             pool a label of its own)",
        ),
        (
            "container: {image: i, pools: {a: {}, b: {}}}",
            "container.pools a and b have the same labels and platform, so jobs could not tell them apart (give each \
             pool a label of its own)",
        ),
        (
            "container: {image: i, pools: {a: {labels: [a], default: true}, b: {labels: [b], default: true}}}",
            "container.pools a and b are marked default: true — one pool takes the jobs no pool's labels claim; keep \
             default: true on one of them (or on none, to use the pool with the fewest labels)",
        ),
        (
            "container: {image: i, pools: {a: {labels: [a], base_image: 'ubuntu:24.04'}, b: {labels: [b], \
             base_image: 'debian:12'}}}",
            "container.pools a and b both run image i but name different base_image values; one image is baked from \
             one base",
        ),
        (
            "container: {image: i, pools: {a: {labels: [a], provision_script: /a.sh}, b: {labels: [b]}}}",
            "container.pools a and b both run image i but resolve to different provision_script values; one image is \
             baked with one script (give a pool an image of its own)",
        ),
        (
            "container: {image: i, pools: {a: {}, b: {platform: linux/amd64}}}",
            "container.pools a and b both run image i but for different platforms; one image is baked for one \
             platform (give the linux/amd64 pool an image of its own)",
        ),
        // The tag that is left out is `latest`.
        (
            "container: {pools: {a: {image: 'i:latest'}, b: {image: i, platform: linux/amd64}}}",
            "container.pools a and b both run image i but for different platforms; one image is baked for one \
             platform (give the linux/amd64 pool an image of its own)",
        ),
        (
            "container: {image: i, pools: {a: {labels: [a], toolchains: {specs: [go]}}, b: {labels: [b]}}}",
            "container.pools a and b both run image i but resolve to different toolchains; one image is baked with \
             one set (give a pool an image of its own)",
        ),
        // The nearest pool with the image is named.
        (
            "container: {image: i, pools: {a: {labels: [a]}, b: {labels: [b]}, c: {labels: [c], provision_script: \
             /c.sh}}}",
            "container.pools b and c both run image i but resolve to different provision_script values; one image is \
             baked with one script (give a pool an image of its own)",
        ),
    ]);
}
