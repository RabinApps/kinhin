//! `min_idle` in all sections together: the idle runners have to fit where they are to run.

use crate::config::Config;
use crate::findings::Findings;
use crate::value::total;

/// How many macOS VMs Apple lets run at once on a Mac.
pub const MACOS_VMS: i64 = 2;

/// Checks the `min_idle` of everything that is enabled.
pub(crate) fn check(config: &Config, findings: &mut Findings) {
    let most = config.fleet.max_runners;
    let limit = i128::from(most);
    let warm = config.fleet.warm_pool;
    let default = config.image.min_idle;
    if config.tart_enabled {
        if total([default, warm]) > limit {
            findings.add(format!(
                "image_min_idle ({default}) plus warm_pool ({warm}) must be <= max_runners ({most})"
            ));
        }
        for image in &config.images {
            let (name, idle, warm) = (&image.name, image.min_idle, image.warm_pool);
            if total([idle, warm]) > limit {
                findings.add(format!(
                    "images: {name} min_idle ({idle}) plus its warm_pool ({warm}) must be <= max_runners ({most})"
                ));
            }
        }
    }
    for pool in config.enabled_pools() {
        if pool.min_idle > most {
            findings.add(format!(
                "{}.min_idle ({}) must be <= max_runners ({most})",
                pool.key(),
                pool.min_idle
            ));
        }
    }
    let docker = config.enabled_docker().map_or(0, |docker| docker.min_idle);
    if docker > most {
        findings.add(format!("docker.min_idle ({docker}) must be <= max_runners ({most})"));
    }
    let hyperv = config.enabled_hyperv().map_or(0, |hyperv| hyperv.min_idle);
    if hyperv > most {
        findings.add(format!("hyperv.min_idle ({hyperv}) must be <= max_runners ({most})"));
    }
    let images = || config.tart_images().filter(|_| config.tart_enabled);
    let pools = config.enabled_pools().map(|pool| pool.min_idle);
    let others = pools.chain([docker, hyperv]);
    let all = total(images().map(|image| image.min_idle).chain(others));
    if all > limit {
        let sections = if config.hyperv.is_some() {
            "docker: and hyperv:"
        } else {
            "image_min_idle, images:, container: (every pool) and docker:"
        };
        findings.add(format!(
            "min_idle across {sections} ({}) must be <= max_runners ({most})",
            in_words(all)
        ));
    }
    let macos = total(images().filter(|image| !image.is_linux()).map(|image| image.min_idle));
    if macos > i128::from(MACOS_VMS) {
        findings.add(format!(
            "min_idle on macOS Tart images (image_min_idle and images:) adds up to {}, but a Mac runs at most \
             {MACOS_VMS} macOS VMs at once, so the fleet could never keep that many idle",
            in_words(macos)
        ));
    }
}

/// A sum, as far as Swift can say it.
fn in_words(total: i128) -> String {
    if total > i128::from(i64::MAX) {
        format!("more than {}", i64::MAX)
    } else {
        total.to_string()
    }
}
