//! `image list`, `image delete` and `image prune`. `ImageListCommand.swift`, `ImageDeleteCommand.swift` and
//! `ImagePruneCommand.swift`.

use std::collections::BTreeMap;

use kinhin_config::{LINUX_IMAGE, WINDOWS_IMAGE};
use kinhin_daemon::{ImageError, ImageRefusal, Images, InstalledImage, plan_prune};
use kinhin_domain::{RuntimeId, counted};
use serde::Serialize;
use tokio_util::sync::CancellationToken;

use super::Halt;
use crate::failure::{RUNTIME, USAGE};
use crate::output::Output;

/// How many containers or VMs of an image are named.
const SHOWN_USERS: usize = 3;

/// What `image list --json` prints. `ImageListCommand.Report`
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Report<'a> {
    images: Vec<Entry<'a>>,
    #[serde(rename = "totalGB")]
    total_gb: BTreeMap<&'a str, u64>,
    unavailable: BTreeMap<&'a str, String>,
    /// Images whose users are unknown are not listed at all.
    usage_unknown: BTreeMap<&'a str, String>,
}

/// `ImageInventory.Entry`
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Entry<'a> {
    name: &'a str,
    present: bool,
    required: bool,
    role: &'a str,
    runtime: &'a str,
    #[serde(rename = "sizeGB", skip_serializing_if = "Option::is_none")]
    size_gb: Option<u64>,
    stale: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    toolchains: Option<&'a [String]>,
    used_by: &'a [String],
}

impl<'a> From<&'a InstalledImage> for Entry<'a> {
    fn from(image: &'a InstalledImage) -> Self {
        Self {
            name: &image.name,
            present: true,
            required: image.is_required,
            role: role(image),
            runtime: title(image.runtime),
            size_gb: image.size_gb,
            stale: false,
            toolchains: Some(image.toolchains.as_slice()).filter(|toolchains| !toolchains.is_empty()),
            used_by: &image.used_by,
        }
    }
}

/// What the user calls `runtime`, as in the flags of `image prepare`.
const fn title(runtime: RuntimeId) -> &'static str {
    match runtime {
        RuntimeId::AppleContainer => "container",
        other => other.as_str(),
    }
}

const fn role(image: &InstalledImage) -> &'static str {
    if image.is_configured { "base" } else { "local" }
}

/// The command that makes the image `name`, which the config has.
fn remedy(images: &Images, runtime: RuntimeId, name: &str) -> String {
    let docker = &images.bake.target;
    match runtime {
        RuntimeId::Tart if images.other_vms.iter().any(|bake| bake.target == name) => {
            format!("kinhin image prepare --image {name}")
        }
        RuntimeId::Tart => "kinhin image prepare".to_owned(),
        RuntimeId::AppleContainer => container_remedy(images, name),
        _ if images.bake.platform.is_windows() && docker.starts_with("mcr.microsoft.com/") => {
            format!("docker pull {docker}")
        }
        _ if docker == LINUX_IMAGE || docker == WINDOWS_IMAGE => "kinhin image prepare --docker".to_owned(),
        _ => format!("kinhin image prepare --docker --target {docker}"),
    }
}

fn container_remedy(images: &Images, name: &str) -> String {
    let prepare = "kinhin image prepare --container";
    // A runtime lists each image with its tag.
    let name = name.strip_suffix(":latest").unwrap_or(name);
    let pools = images.container.iter().flat_map(|container| &container.named_pools);
    let mut names = pools
        .filter(|pool| pool.image == name)
        .filter_map(|pool| pool.name.as_ref());
    if let Some(pool) = names.next() {
        format!("{prepare} --pool {pool}")
    } else if name == LINUX_IMAGE {
        prepare.to_owned()
    } else {
        format!("{prepare} --target {name}")
    }
}

/// The images of one runtime.
struct Section {
    runtime: RuntimeId,
    installed: Vec<InstalledImage>,
    /// Why nobody knows them.
    problem: Option<String>,
    /// The images that runners start from and that are not there yet.
    missing: Vec<String>,
}

impl Section {
    async fn of(runtime: RuntimeId, images: &Images, cancel: &CancellationToken) -> Result<Self, Halt> {
        let (installed, problem) = match images.installed(runtime, cancel).await {
            Ok(installed) => (installed, None),
            Err(error) if error.is_cancelled() => return Err(Halt::Cancelled),
            Err(error) => (Vec::new(), Some(error.to_string())),
        };
        let targets: Vec<&str> = match runtime {
            RuntimeId::Tart if images.wants_vms() => {
                let vms = [&images.vm].into_iter().chain(&images.other_vms);
                vms.map(|bake| bake.target.as_str()).collect()
            }
            RuntimeId::Tart => Vec::new(),
            RuntimeId::AppleContainer => {
                let bakes = images.containers.iter();
                bakes.map(|bake| bake.linux.target.as_str()).collect()
            }
            _ => vec![&images.bake.target],
        };
        let is_missing = |name: &&str| problem.is_none() && !installed.iter().any(|image| image.is_named(name));
        let missing = targets.into_iter().filter(is_missing).map(str::to_owned).collect();
        Ok(Self {
            runtime,
            installed,
            problem,
            missing,
        })
    }

    /// `None` when no image has a size.
    fn total(&self) -> Option<u64> {
        let sizes = self.installed.iter().filter_map(|image| image.size_gb);
        sizes.reduce(u64::saturating_add)
    }

    fn entries(&self) -> impl Iterator<Item = Entry<'_>> {
        let missing = self.missing.iter().map(|name| Entry {
            name,
            present: false,
            required: false,
            role: "base",
            runtime: title(self.runtime),
            size_gb: None,
            stale: false,
            toolchains: None,
            used_by: &[],
        });
        self.installed.iter().map(Entry::from).chain(missing)
    }

    fn print(&self, images: &Images, output: &mut Output) {
        output.print(&format!("{} images:", title(self.runtime)));
        if let Some(problem) = &self.problem {
            output.print(&format!("  not listed — {problem}"));
            return;
        }
        if !self.installed.is_empty() {
            let total = self
                .total()
                .map(|total| format!(", {total} GB total"))
                .unwrap_or_default();
            output.print(&format!("  {}{total}", images_of(self.installed.len())));
        }
        let names = self.installed.iter().map(|image| &image.name).chain(&self.missing);
        let width = names.map(|name| name.chars().count()).max().unwrap_or_default();
        for image in &self.installed {
            output.print(&row(image, width));
        }
        for name in &self.missing {
            let remedy = remedy(images, self.runtime, name);
            output.print(&format!("  {name:width$}  base     not built  run: {remedy}"));
        }
    }
}

/// Shows what there is, of the runtimes with the names `chosen` or of all. One that does not say is part of the answer, not
/// a failure.
pub(super) async fn list(
    images: &Images,
    chosen: &[String],
    is_json: bool,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let runtimes = if chosen.is_empty() {
        images.runtimes()
    } else {
        let is_chosen = |runtime: &RuntimeId| chosen.iter().any(|name| name == title(*runtime));
        [RuntimeId::Tart, RuntimeId::Docker, RuntimeId::AppleContainer]
            .into_iter()
            .filter(is_chosen)
            .collect()
    };
    let mut sections = Vec::new();
    for runtime in runtimes {
        sections.push(Section::of(runtime, images, cancel).await?);
    }
    if is_json {
        let totals = sections
            .iter()
            .filter_map(|section| Some((title(section.runtime), section.total()?)));
        let problems = sections
            .iter()
            .filter_map(|section| Some((title(section.runtime), section.problem.clone()?)));
        output.print_json(&Report {
            images: sections.iter().flat_map(Section::entries).collect(),
            total_gb: totals.collect(),
            unavailable: problems.collect(),
            usage_unknown: BTreeMap::new(),
        });
        return Ok(0);
    }
    for section in &sections {
        section.print(images, output);
    }
    if sections.iter().any(|section| !section.installed.is_empty()) {
        output.print("");
        output.print("delete one with: kinhin image delete <name>");
    }
    Ok(0)
}

/// Every image that can be removed. A runtime that does not say which it has is left out, with a warning, unless no other
/// one does: that is an error.
async fn all_installed(
    images: &Images,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<Vec<InstalledImage>, Halt> {
    let mut installed = Vec::new();
    let mut problems: Vec<(RuntimeId, ImageError)> = Vec::new();
    let runtimes = images.runtimes();
    for &runtime in &runtimes {
        match images.installed(runtime, cancel).await {
            Ok(more) => installed.extend(more),
            Err(error) if error.is_cancelled() => return Err(Halt::Cancelled),
            Err(error) => problems.push((runtime, error)),
        }
    }
    let is_blind = problems.len() == runtimes.len();
    for (runtime, error) in problems {
        if is_blind {
            return Err(error.into());
        }
        output.warn(&format!("the images of {} are left out: {error}", title(runtime)));
    }
    Ok(installed)
}

fn row(image: &InstalledImage, width: usize) -> String {
    let size = image
        .size_gb
        .map_or_else(|| "—".to_owned(), |size| format!("{size} GB"));
    let toolchains = (!image.toolchains.is_empty()).then(|| format!("baked {}", image.toolchains.join(", ")));
    let users = (!image.used_by.is_empty()).then(|| users(image));
    let details: Vec<_> = toolchains.into_iter().chain(users).collect();
    let row = format!(
        "  {:width$}  {:7}  {size:9}  {}",
        image.name,
        role(image),
        details.join(" · ")
    );
    row.trim_end().to_owned()
}

fn images_of(count: usize) -> String {
    counted(count, "image", "images")
}

fn users(image: &InstalledImage) -> String {
    let count = image.used_by.len();
    let shown: Vec<_> = image.used_by.iter().take(SHOWN_USERS).map(String::as_str).collect();
    let more = if count > SHOWN_USERS { ", …" } else { "" };
    let runners = counted(count, "runner", "runners");
    format!("in use by {runners}: {}{more}", shown.join(", "))
}

/// Removes the images `names`, or none when one of them cannot go. Without `is_confirmed` it only says what would go.
pub(super) async fn delete(
    images: &Images,
    names: &[String],
    is_confirmed: bool,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let installed = all_installed(images, cancel, output).await?;
    let targets = match images.plan_deletion(names, &installed) {
        Ok(targets) => targets,
        Err(refusals) => {
            for refusal in &refusals {
                output.note(&format!("kinhin: {}", refusal.text()));
            }
            let is_used = |refusal: &ImageRefusal| matches!(refusal, ImageRefusal::InUse(_));
            return Ok(if refusals.iter().any(is_used) { RUNTIME } else { USAGE });
        }
    };
    for image in targets.iter().filter(|image| image.is_configured) {
        output.warn(&format!(
            "'{}' is a configured image — rebuild it with `{}` before the fleet runs again",
            image.name,
            remedy(images, image.runtime, &image.name)
        ));
    }
    let verb = if is_confirmed { "deleting" } else { "would delete" };
    output.print(&format!("{verb} {}:", images_of(targets.len())));
    for image in &targets {
        output.print(&format!(
            "  {}  ({}, {})",
            image.name,
            title(image.runtime),
            role(image)
        ));
    }
    if !is_confirmed {
        output.print("");
        output.print("nothing was deleted; re-run with --yes to remove the above (stop the fleet first: kinhin stop)");
        return Ok(0);
    }
    remove(images, &targets, cancel, output).await
}

/// Removes what kinhin made and nothing needs. Without `is_confirmed` it only says what would go.
pub(super) async fn prune(
    images: &Images,
    is_confirmed: bool,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let installed = all_installed(images, cancel, output).await?;
    let chosen = plan_prune(&installed);
    if chosen.is_empty() {
        output.print("nothing to prune");
    } else {
        let verb = if is_confirmed { "pruning" } else { "would prune" };
        let sizes = chosen.iter().filter_map(|image| image.size_gb);
        let total = sizes.reduce(u64::saturating_add);
        let total = total
            .map(|total| format!(" (up to ~{total} GB allocated)"))
            .unwrap_or_default();
        output.print(&format!(
            "{verb} {}{total}:",
            counted(chosen.len(), "unused image", "unused images")
        ));
    }
    for image in &chosen {
        let size = image.size_gb.map(|size| format!("  up to {size} GB allocated"));
        output.print(&format!(
            "  {}  ({}, local){}",
            image.name,
            title(image.runtime),
            size.unwrap_or_default()
        ));
    }
    let is_kept = |image: &&InstalledImage| image.is_owned && !image.is_configured && !image.used_by.is_empty();
    for image in installed.iter().filter(is_kept) {
        let runtime = title(image.runtime);
        output.print(&format!("  kept {} ({runtime}) — {}", image.name, users(image)));
    }
    if chosen.is_empty() {
        return Ok(0);
    }
    if !is_confirmed {
        output.print("");
        output.print("nothing was pruned; re-run with --yes to remove the above");
        return Ok(0);
    }
    let chosen: Vec<_> = chosen.into_iter().cloned().collect();
    remove(images, &chosen, cancel, output).await
}

async fn remove(
    images: &Images,
    chosen: &[InstalledImage],
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    images.remove(chosen, cancel).await?;
    let names: Vec<_> = chosen.iter().map(|image| image.name.as_str()).collect();
    output.print(&format!("deleted {}: {}", images_of(names.len()), names.join(", ")));
    Ok(0)
}
