//! What images there are, and removing them. Ported from `ImageInventory`, `ImageDeletePlan` and `ImagePrunePlan`. This
//! file has the plans, which are the same for every runtime, and the images of Docker.
//!
//! Swift's prune offers every image that no runner uses, also those of the user's other work. Here it offers only what
//! kinhin made.

use std::collections::BTreeSet;
use std::time::Duration;

use kinhin_domain::{InstanceNaming, RuntimeId};
use kinhin_runtimes::{Tool, firewall_image};
use tokio_util::sync::CancellationToken;

use crate::bake::is_idle_command;
use crate::{DockerImages, ImageError};

const COMMAND_TIMEOUT: Duration = Duration::from_mins(2);
const FIREWALL_REPOSITORY: &str = "kinhin-firewall:";

/// An image that a runtime has.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct InstalledImage {
    /// What it is an image of.
    pub runtime: RuntimeId,
    /// Its name, for Docker with its tag.
    pub name: String,
    /// Its size, rounded to whole GB, at least 1.
    pub size_gb: Option<u64>,
    /// Whether the config names it: it is what runners start from, or what that is made from.
    pub is_configured: bool,
    /// Whether kinhin made it.
    pub is_owned: bool,
    /// Whether containers cannot start without it, whatever the config says.
    pub is_required: bool,
    /// The containers that were started from it, also those that no longer run. For Tart the VMs that may have been: it does
    /// not say from which image a VM was cloned.
    pub used_by: Vec<String>,
    /// The toolchains kinhin installed in it.
    pub toolchains: Vec<String>,
}

/// Why an image is not removed.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Refusal {
    /// There is none of that name.
    Unknown(String),
    /// The name is that of a container.
    NotAnImage(String),
    /// Something uses it.
    InUse(String),
}

impl InstalledImage {
    /// Whether `name` stands for it. For containers there are several names for the same image, for Tart one.
    #[must_use]
    pub fn is_named(&self, name: &str) -> bool {
        self.name == name || (self.runtime != RuntimeId::Tart && full_name(&self.name) == full_name(name))
    }
}

impl Refusal {
    /// The text for the user.
    #[must_use]
    pub fn text(&self) -> &str {
        match self {
            Self::Unknown(text) | Self::NotAnImage(text) | Self::InUse(text) => text,
        }
    }
}

impl DockerImages {
    /// Every image that has a name. `configured` are those that the config names.
    ///
    /// # Errors
    /// When Docker does not say which there are, or which of them are used: nothing may be removed then.
    pub async fn installed(
        &self,
        configured: &[&str],
        cancel: &CancellationToken,
    ) -> Result<Vec<InstalledImage>, ImageError> {
        let tool = self.tool()?;
        let images = ["images", "--format", "{{.Repository}}:{{.Tag}}\t{{.Size}}"];
        let images = lines(&tool, images, "docker: listing images", cancel).await?;
        let users = ["ps", "--all", "--format", "{{.Names}}\t{{.Image}}"];
        let users = lines(&tool, users, "docker: listing containers", cancel).await?;
        let records = self.bench.baked.all().await;
        let configured: BTreeSet<String> = configured.iter().map(|name| full_name(name)).collect();
        let needed = firewall_image();
        let mut installed = Vec::new();
        for (name, size) in images.into_iter().filter(|(name, _)| !name.contains("<none>")) {
            let full = full_name(&name);
            let is_same = |other: &str| full_name(other) == full;
            let users = users.iter().filter(|(_, image)| is_same(image));
            let record = records
                .iter()
                .find(|record| record.image.strip_prefix("docker:").is_some_and(is_same));
            // Somebody may have given the name to an image of theirs since.
            let is_owned = name.starts_with(FIREWALL_REPOSITORY)
                || (record.is_some() && has_idle_command(&tool, &name, cancel).await?);
            installed.push(InstalledImage {
                runtime: RuntimeId::Docker,
                size_gb: gigabytes(&size),
                is_configured: configured.contains(&full),
                is_owned,
                is_required: name == needed,
                used_by: users.map(|(container, _)| container.clone()).collect(),
                toolchains: record.and_then(|record| record.toolchains.clone()).unwrap_or_default(),
                name,
            });
        }
        Ok(installed)
    }

    /// Removes the images with these names, and says at the end which are still there.
    ///
    /// # Errors
    /// [`ImageError::Deletion`] with those that Docker did not remove, and any error of Docker itself.
    pub async fn remove(&self, names: &[String], cancel: &CancellationToken) -> Result<(), ImageError> {
        let tool = self.tool()?;
        let mut failures = Vec::new();
        for name in names {
            let command = tool.command(["image", "rm", name], COMMAND_TIMEOUT);
            let result = tool.run(&command, cancel).await?;
            if result.succeeded() || result.stderr.to_lowercase().contains("no such image") {
                for record in self.bench.baked.all().await {
                    if record
                        .image
                        .strip_prefix("docker:")
                        .is_some_and(|known| full_name(known) == full_name(name))
                    {
                        self.bench.baked.forget(&record.image).await;
                    }
                }
            } else {
                failures.push(format!("docker/{name}: {}", tool.excerpt(&result)));
            }
        }
        if failures.is_empty() {
            Ok(())
        } else {
            Err(ImageError::Deletion(failures))
        }
    }
}

/// The images that `kinhin image prune` offers to remove: those kinhin made, that the config no longer names and nothing
/// uses.
#[must_use]
pub fn plan_prune(installed: &[InstalledImage]) -> Vec<&InstalledImage> {
    let is_free = |image: &&InstalledImage| {
        image.is_owned && !image.is_configured && !image.is_required && image.used_by.is_empty()
    };
    installed.iter().filter(is_free).collect()
}

/// The images to remove when the user names `names`, or why some of them cannot go. Then none goes. A name that two runtimes
/// use stands for both images, as in Swift.
///
/// # Errors
/// Every [`Refusal`].
pub fn plan_deletion(
    names: &[String],
    installed: &[InstalledImage],
    naming: &InstanceNaming,
) -> Result<Vec<InstalledImage>, Vec<Refusal>> {
    let mut targets = Vec::new();
    let mut refusals = Vec::new();
    for name in names.iter().collect::<BTreeSet<_>>() {
        let found: Vec<_> = installed.iter().filter(|image| image.is_named(name)).collect();
        let users: Vec<_> = found.iter().flat_map(|image| &image.used_by).cloned().collect();
        if !users.is_empty() {
            refusals.push(Refusal::InUse(format!(
                "'{name}' is in use by {} runner(s): {} — stop the fleet first: kinhin stop",
                users.len(),
                users.join(", ")
            )));
        } else if !found.is_empty() {
            targets.extend(found.into_iter().cloned());
        } else if InstanceNaming::bakes().is_ours(name) {
            refusals.push(Refusal::NotAnImage(format!(
                "'{name}' is the container or VM of an image that is being made, or that was not finished"
            )));
        } else if naming.existing_instance_id(name).is_ok() {
            refusals.push(Refusal::NotAnImage(format!(
                "'{name}' is a runner VM, not an image — remove it with `kinhin cleanup --vms`"
            )));
        } else {
            refusals.push(Refusal::Unknown(format!(
                "no installed image named '{name}'{} — run `kinhin image list` to see what is installed",
                suggestion(name, installed)
            )));
        }
    }
    if refusals.is_empty() {
        Ok(targets)
    } else {
        Err(refusals)
    }
}

/// `did you mean …`, from the names that are there.
fn suggestion(name: &str, installed: &[InstalledImage]) -> String {
    let names = installed.iter().map(|image| image.name.as_str());
    let close: BTreeSet<&str> = names
        .filter(|other| other.contains(name) || name.contains(other))
        .collect();
    if close.is_empty() {
        return String::new();
    }
    let more = if close.len() > 3 { ", …" } else { "" };
    let shown: Vec<&str> = close.into_iter().take(3).collect();
    format!(" (did you mean: {}{more}?)", shown.join(", "))
}

/// The name as the runtimes of containers write it, with a tag. `ubuntu`, `ubuntu:latest` and `docker.io/library/ubuntu` are the same image.
pub(crate) fn full_name(name: &str) -> String {
    let short = name.strip_prefix("docker.io/").unwrap_or(name);
    let short = short.strip_prefix("library/").unwrap_or(short);
    let last = short.rsplit('/').next().unwrap_or(short);
    let tag = if last.contains([':', '@']) { "" } else { ":latest" };
    format!("{short}{tag}")
}

async fn has_idle_command(tool: &Tool, name: &str, cancel: &CancellationToken) -> Result<bool, ImageError> {
    let arguments = ["image", "inspect", "--format", "{{json .Config.Cmd}}", name];
    let result = tool.run(&tool.command(arguments, COMMAND_TIMEOUT), cancel).await?;
    Ok(result.succeeded() && is_idle_command(result.stdout.trim()))
}

/// The two columns of what a command lists.
async fn lines(
    tool: &Tool,
    arguments: impl IntoIterator<Item = &str>,
    what: &str,
    cancel: &CancellationToken,
) -> Result<Vec<(String, String)>, ImageError> {
    let result = tool.run(&tool.command(arguments, COMMAND_TIMEOUT), cancel).await?;
    let result = tool.require(result, what)?;
    let columns = result.output_lines().filter_map(|line| line.split_once('\t'));
    Ok(columns
        .map(|(first, second)| (first.to_owned(), second.to_owned()))
        .collect())
}

/// `1.53GB` as 2 and `650MB` as 1.
fn gigabytes(size: &str) -> Option<u64> {
    let unit = size.find(|character: char| character.is_ascii_alphabetic())?;
    let (number, unit) = size.split_at(unit);
    let (whole, fraction) = number.trim().split_once('.').unwrap_or((number.trim(), ""));
    let whole: u64 = whole.parse().ok()?;
    let part = u64::from(fraction.starts_with(['5', '6', '7', '8', '9']));
    match unit {
        "TB" => whole.checked_mul(1000),
        "GB" => Some((whole + part).max(1)),
        _ => Some(1),
    }
}
