//! `runtimes:`, and what each host can run.

use std::collections::BTreeMap;

use kinhin_config::{Route, Runtimes};
use kinhin_domain::HostOs::{self, Linux, MacOs, Windows};
use kinhin_domain::RuntimeId::{self, AppleContainer, Docker, Host, Tart};

use crate::support::{assert_loads, assert_refused, assert_refused_on, config, read_on};

fn route(pattern: &str, runtime: RuntimeId) -> Route {
    Route {
        pattern: pattern.to_owned(),
        runtime,
        isolation: None,
    }
}

#[test]
fn the_section_is_read_and_has_defaults() {
    let minimal = Runtimes {
        default: Tart,
        budget: BTreeMap::new(),
        routes: Vec::new(),
        tart_enabled: true,
        borrow_idle: false,
    };
    assert_eq!(config("runtimes: {}").runtimes, Some(minimal));
    let full = Runtimes {
        default: AppleContainer,
        budget: BTreeMap::from([(AppleContainer, 0.75), (Docker, 0.25)]),
        routes: vec![
            route("acme/api@Nightly Build", Docker),
            route("acme/api", AppleContainer),
            route("acme/scripts", Host),
        ],
        tart_enabled: false,
        borrow_idle: true,
    };
    let text = "container: {image: c}\ndocker: {image: d}\nruntimes: {default: appleContainer, budget: {docker: 0.25, \
                appleContainer: 0.75}, routes: [{pattern: acme/api@Nightly Build, runtime: docker}, {pattern: acme/api, \
                runtime: appleContainer}, {pattern: acme/scripts, runtime: host, consent: true}], tart: {enabled: \
                false}, borrow_idle: true}";
    let config = config(text);
    assert_eq!(config.runtimes, Some(full));
    assert!(!config.tart_enabled);
}

// Swift: ConfigTests' and ConfigValidationMessagesTests' cases of `runtimes:`.
#[test]
fn a_route_names_a_repository_and_a_runtime() {
    // Kept as Swift has it: slashes and signs too many do not matter.
    assert_loads(&["runtimes: {routes: [{pattern: /a//b/, runtime: tart}, {pattern: '@a/b@x@y', runtime: tart}]}"]);
    assert_refused(&[
        (
            "runtimes: {routes: [{runtime: tart}]}",
            "runtimes.routes entries need a non-empty pattern",
        ),
        (
            "runtimes: {routes: [{pattern: a/b}]}",
            "runtimes.routes entry 'a/b' needs a runtime",
        ),
        (
            "runtimes: {routes: [{pattern: acme, runtime: tart}]}",
            "runtimes.routes pattern 'acme' must be owner/name (or owner/name@Workflow)",
        ),
        (
            "runtimes: {routes: [{pattern: acme@CI, runtime: tart}]}",
            "runtimes.routes pattern 'acme@CI' must be owner/name@Workflow or owner/name",
        ),
        (
            "runtimes: {routes: [{pattern: a/b/c, runtime: tart}]}",
            "runtimes.routes pattern 'a/b/c' must be owner/name (or owner/name@Workflow)",
        ),
        (
            "runtimes: {routes: [{pattern: '@', runtime: tart}]}",
            "runtimes.routes pattern '@' must be owner/name@Workflow or owner/name",
        ),
        (
            "runtimes: {routes: [{pattern: a/b, runtime: tart}, {pattern: a/b, runtime: tart}]}",
            "duplicate runtimes.routes pattern 'a/b'",
        ),
        (
            "runtimes: {routes: [{pattern: a/b, runtime: host}]}",
            "runtimes.routes entry 'a/b' targets runtime 'host' — jobs run directly on your Mac, unisolated. Review \
             the risk, then add \"consent: true\" to the route",
        ),
        (
            "runtimes: {routes: [{pattern: a/b, runtime: host, consent: false}]}",
            "runtimes.routes entry 'a/b' targets runtime 'host' — jobs run directly on your Mac, unisolated. Review \
             the risk, then add \"consent: true\" to the route",
        ),
        (
            "runtimes: {routes: [{pattern: a/b, runtime: tart, consent: true}]}",
            "runtimes.routes entry 'a/b': consent applies to host routes only",
        ),
        (
            "runtimes: {routes: [{pattern: a/b, runtime: dokcer}]}",
            "runtimes: unknown runtime 'dokcer' — did you mean 'docker'? (known: tart, appleContainer, docker, host)",
        ),
    ]);
}

#[test]
fn a_runtime_that_is_named_has_to_be_there() {
    assert_refused(&[
        (
            "runtimes: {default: tarts}",
            "runtimes: unknown runtime 'tarts' — did you mean 'tart'? (known: tart, appleContainer, docker, host)",
        ),
        (
            "runtimes: {default: host}",
            "runtimes.default cannot be 'host' — host execution is opt-in per route (with consent: true)",
        ),
        (
            "runtimes: {budget: {vmware: 0.5}}",
            "runtimes: unknown runtime 'vmware' (known: tart, appleContainer, docker, host)",
        ),
        (
            "runtimes: {default: docker}",
            "runtimes routes reference 'docker' but no docker: section is configured (it needs an image)",
        ),
        (
            "runtimes: {budget: {appleContainer: 0.5}}",
            "runtimes routes reference 'appleContainer' but no container: section is configured (it needs an image)",
        ),
        (
            "runtimes: {routes: [{pattern: a/b, runtime: appleContainer}]}",
            "runtimes routes reference 'appleContainer' but no container: section is configured (it needs an image)",
        ),
    ]);
}

#[test]
fn a_budget_is_shares_of_one_host() {
    assert_loads(&[
        "docker: {image: d}\nruntimes: {budget: {tart: 0.5, docker: 0.5}}",
        "runtimes: {budget: {tart: 1}}",
    ]);
    assert_refused(&[
        (
            "runtimes: {budget: {tart: 0}}",
            "runtimes.budget weights must be in (0, 1], got tart: 0.0",
        ),
        (
            "runtimes: {budget: {tart: -0.5}}",
            "runtimes.budget weights must be in (0, 1], got tart: -0.5",
        ),
        (
            "runtimes: {budget: {tart: 1.5}}",
            "runtimes.budget weights must be in (0, 1], got tart: 1.5",
        ),
        (
            "runtimes: {budget: {tart: .nan}}",
            "runtimes.budget weights must be in (0, 1], got tart: nan",
        ),
        (
            "docker: {image: d}\nruntimes: {budget: {tart: 0.75, docker: 0.5}}",
            "runtimes.budget weights sum to 1.25 — the total must be <= 1.0",
        ),
    ]);
}

// Swift: PoolEnabledConfigTests.
#[test]
fn jobs_only_go_to_runtimes_that_are_on() {
    // A share for a runtime that is off is ignored.
    assert_loads(&["docker: {image: d, enabled: false}\nruntimes: {budget: {docker: 0.5}}"]);
    assert_refused(&[
        (
            "container: {image: c, enabled: false}\nruntimes: {default: appleContainer, tart: {enabled: false}}",
            "every pool is disabled — keep at least one of runtimes.tart, container or docker enabled",
        ),
        (
            "runtimes: {tart: {enabled: false}}",
            "every pool is disabled — keep at least one of runtimes.tart, container or docker enabled",
        ),
        (
            "docker: {image: d, enabled: false}\nruntimes: {routes: [{pattern: a/b, runtime: docker}]}",
            "runtimes routes or default reference 'docker' but docker.enabled is false — enable it or point the \
             route/default at an enabled pool",
        ),
        (
            "container: {image: c, pools: {a: {enabled: false}}}\nruntimes: {default: appleContainer}",
            "runtimes routes or default reference 'appleContainer' but container.enabled is false or every container \
             pool is disabled — enable it or point the route/default at an enabled pool",
        ),
        (
            "container: {image: c}\nruntimes: {tart: {enabled: false}}",
            "runtimes routes or default reference 'tart' but runtimes.tart.enabled is false — enable it or point the \
             route/default at an enabled pool",
        ),
        (
            "runtimes: {tart: {enable: false}}",
            "unknown key 'runtimes.tart.enable' — did you mean 'runtimes.tart.enabled'?. Unknown keys are rejected \
             so a typo cannot silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
    ]);
}

// Swift: HostRuntimesTests.
#[test]
fn a_host_without_tart_runs_jobs_in_docker() {
    for os in [Linux, Windows] {
        let config = read_on("docker: {image: ci}", os).unwrap();
        assert!(!config.tart_enabled);
        let runtimes = config.runtimes.unwrap();
        assert_eq!(
            (runtimes.default, runtimes.tart_enabled, runtimes.borrow_idle),
            (Docker, false, false)
        );
        assert_eq!((runtimes.budget.len(), runtimes.routes.len()), (0, 0));
    }
    // They have the host mode too. In Swift Linux does not.
    let routed = "docker: {image: ci}\nruntimes: {routes: [{pattern: a/b, runtime: host, consent: true}]}";
    for os in [Linux, Windows] {
        assert!(read_on(routed, os).unwrap().uses_host());
    }
    // Whoever allows it has to know what they allow.
    let refused = "docker: {image: ci}\nruntimes: {routes: [{pattern: a/b, runtime: host}]}";
    for (os, message) in [
        (
            Linux,
            "runtimes.routes entry 'a/b' targets runtime 'host' — jobs run directly on this Linux host, unisolated. \
             Such a job runs as the user that runs kinhin: it can read all files of that user, also kinhin's tokens, \
             and use Docker if that user can. Review the risk, then add \"consent: true\" to the route",
        ),
        (
            Windows,
            "runtimes.routes entry 'a/b' targets runtime 'host' — jobs run directly on this Windows PC, unisolated. \
             Such a job runs as the user that runs kinhin: it can read all files of that user, also kinhin's tokens, \
             and use Docker if that user can. Review the risk, then add \"consent: true\" to the route",
        ),
    ] {
        assert_refused_on(os, &[(refused, message)]);
    }
    let mac = "docker: {image: ci}\nruntimes: {default: tart}";
    assert!(read_on(mac, MacOs).is_ok());
    assert_refused_on(
        HostOs::Linux,
        &[
            (
                "max_runners: 2",
                "a Linux host runs jobs in Docker — add a docker: section with an image",
            ),
            (
                "docker: {image: ci, enabled: false}",
                "a Linux host runs jobs in Docker — add a docker: section with an image",
            ),
            (
                "container: {image: ci}\ndocker: {image: ci}",
                "container: is Mac only — use a docker: section on a Linux host",
            ),
            (
                "docker: {image: ci}\nruntimes: {default: tart}",
                "runtimes routes or default reference 'tart' but runtimes.tart.enabled is false — enable it or point \
                 the route/default at an enabled pool",
            ),
            (
                "docker: {image: ci}\nruntimes: {tart: {enabled: true}}",
                "runtimes: 'tart' is Mac only — a Linux host runs 'docker'",
            ),
            (
                "docker: {image: ci}\nruntimes: {routes: [{pattern: a/b, runtime: tart}]}",
                "runtimes routes or default reference 'tart' but runtimes.tart.enabled is false — enable it or point \
                 the route/default at an enabled pool",
            ),
        ],
    );
    assert_refused_on(
        HostOs::Windows,
        &[
            (
                "max_runners: 2",
                "a Windows PC runs jobs in Docker or in Hyper-V VMs — add a docker: or a hyperv: section with an image",
            ),
            (
                "container: {image: ci}\ndocker: {image: ci}",
                "container: is Mac only — use a docker: section on a Windows PC",
            ),
            (
                "docker: {image: ci}\nruntimes: {tart: {enabled: true}}",
                "runtimes: 'tart' is Mac only — a Windows PC runs 'docker' and 'hyperV'",
            ),
        ],
    );
}

/// `tartEnabled` in Swift.
#[test]
fn vms_are_the_last_resort_unless_runtimes_are_named() {
    for (text, expected) in [
        ("labels: [x]", true),
        ("docker: {image: d}", false),
        ("docker: {image: d, enabled: false}", true),
        ("container: {image: c}", false),
        ("container: {image: c}\nruntimes: {default: tart}", true),
        (
            "docker: {image: d}\nruntimes: {default: docker, tart: {enabled: false}}",
            false,
        ),
    ] {
        assert_eq!(config(text).uses_tart(), expected, "{text}");
    }
}
