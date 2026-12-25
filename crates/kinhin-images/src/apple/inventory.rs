//! The images of Apple's `container`: what there is, and removing it. The Apple parts of `ImageInventory`.

use std::collections::BTreeSet;

use kinhin_domain::{RuntimeError, RuntimeId};
use kinhin_runtimes::{Error, Tool, firewall_init_image};
use serde::Deserialize;
use tokio_util::sync::CancellationToken;

use super::{AppleBake, AppleImages, COMMAND_TIMEOUT};
use crate::inventory::full_name;
use crate::updates::CONTAINER_PREFIX;
use crate::{ImageError, InstalledImage};

const FIREWALL_REPOSITORY: &str = "kinhin-firewall-init:";
const GIGABYTE: u64 = 1_000_000_000;
/// What a release says about an image that is not there.
const GONE: [&str; 3] = ["no such image", "not found", "does not exist"];

/// `container image list --format json`, as far as it is of use.
#[derive(Deserialize)]
struct Listed {
    configuration: Named,
    /// One for each architecture.
    #[serde(default)]
    variants: Vec<Variant>,
}

#[derive(Deserialize)]
struct Named {
    name: String,
}

#[derive(Deserialize)]
struct Variant {
    /// In bytes.
    size: Option<u64>,
}

/// `container list --all --format json`.
#[derive(Deserialize)]
struct Instance {
    configuration: InstanceConfiguration,
}

#[derive(Deserialize)]
struct InstanceConfiguration {
    id: String,
    image: Reference,
}

#[derive(Deserialize)]
struct Reference {
    reference: String,
}

impl AppleImages {
    /// Every image that has a name. `configured` are the images that the config wants.
    ///
    /// # Errors
    /// When `container` does not say which there are, or which of them are used: nothing may be removed then.
    pub async fn installed(
        &self,
        configured: &[AppleBake],
        cancel: &CancellationToken,
    ) -> Result<Vec<InstalledImage>, ImageError> {
        let tool = self.container.tool()?;
        let what = "container: listing images";
        let names = output(&tool, ["image", "list", "--quiet"], what, cancel).await?;
        let sizes = sizes(&tool, cancel).await?;
        let users = users(&tool, cancel).await?;
        let needed = self.needed(cancel).await?;
        let records = self.bench.baked.all().await;
        let configured = configured
            .iter()
            .flat_map(|bake| [&bake.linux.target, &bake.linux.base.reference]);
        let configured: BTreeSet<String> = configured.map(|name| full_name(name)).collect();
        let names: BTreeSet<&str> = names.lines().map(str::trim).filter(|name| !name.is_empty()).collect();
        let installed = names.into_iter().map(|name| {
            let full = full_name(name);
            let users = users.iter().filter(|user| is_same(&user.image.reference, name));
            let record = records.iter().find(|record| key_names(&record.image, name));
            InstalledImage {
                runtime: RuntimeId::AppleContainer,
                size_gb: sizes
                    .iter()
                    .find(|(image, _)| is_same(image, name))
                    .map(|(_, size)| *size),
                is_configured: configured.contains(&full),
                is_owned: record.is_some() || name.starts_with(FIREWALL_REPOSITORY),
                is_required: needed.has(name),
                used_by: users.map(|user| user.id.clone()).collect(),
                toolchains: record.and_then(|record| record.toolchains.clone()).unwrap_or_default(),
                name: name.to_owned(),
            }
        });
        Ok(installed.collect())
    }

    /// Whether there is an image with this name.
    pub(super) async fn has(&self, tool: &Tool, name: &str, cancel: &CancellationToken) -> Result<bool, ImageError> {
        let names = output(tool, ["image", "list", "--quiet"], "container: listing images", cancel).await?;
        Ok(names.lines().any(|line| is_same(line.trim(), name)))
    }

    /// Removes the images with these names, and says at the end which are still there. What they took of the disk is free
    /// after `container image prune`.
    ///
    /// # Errors
    /// [`ImageError::Deletion`] with those that `container` did not remove, and any error of the command itself.
    pub async fn remove(&self, names: &[String], cancel: &CancellationToken) -> Result<(), ImageError> {
        let tool = self.container.tool()?;
        let mut failures = Vec::new();
        for name in names {
            let command = tool.command(["image", "delete", name], COMMAND_TIMEOUT);
            let result = tool.run(&command, cancel).await?;
            let said = result.stderr.to_lowercase();
            if !result.succeeded() && !GONE.iter().any(|gone| said.contains(gone)) {
                failures.push(format!("container/{name}: {}", tool.excerpt(&result)));
                continue;
            }
            for record in self.bench.baked.all().await {
                if key_names(&record.image, name) {
                    self.bench.baked.forget(&record.image).await;
                }
            }
        }
        if failures.is_empty() {
            Ok(())
        } else {
            Err(ImageError::Deletion(failures))
        }
    }

    /// The images without which no container starts.
    async fn needed(&self, cancel: &CancellationToken) -> Result<Needed, ImageError> {
        match self.container.init_image(cancel).await {
            Ok(base) => Ok(Needed::These([
                full_name(&firewall_init_image(&base)),
                full_name(&base),
            ])),
            Err(RuntimeError::Cancelled) => Err(RuntimeError::Cancelled.into()),
            // An older release does not say it.
            Err(_) => Ok(Needed::AnyFirewall),
        }
    }
}

enum Needed {
    These([String; 2]),
    /// Nobody knows which.
    AnyFirewall,
}

impl Needed {
    fn has(&self, name: &str) -> bool {
        match self {
            Self::These(names) => names.contains(&full_name(name)),
            Self::AnyFirewall => name.starts_with(FIREWALL_REPOSITORY),
        }
    }
}

/// Whether the record with this key is that of the image `name`.
fn key_names(key: &str, name: &str) -> bool {
    key.strip_prefix(CONTAINER_PREFIX)
        .is_some_and(|known| full_name(known) == full_name(name))
}

/// Whether two lists of `container` may mean the same image. One of them leaves out the registry, so this does not look at
/// it: an image that is taken for a used one only stays.
fn is_same(one: &str, other: &str) -> bool {
    let without_registry = |name: &str| {
        let name = full_name(name);
        let rest = name
            .split_once('/')
            .filter(|(host, _)| host.contains(['.', ':']) || *host == "localhost");
        rest.map(|(_, rest)| rest.to_owned()).unwrap_or(name)
    };
    without_registry(one) == without_registry(other)
}

/// The size of each image in whole GB, at least 1. Without an answer that can be read there are none: nothing depends on it.
async fn sizes(tool: &Tool, cancel: &CancellationToken) -> Result<Vec<(String, u64)>, ImageError> {
    let command = tool.command(["image", "list", "--format", "json"], COMMAND_TIMEOUT);
    let result = tool.run(&command, cancel).await?;
    let listed: Vec<Listed> = serde_json::from_str(&result.stdout).unwrap_or_default();
    let sizes = listed.into_iter().filter_map(|image| {
        let sizes = image.variants.iter().filter_map(|variant| variant.size);
        let bytes = sizes.fold(0_u64, u64::saturating_add);
        let gigabytes = bytes.saturating_add(GIGABYTE / 2) / GIGABYTE;
        (bytes > 0).then(|| (image.configuration.name, gigabytes.max(1)))
    });
    Ok(sizes.collect())
}

/// Every container, also those that no longer run and those that are not kinhin's.
async fn users(tool: &Tool, cancel: &CancellationToken) -> Result<Vec<InstanceConfiguration>, ImageError> {
    let what = "container: listing containers";
    let listed = output(tool, ["list", "--all", "--format", "json"], what, cancel).await?;
    let instances: Vec<Instance> = serde_json::from_str(&listed).map_err(|source| {
        RuntimeError::from(Error::UnexpectedOutput {
            what: what.to_owned(),
            source,
        })
    })?;
    Ok(instances.into_iter().map(|instance| instance.configuration).collect())
}

async fn output<const N: usize>(
    tool: &Tool,
    arguments: [&str; N],
    what: &str,
    cancel: &CancellationToken,
) -> Result<String, ImageError> {
    let result = tool.run(&tool.command(arguments, COMMAND_TIMEOUT), cancel).await?;
    Ok(tool.require(result, what)?.stdout)
}

#[cfg(test)]
mod tests {
    use super::is_same;

    // AppleContainerRuntimeTests.testImageSizesCoverEveryNameForm
    #[test]
    fn an_image_has_several_names() {
        for (one, other) in [
            ("docker.io/library/alpine:3.20", "alpine:3.20"),
            ("ghcr.io/me/ci:latest", "me/ci"),
            ("localhost:5000/ci", "ci:latest"),
            ("localhost/ci:1", "ci:1"),
        ] {
            assert!(is_same(one, other), "{one} and {other}");
        }
        assert!(!is_same("ci:1", "ci"));
        assert!(!is_same("me/ci", "ci"));
    }
}
