//! What the doctor found about the runtimes of a Mac, the images and the folders of the config.

use kinhin_schema::rpc::{
    DoctorReply, DoctorReplyContainer, DoctorReplyContainerPool, DoctorReplySecurity, DoctorReplyStorage,
    DoctorReplyTart, DoctorReplyTartBaseImage,
};

use super::Text;

/// The runtimes, in the order of Swift's report.
const RUNTIMES: [&str; 3] = ["tart", "container", "docker"];

pub(super) fn tart(found: &DoctorReplyTart, text: &mut Text) {
    let repair = found.repair_commands.first();
    let why = found.reason.as_deref();
    let state = match (found.ok, found.state.as_str(), repair) {
        (true, ..) => "installed and launches ✓".to_owned(),
        (false, "missing", Some(command)) => format!("NOT FOUND ✗ — install with: {command}"),
        (false, "missing", None) => format!("NOT FOUND ✗ ({})", why.unwrap_or("unknown")),
        (false, "timedOut", _) => format!("NO ANSWER ✗ ({})", why.unwrap_or("timed out")),
        (false, ..) => format!("BROKEN ✗ ({})", why.unwrap_or("unknown")),
    };
    text.row("tart", &state);
    if let Some(command) = repair.filter(|_| found.state != "missing") {
        text.more(&format!("repair with: {command}"));
    }
}

pub(super) fn container(found: &DoctorReplyContainer, text: &mut Text) {
    let ready = "apple container ready ✓ (Linux microVM runners)";
    let state = if found.ok {
        ready
    } else {
        found.fix.as_deref().unwrap_or("✗")
    };
    text.row("container", state);
    if let Some(pools) = &found.pools {
        for pool in pools {
            text.row("cont pool", &pool_line(pool, found.ok));
        }
    } else if found.ok {
        let image = &found.image;
        let missing = "NOT LOCAL — prepare with: kinhin image prepare --container --target";
        let state = if found.image_found {
            "✓".to_owned()
        } else {
            format!("{missing} {image}")
        };
        text.row("cont image", &format!("{image} {state}"));
    }
}

/// `containerPoolLine`
fn pool_line(pool: &DoctorReplyContainerPool, is_ready: bool) -> String {
    let name = &pool.name;
    let max = pool.max.map(|max| format!(", max {max}")).unwrap_or_default();
    let docker = if pool.docker { ", docker" } else { "" };
    let image = match (is_ready, pool.image_found) {
        (false, _) => String::new(),
        (true, true) => " ✓".to_owned(),
        (true, false) => format!(" NOT LOCAL — prepare with: kinhin image prepare --container --pool {name}"),
    };
    let room = if pool.fits {
        String::new()
    } else {
        format!(
            " ✗ never fits the Apple container budget ({} CPU, {} GB): lower its cpus/memory_gb or the reserve",
            pool.budget_cpu, pool.budget_memory_gb
        )
    };
    format!(
        "{name} ({} CPU, {} GB{max}{docker}, {}): {}{image}{room}",
        pool.cpus, pool.memory_gb, pool.platform, pool.image
    )
}

/// The pools that can never start an instance here.
pub(super) fn room(found: &DoctorReply, text: &mut Text) {
    for check in found.checks.iter().filter(|check| check.id.starts_with("room-")) {
        text.row("room", &format!("{} ✗", check.detail));
    }
}

/// `imageTotalLine` and `imagePruneLine`
pub(super) fn images(found: &DoctorReply, text: &mut Text) {
    let totals = found.image_total_gb.iter();
    let totals = totals.flat_map(|totals| RUNTIMES.iter().filter_map(|name| Some((name, totals.get(*name)?))));
    let totals: Vec<_> = totals
        .map(|(name, &total)| format!("{name} {}", gigabytes(total)))
        .collect();
    if !totals.is_empty() {
        text.row("images", &totals.join(" · "));
    }
    if let Some(prune) = &found.image_prune {
        let size = prune
            .reclaim_gb
            .map(|size| format!(" (up to {} allocated)", gigabytes(size)));
        let size = size.unwrap_or_default();
        text.row(
            "prune",
            &format!("{} unused image(s){size} — review with: {}", prune.count, prune.command),
        );
    }
}

fn gigabytes(count: i64) -> String {
    if count > 0 {
        format!("{count} GB")
    } else {
        "<1 GB".to_owned()
    }
}

pub(super) fn storage(found: &DoctorReplyStorage, text: &mut Text) {
    for path in &found.paths {
        let (key, folder) = (&path.key, &path.path);
        let volume = path.mount_point.as_ref().map(|volume| format!(" on {volume}"));
        let state = match &path.problem {
            None => format!("{} ✓", volume.unwrap_or_default()),
            Some(problem) => format!(" NOT READY ✗ — {problem}"),
        };
        text.row("storage", &format!("{key} {folder}{state}"));
        if let Some(fix) = &path.fix {
            text.more(fix);
        }
    }
}

pub(super) fn base_image(found: &DoctorReplyTartBaseImage, text: &mut Text) {
    let state = match (found.ok, found.state.as_str()) {
        (false, _) => "NOT USABLE ✗",
        (true, "local") => "✓ (local VM)",
        (true, _) if found.pinned => "✓ (pinned)",
        (true, "known") => "✓ (pre-configured)",
        (true, _) => "✓",
    };
    text.row("base image", &format!("{} {state}", found.reference));
    if let Some(fix) = &found.fix {
        text.more(fix);
    }
    if let Some(warning) = &found.warning {
        text.more(&format!("⚠ {warning}"));
    }
}

/// Only a Mac with VMs says something about it.
pub(super) fn softnet(found: &DoctorReplySecurity, text: &mut Text) {
    let (Some(is_everywhere), Some(is_required)) = (found.softnet_enabled, found.softnet_required) else {
        return;
    };
    let state = if is_required && found.softnet_installed != Some(true) {
        "REQUIRED but softnet is NOT INSTALLED ✗ — VMs that need it will not boot"
    } else if is_everywhere {
        "on ✓ (runner VMs are isolated from each other and the LAN)"
    } else if is_required {
        "on for strict VMs only (other runner VMs share one network)"
    } else {
        "off (runner VMs share one network)"
    };
    text.row("softnet", state);
}
