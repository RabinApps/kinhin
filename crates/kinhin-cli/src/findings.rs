//! What the doctor found, for a person. `DoctorReport+Text.swift`, for what this version looks at.

mod runtimes;

use kinhin_daemon::megabytes;
use kinhin_domain::{HostFacts, HostOs, LinuxPlatform, counted};
use kinhin_schema::rpc::{
    DoctorReply, DoctorReplyAlertsWebhook, DoctorReplyCapacity, DoctorReplyCheck, DoctorReplyDocker,
    DoctorReplySecurity,
};

/// How wide the names of the rows are.
const NAME: usize = 11;

/// The lines so far.
struct Text(Vec<String>);

impl Text {
    fn row(&mut self, name: &str, value: &str) {
        self.0.push(format!("  {:NAME$} {value}", format!("{name}:")));
    }

    /// Something about the row above.
    fn more(&mut self, value: &str) {
        self.0.push(format!("  {:NAME$} {value}", ""));
    }
}

/// `found` on the machine that `facts` are about.
pub(crate) fn findings(found: &DoctorReply, facts: &HostFacts) -> String {
    let mut text = Text(vec!["kinhin doctor".to_owned()]);
    machine(found, facts, &mut text);
    if let Some(copy) = &found.install {
        text.row("install", &format!("{}, {}", copy.source, copy.version));
        for warning in &copy.warnings {
            text.more(&format!("⚠ {warning}"));
        }
    }
    for check in found.checks.iter().filter(|check| check.id == "clt") {
        text.row("clt", &marked(check));
    }
    // Swift does not show these two. Its daemon does not run without them.
    for (id, name) in [("config", "config"), ("daemon", "fleet")] {
        for check in found.checks.iter().filter(|check| check.id == id) {
            text.row(name, &marked(check));
        }
    }
    // Nor these. It only shows them in `setup status`, and one that is fine is no news.
    let is_script = |check: &&DoctorReplyCheck| check.action.as_deref() == Some("repair_provision_script");
    for check in found.checks.iter().filter(is_script) {
        text.row("script", &marked(check));
    }
    if let Some(found) = &found.tart {
        runtimes::tart(found, &mut text);
    }
    if let Some(found) = &found.container {
        runtimes::container(found, &mut text);
    }
    if let Some(found) = &found.docker {
        docker(found, &mut text);
    }
    runtimes::room(found, &mut text);
    here(found, &mut text);
    runtimes::images(found, &mut text);
    tokens(found, &mut text);
    if let Some(room) = &found.capacity {
        capacity(room, &mut text);
    }
    if let Some(disk) = &found.disk_pressure {
        text.0.push(format!(
            "  WARNING: disk pressure — {} GB free, a new {} instance needs {} GB + {} GB reserve — the fleet holds spawns",
            disk.free_gb, disk.runtime, disk.instance_disk_gb, disk.reserve_gb
        ));
    }
    if let Some(cache) = &found.toolchain_cache {
        let size = megabytes(u64::try_from(cache.total_bytes).unwrap_or(0));
        let used = if cache.shared_with_runners {
            ""
        } else {
            " (no project has share_cache)"
        };
        text.row("cache", &format!("{size} of toolchains at {}{used}", cache.root));
    }
    if let Some(found) = &found.security {
        security(found, &mut text);
    }
    for hook in found.alerts.iter().flat_map(|alerts| &alerts.webhooks) {
        webhook(hook, &mut text);
    }
    if let Some(found) = &found.storage {
        runtimes::storage(found, &mut text);
    }
    if let Some(found) = &found.tart_base_image {
        runtimes::base_image(found, &mut text);
    }
    // Swift looks at all of it. A gap must not look like good news.
    if !found.not_checked.is_empty() {
        text.row("not checked", &found.not_checked.join(", "));
    }
    text.0.join("\n")
}

fn marked(check: &DoctorReplyCheck) -> String {
    format!("{} {}", check.detail, if check.ok { "✓" } else { "✗" })
}

fn machine(found: &DoctorReply, facts: &HostFacts, text: &mut Text) {
    let host = &found.host;
    let native = if host.arm64 {
        LinuxPlatform::Arm64
    } else {
        LinuxPlatform::Amd64
    };
    match facts.os {
        HostOs::MacOs => {
            let version = facts.os_version;
            let version = format!("{}.{}.{}", version.major, version.minor, version.patch);
            text.row("macOS", &version);
            let wrong = "NOT arm64 — kinhin requires Apple Silicon ✗";
            text.row("arch", if host.arm64 { "arm64 ✓" } else { wrong });
        }
        HostOs::Linux | HostOs::Windows => {
            text.row("os", if facts.os == HostOs::Linux { "Linux" } else { "Windows" });
            text.row("arch", &format!("{} ✓", native.runner_label()));
        }
    }
    text.row("cores", &host.logical_cores.to_string());
    text.row("memory", &format!("{} GB", host.memory_gb));
    text.row("free disk", &format!("{} GB", host.free_disk_gb));
}

fn docker(found: &DoctorReplyDocker, text: &mut Text) {
    let image = &found.image;
    if found.ok {
        text.row("docker", &format!("ready ✓ ({})", found.platform));
        let missing = "NOT LOCAL — prepare with: kinhin image prepare --docker --target";
        let state = if found.image_found {
            "✓".to_owned()
        } else {
            format!("{missing} {image}")
        };
        text.row("dock image", &format!("{image} {state}"));
    } else {
        text.row("docker", found.fix.as_deref().unwrap_or("✗"));
    }
    if let Some(versions) = &found.versions {
        let desktop = versions
            .desktop
            .iter()
            .map(|version| format!("Docker Desktop {version}"));
        let runc = versions.runc.iter().map(|version| format!("runc {version}"));
        text.row("dock vers", &desktop.chain(runc).collect::<Vec<_>>().join(" · "));
    }
    if let (Some(sandbox), Some(is_there)) = (&found.runtime_sandbox, found.sandbox_found) {
        let state = if is_there {
            "✓ (strict containers run under it)"
        } else {
            "NOT INSTALLED — strict containers refuse to start; install gVisor (runsc) or remove docker.runtime_sandbox"
        };
        text.row("sandbox", &format!("{sandbox} {state}"));
    }
    if let Some(note) = &found.note {
        text.more(&format!("⚠ {note}"));
    }
}

/// What runs on this machine itself, and the tasks that cannot run.
fn here(found: &DoctorReply, text: &mut Text) {
    if let Some(host) = &found.host_runtime {
        let state = match (host.state.as_str(), &host.fix) {
            ("missing", Some(fix)) => format!("agent NOT INSTALLED ✗ — install with: {fix}"),
            (_, Some(why)) => format!("no runner starts ✗ — {why}"),
            (_, None) => "runner agent installed ✓ (routes run UNISOLATED on this machine)".to_owned(),
        };
        text.row("host", &state);
    }
    if let Some(sandbox) = &found.sandbox {
        let checks = sandbox.checks.iter().map(|check| {
            let bad = format!("{} ✗ ({})", check.name, check.detail);
            if check.ok { format!("{} ✓", check.name) } else { bad }
        });
        text.row("sandbox", &checks.collect::<Vec<_>>().join(", "));
        if let Some(fix) = &sandbox.fix {
            text.more(&format!("install with: {fix}"));
        }
        if !sandbox.host_would_block.is_empty() {
            text.more("⚠ host routes run unisolated for now; the sandbox would block:");
        }
        for what in &sandbox.host_would_block {
            text.more(&format!("  {what}"));
        }
    }
    // A Mac without them is fine as long as no task asks for one.
    if let Some(users) = found.sandbox_user.as_ref().filter(|users| users.required) {
        let status = &users.status;
        let state = match (status.ok, status.installed) {
            (true, _) => format!("{} installed ✓", status.users.len()),
            (false, true) => "installed, with problems ✗".to_owned(),
            (false, false) => "NOT INSTALLED ✗ (a task needs it)".to_owned(),
        };
        text.row("task user", &state);
        for problem in status.problems.iter().chain(&status.tool_problems) {
            text.more(&format!("⚠ {problem}"));
        }
        if let Some(fix) = &status.fix {
            text.more(&format!("install with: {fix}"));
        }
    }
    // Swift leaves it to the sandbox row to say so.
    for task in &found.blocked_tasks {
        text.row("task", &format!("{} cannot run ✗ — {}", task.name, task.problem));
    }
}

fn security(found: &DoctorReplySecurity, text: &mut Text) {
    runtimes::softnet(found, text);
    let isolation = &found.isolation;
    let unset = format!("unset, so {} for every container", isolation.untrusted_default);
    let fleet = isolation.fleet_mode.as_ref().map(|mode| format!("{mode} fleet-wide"));
    let sandbox = if isolation.runner_sandbox {
        ", runner_sandbox on"
    } else {
        ""
    };
    text.row("isolation", &format!("{}{sandbox}", fleet.unwrap_or(unset)));
    let mut warnings = found.warnings.iter();
    match warnings.next() {
        None => text.row("security", "no advisories ✓"),
        Some(first) => text.row("security", &format!("⚠ {first}")),
    }
    for warning in warnings {
        text.more(&format!("⚠ {warning}"));
    }
}

fn tokens(found: &DoctorReply, text: &mut Text) {
    let accounts = &found.auth.accounts;
    for account in accounts {
        let value = if account.stored { "stored ✓" } else { &account.detail };
        text.row(&format!("tok {}", account.name), value);
    }
    match &found.token_checks {
        _ if accounts.is_empty() => {
            let value = "no accounts configured — add one: kinhin auth add NAME --github --scope OWNER/REPO";
            text.row("token", value);
        }
        Some(checks) => {
            for check in checks {
                let (account, message) = (&check.account, &check.message);
                let works = format!("{account}: {message} ✓");
                let fails = format!("{account}: FAILED ✗ — {message}");
                text.row("tok check", if check.ok { &works } else { &fails });
                if let Some(fix) = &check.fix {
                    text.more(&format!("fix: {fix}"));
                }
            }
        }
        None => {
            let value = "not checked — run with --check-tokens to verify each token against its forge";
            text.row("tok check", value);
        }
    }
}

fn capacity(room: &DoctorReplyCapacity, text: &mut Text) {
    let (most, limit) = (room.max_concurrent, &room.binding_constraint);
    let machines = counted(most, "concurrent VM", "concurrent VMs");
    text.row("capacity", &format!("up to {machines} (binding: {limit})"));
    let jobs = counted(room.job_slots, "concurrent job", "concurrent jobs");
    text.row("job slots", &format!("up to {jobs}"));
    if room.runners_per_vm_ignored {
        let note = "  note: runners_per_vm has no effect here: strict isolation (the default) keeps one runner per \
                    instance (docs/isolation.md#several-strict-runners-in-one-vm)";
        text.0.push(note.to_owned());
    }
    if !room.fits {
        let warning = "  WARNING: a single VM does not fit the host within reserved headroom";
        text.0.push(warning.to_owned());
    }
}

fn webhook(hook: &DoctorReplyAlertsWebhook, text: &mut Text) {
    let name = &hook.name;
    if let Some(problem) = &hook.problem {
        text.row("alerts", &format!("ON but {name}: {problem} ✗"));
    } else {
        let events = hook.events.as_ref().map(|events| format!(" [{}]", events.join(", ")));
        let (endpoint, events) = (hook.endpoint.as_deref().unwrap_or("?"), events.unwrap_or_default());
        text.row("alerts", &format!("on ✓ {name} → {endpoint} ({}){events}", hook.format));
    }
    if let Some(fix) = &hook.fix {
        text.more(fix);
    }
}

#[cfg(test)]
mod tests;
