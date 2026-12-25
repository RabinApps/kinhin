//! Apple's `container` in the report: `SetupStatusComputer.containerChecks`. Its rows appear when the config uses it.

use kinhin_config::Container;
use kinhin_domain::RuntimeHealth;
use kinhin_fleet::PoolWithoutRoom;
use kinhin_plan::scale::Budget;
use kinhin_schema::rpc::{DoctorReplyCheck, DoctorReplyContainer, DoctorReplyContainerPool};

use super::check;
use crate::ContainerFindings;
use crate::workshop::container_images;

/// The rows for the runners of `container`.
pub(crate) fn checks(container: &Container, found: &ContainerFindings) -> Vec<DoctorReplyCheck> {
    let is_ready = found.health.is_ready();
    let (detail, action) = match (&found.health, &found.blocked) {
        (RuntimeHealth::Ready, _) => ("installed and the container system is running", None),
        (RuntimeHealth::Missing { .. }, Some(why)) => (why.as_str(), None),
        (RuntimeHealth::Missing { .. }, None) => (
            "the container CLI is required for Linux container runners",
            Some("install_container_cli"),
        ),
        (RuntimeHealth::Broken(why) | RuntimeHealth::TimedOut(why), _) => {
            (why.as_str(), Some("start_container_system"))
        }
    };
    let mut checks = vec![check("container-cli", "Apple container", is_ready, detail, action)];
    // The container system also runs without a kernel, and then no container can start.
    if is_ready && !found.has_kernel {
        checks.push(check(
            "container-kernel",
            "Container Linux kernel",
            false,
            "not installed — Linux containers can't start without it (a one-time download)",
            Some("install_container_kernel"),
        ));
    }
    let names = container_images(container).join("', '");
    let (is_there, detail) = match &found.missing_images {
        None => (false, "run after the container system is running".to_owned()),
        Some(Ok(missing)) if missing.is_empty() => (true, format!("image '{names}' found")),
        // Swift names all of them.
        Some(Ok(missing)) => (false, format!("image '{}' not local yet", missing.join("', '"))),
        Some(Err(why)) => (false, unknown(&names, why)),
    };
    let action = (!is_there).then_some("prepare_container_image");
    checks.push(check(
        "container-image",
        "Container image prepared",
        is_there,
        detail,
        action,
    ));
    checks
}

/// The section `container`: `containerSection` in `DoctorReportBuilder+RuntimeSections.swift`. `stuck` are the pools without
/// room for one instance, and `budget` is what all of them share.
pub(super) fn section(
    container: &Container,
    found: &ContainerFindings,
    stuck: &[PoolWithoutRoom],
    budget: Option<Budget>,
) -> DoctorReplyContainer {
    let missing = found.missing_images.as_ref().and_then(|missing| missing.as_ref().ok());
    let has = |image: &String| missing.is_some_and(|missing| !missing.contains(image));
    let (state, problem) = match (&found.health, &found.blocked) {
        (RuntimeHealth::Ready, _) => ("ready", None),
        (RuntimeHealth::Missing { .. }, Some(why)) => ("missing", Some(why.clone())),
        (RuntimeHealth::Missing { fix, .. }, None) => ("missing", Some(fix.clone())),
        (RuntimeHealth::Broken(why) | RuntimeHealth::TimedOut(why), _) => ("broken", Some(why.clone())),
    };
    let unbuilt = container.enabled_pools().find(|pool| !has(&pool.image));
    let prepare = unbuilt.map(|pool| match &pool.name {
        Some(name) => format!("kinhin image prepare --container --pool {name}"),
        None => format!("kinhin image prepare --container --target {}", pool.image),
    });
    let fits = |name: &str| !stuck.iter().any(|pool| pool.container_pool.as_deref() == Some(name));
    let budget = budget.unwrap_or_default();
    let pools = container.enabled_pools().filter_map(|pool| {
        let name = pool.name.as_ref()?;
        Some(DoctorReplyContainerPool {
            budget_cpu: budget.cpu,
            budget_memory_gb: budget.memory_gb,
            cpus: pool.cpus,
            docker: pool.docker.is_some(),
            fits: fits(name),
            image: pool.image.clone(),
            image_found: has(&pool.image),
            max: pool.max,
            memory_gb: pool.memory_gb,
            name: name.clone(),
            platform: pool.platform.as_str().to_owned(),
        })
    });
    let pools: Vec<_> = pools.collect();
    DoctorReplyContainer {
        fix: problem.or(prepare),
        image: unbuilt.unwrap_or_else(|| container.default_pool()).image.clone(),
        image_found: unbuilt.is_none(),
        ok: found.health.is_ready(),
        pools: (!pools.is_empty()).then_some(pools),
        state: state.to_owned(),
    }
}

/// Why nobody knows whether the images `names` are there. One that is only missing has no problem.
pub(crate) fn image_problem(names: &str, missing: Option<&Result<Vec<String>, String>>) -> Option<String> {
    match missing {
        Some(Ok(_)) => None,
        Some(Err(why)) => Some(unknown(names, why)),
        None => Some(unknown(names, "Apple container does not answer")),
    }
}

fn unknown(names: &str, why: &str) -> String {
    format!("could not look for image '{names}': {why}")
}

#[cfg(test)]
mod tests {
    use std::path::PathBuf;

    use super::*;
    use crate::doctor::tests::{apple_config, container_found};

    /// The rows for the default pool and one more, as identity, whether it is fine, text and repair.
    fn rows(found: &ContainerFindings) -> Vec<(String, bool, String, Option<String>)> {
        let config = apple_config("container: {pools: {big: {image: big, labels: [b]}, small: {image: small}}}");
        let rows = checks(config.container.as_ref().unwrap(), found);
        rows.into_iter()
            .map(|row| (row.id, row.ok, row.detail, row.action))
            .collect()
    }

    fn row(id: &str, ok: bool, detail: &str, action: Option<&str>) -> (String, bool, String, Option<String>) {
        (id.to_owned(), ok, detail.to_owned(), action.map(str::to_owned))
    }

    /// `SetupStatusComputerTests`
    #[test]
    fn each_row_says_what_is_in_the_way() {
        let good = container_found();
        let (cli, kernel, image) = ("container-cli", "container-kernel", "container-image");
        let works = row(cli, true, "installed and the container system is running", None);
        let prepare = Some("prepare_container_image");
        assert_eq!(
            rows(&good),
            [works.clone(), row(image, true, "image 'big', 'small' found", None)]
        );

        let found = ContainerFindings {
            has_kernel: false,
            missing_images: Some(Ok(vec!["small".to_owned()])),
            ..good.clone()
        };
        let no_kernel = "not installed — Linux containers can't start without it (a one-time download)";
        let expected = [
            works.clone(),
            row(kernel, false, no_kernel, Some("install_container_kernel")),
            row(image, false, "image 'small' not local yet", prepare),
        ];
        assert_eq!(rows(&found), expected);

        let found = ContainerFindings {
            missing_images: Some(Err("denied".to_owned())),
            ..good.clone()
        };
        let unknown = "could not look for image 'big', 'small': denied";
        assert_eq!(rows(&found), [works, row(image, false, unknown, prepare)]);

        let later = row(image, false, "run after the container system is running", prepare);
        let missing = RuntimeHealth::Missing {
            tool: "container".to_owned(),
            fix: "install it".to_owned(),
        };
        let required = "the container CLI is required for Linux container runners";
        for (health, blocked, detail, action) in [
            (missing.clone(), None, required, Some("install_container_cli")),
            (missing, Some("too old"), "too old", None),
            (
                RuntimeHealth::Broken("it sleeps".to_owned()),
                None,
                "it sleeps",
                Some("start_container_system"),
            ),
            (
                RuntimeHealth::TimedOut("it is slow".to_owned()),
                None,
                "it is slow",
                Some("start_container_system"),
            ),
        ] {
            let found = ContainerFindings {
                program: Some(PathBuf::from("container")),
                health,
                blocked: blocked.map(str::to_owned),
                has_kernel: false,
                missing_images: None,
            };
            assert_eq!(rows(&found), [row(cli, false, detail, action), later.clone()]);
        }
    }
}
