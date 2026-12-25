//! The scripts that the config names for images. A script that is missing or empty makes `image prepare` fail, so it is
//! looked at the same way. `SetupStatusComputer.provisionScriptCheck`.

use std::collections::BTreeSet;
use std::path::{Path, PathBuf};

use kinhin_config::{Config, Container};
use kinhin_core::os::Os;
use kinhin_domain::HostOs;
use kinhin_images::{ImageError, find_script};
use kinhin_schema::rpc::DoctorReplyCheck;

use super::check;

/// A script that the config names.
struct Named<'a> {
    id: String,
    title: String,
    /// What to change in the config.
    key: String,
    path: &'a str,
}

/// A row for each script of a runtime that `config` uses on `system`. `~` in a path is `home`.
pub(crate) fn checks(system: HostOs, config: &Config, os: &dyn Os, home: &Path) -> Vec<DoctorReplyCheck> {
    named(system, config)
        .iter()
        .map(|script| row(script, find_script(os, script.path, home)))
        .collect()
}

fn row(script: &Named<'_>, found: Result<PathBuf, ImageError>) -> DoctorReplyCheck {
    let Named { id, title, key, .. } = script;
    let detail = match found {
        Ok(path) => return check(id, title, true, format!("script found: {}", path.display()), None),
        Err(ImageError::EmptyProvisionScript { path }) => {
            format!("{path} is empty — add commands or remove {key} from config.yaml")
        }
        // It has the path and the reason, where Swift only has the path.
        Err(error) => format!("{error} — fix {key} in config.yaml"),
    };
    check(id, title, false, detail, Some("repair_provision_script"))
}

fn named(system: HostOs, config: &Config) -> Vec<Named<'_>> {
    let is_mac = system == HostOs::MacOs;
    let mut scripts = Vec::new();
    if is_mac && config.uses_tart() {
        scripts.extend(of_tart(config));
    }
    let docker = config.docker.as_ref().filter(|docker| docker.enabled);
    scripts.extend(
        docker
            .and_then(|docker| docker.provision_script.as_deref())
            .map(|path| Named {
                id: "docker-provision-script".to_owned(),
                title: "Docker provision script".to_owned(),
                key: "docker.provision_script".to_owned(),
                path,
            }),
    );
    let container = config.container.as_ref().filter(|_| is_mac);
    scripts.extend(container.into_iter().flat_map(of_containers));
    scripts
}

fn of_tart(config: &Config) -> Vec<Named<'_>> {
    let tart = &config.guest.tart;
    let guests = [
        ("macos", "macOS", &tart.macos_provision_script),
        ("linux", "Linux", &tart.linux_provision_script),
    ];
    let guests = guests.into_iter().filter_map(|(guest, title, path)| {
        Some(Named {
            id: format!("tart-{guest}-provision-script"),
            title: format!("{title} VM provision script"),
            key: format!("tart.{guest}.provision_script"),
            path: path.as_deref()?,
        })
    });
    let images = config.images.iter().filter_map(|image| {
        let name = &image.name;
        Some(Named {
            id: format!("image-provision-script-{name}"),
            title: format!("Image {name} provision script"),
            key: format!("provision_script on images: {name}"),
            path: image.provision_script.as_deref()?,
        })
    });
    guests.chain(images).collect()
}

/// Each script once, by the first key that names it.
fn of_containers(container: &Container) -> Vec<Named<'_>> {
    // A pool has the script of the section unless it names another one.
    let section = Some(&container.section).filter(|section| section.enabled);
    let mut seen = BTreeSet::new();
    let pools = section.into_iter().chain(container.enabled_pools());
    let named = pools.filter_map(|pool| {
        let path = pool.provision_script.as_deref()?;
        let (suffix, title, key) = pool.name.as_deref().map_or_else(Default::default, |name| {
            (format!("-{name}"), format!(" pool {name}"), format!(".pools.{name}"))
        });
        seen.insert(path).then(|| Named {
            id: format!("container-provision-script{suffix}"),
            title: format!("Container{title} provision script"),
            key: format!("container{key}.provision_script"),
            path,
        })
    });
    named.collect()
}
