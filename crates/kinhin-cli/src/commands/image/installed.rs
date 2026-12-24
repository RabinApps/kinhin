//! `image list`, `image delete` and `image prune`. `ImageListCommand.swift`, `ImageDeleteCommand.swift` and
//! `ImagePruneCommand.swift`, for Docker.

use std::collections::BTreeMap;

use kinhin_daemon::{ImageRefusal, Images, InstalledImage, is_installed, plan_prune};
use serde::Serialize;
use tokio_util::sync::CancellationToken;

use super::Halt;
use crate::failure::{RUNTIME, USAGE};
use crate::output::Output;

const PREPARE: &str = "kinhin image prepare --docker";
/// How many containers of an image are named.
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
            required: false,
            role: role(image),
            runtime: "docker",
            size_gb: image.size_gb,
            stale: false,
            toolchains: Some(image.toolchains.as_slice()).filter(|toolchains| !toolchains.is_empty()),
            used_by: &image.used_by,
        }
    }
}

const fn role(image: &InstalledImage) -> &'static str {
    if image.is_configured { "base" } else { "local" }
}

/// Shows what there is. A Docker that does not say is part of the answer, not a failure.
pub(super) async fn list(
    images: &Images,
    is_json: bool,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let found = images.installed(cancel).await;
    if found.as_ref().is_err_and(kinhin_daemon::ImageError::is_cancelled) {
        return Err(Halt::Cancelled);
    }
    let problem = found.as_ref().err().map(ToString::to_string);
    let installed = found.unwrap_or_default();
    // The image the runners start from, when there is none yet.
    let target = Some(images.bake.target.as_str());
    let missing = target.filter(|target| problem.is_none() && !is_installed(target, &installed));
    let total = total(&installed);
    if is_json {
        let missing = missing.map(|name| Entry {
            name,
            present: false,
            required: false,
            role: "base",
            runtime: "docker",
            size_gb: None,
            stale: false,
            toolchains: None,
            used_by: &[],
        });
        output.print_json(&Report {
            images: installed.iter().map(Entry::from).chain(missing).collect(),
            total_gb: total.map(|total| ("docker", total)).into_iter().collect(),
            unavailable: problem.map(|problem| ("docker", problem)).into_iter().collect(),
            usage_unknown: BTreeMap::new(),
        });
        return Ok(0);
    }
    output.print("docker images:");
    if let Some(problem) = problem {
        output.print(&format!("  not listed — {problem}"));
        return Ok(0);
    }
    if !installed.is_empty() {
        let total = total.map(|total| format!(", {total} GB total")).unwrap_or_default();
        output.print(&format!("  {} image(s){total}", installed.len()));
    }
    let names = installed.iter().map(|image| image.name.as_str()).chain(missing);
    let width = names.map(|name| name.chars().count()).max().unwrap_or_default();
    for image in &installed {
        output.print(&row(image, width));
    }
    if let Some(name) = missing {
        output.print(&format!("  {name:width$}  base     not built  run: {PREPARE}"));
    }
    if !installed.is_empty() {
        output.print("");
        output.print("delete one with: kinhin image delete <name>");
    }
    Ok(0)
}

/// `None` when Docker gave no size.
fn total(images: &[InstalledImage]) -> Option<u64> {
    images
        .iter()
        .filter_map(|image| image.size_gb)
        .reduce(u64::saturating_add)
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

fn users(image: &InstalledImage) -> String {
    let count = image.used_by.len();
    let shown: Vec<_> = image.used_by.iter().take(SHOWN_USERS).map(String::as_str).collect();
    let more = if count > SHOWN_USERS { ", …" } else { "" };
    format!("in use by {count} runner(s): {}{more}", shown.join(", "))
}

/// Removes the images `names`, or none when one of them cannot go. Without `is_confirmed` it only says what would go.
pub(super) async fn delete(
    images: &Images,
    names: &[String],
    is_confirmed: bool,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    let installed = images.installed(cancel).await?;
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
    let chosen: Vec<_> = installed.iter().filter(|image| targets.contains(&image.name)).collect();
    for image in chosen.iter().filter(|image| image.is_configured) {
        output.warn(&format!(
            "'{}' is a configured image — rebuild it with `{PREPARE}` before the fleet runs again",
            image.name
        ));
    }
    let verb = if is_confirmed { "deleting" } else { "would delete" };
    output.print(&format!("{verb} {} image(s):", chosen.len()));
    for image in &chosen {
        output.print(&format!("  {}  (docker, {})", image.name, role(image)));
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
    let installed = images.installed(cancel).await?;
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
        output.print(&format!("{verb} {} unused image(s){total}:", chosen.len()));
    }
    for image in &chosen {
        let size = image.size_gb.map(|size| format!("  up to {size} GB allocated"));
        output.print(&format!(
            "  {}  (docker, local){}",
            image.name,
            size.unwrap_or_default()
        ));
    }
    let is_kept = |image: &&InstalledImage| image.is_owned && !image.is_configured && !image.used_by.is_empty();
    for image in installed.iter().filter(is_kept) {
        output.print(&format!("  kept {} (docker) — {}", image.name, users(image)));
    }
    if chosen.is_empty() {
        return Ok(0);
    }
    if !is_confirmed {
        output.print("");
        output.print("nothing was pruned; re-run with --yes to remove the above");
        return Ok(0);
    }
    let names: Vec<_> = chosen.iter().map(|image| image.name.clone()).collect();
    remove(images, &names, cancel, output).await
}

async fn remove(
    images: &Images,
    names: &[String],
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<u8, Halt> {
    images.remove(names, cancel).await?;
    output.print(&format!("deleted {} image(s): {}", names.len(), names.join(", ")));
    Ok(0)
}
