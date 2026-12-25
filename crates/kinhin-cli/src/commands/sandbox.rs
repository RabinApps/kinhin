//! `sandbox`. `SandboxCommand.swift`, whose `status` is only about the separate macOS users. This one says what the
//! sandbox needs on every system.

#[cfg(unix)]
mod users;

#[cfg(unix)]
use kinhin_core::paths::Platform;
use kinhin_domain::HostOs;
use kinhin_features::sandbox::USERS_TOOLS;
use kinhin_schema::rpc::{IsolationProfile, IsolationStatusReply, IsolationUsers};

use crate::arguments::{Format, SandboxCommand};
use crate::failure::{Failure, NEEDS_ATTENTION};
use crate::output::Output;
use crate::process::Machine;

pub(super) async fn run(machine: Machine, command: SandboxCommand, output: &mut Output) -> Result<u8, Failure> {
    let done = match command {
        SandboxCommand::Status(format) => return status(machine, format, output).await,
        #[cfg(unix)]
        SandboxCommand::Install { users, dry_run } => return users::install(&machine, users, dry_run, output).await,
        #[cfg(unix)]
        SandboxCommand::Uninstall { dry_run } => return users::uninstall(&machine, dry_run, output).await,
        #[cfg(unix)]
        SandboxCommand::Ephemeral { words } => return users::ephemeral(&machine, &words, output).await,
        #[cfg(not(unix))]
        SandboxCommand::Install { .. } | SandboxCommand::Uninstall { .. } | SandboxCommand::Ephemeral { .. } => {
            Err(crate::process::NO_SANDBOX_USERS.to_owned())
        }
        SandboxCommand::AllowOwnUser => change_own_user(&machine, true, output),
        SandboxCommand::RefuseOwnUser => change_own_user(&machine, false, output),
    };
    let failure = |message| Failure::new(message, NEEDS_ATTENTION);
    done.map(|()| 0).map_err(failure)
}

#[cfg(unix)]
fn change_own_user(machine: &Machine, is_allowed: bool, output: &mut Output) -> Result<(), String> {
    let os = match machine.platform {
        Platform::MacOs => HostOs::MacOs,
        Platform::Linux | Platform::Windows => HostOs::Linux,
    };
    let changed = kinhin_features::sandbox::change_own_user(&machine.root, os, is_allowed);
    changed.map(|text| output.print(text))
}

#[cfg(not(unix))]
fn change_own_user(_: &Machine, _: bool, _: &mut Output) -> Result<(), String> {
    let why = kinhin_features::sandbox::no_own_user_choice(HostOs::Windows);
    Err(why.unwrap_or_default().to_owned())
}

/// Looks itself, also when a daemon runs.
async fn status(machine: Machine, format: Format, output: &mut Output) -> Result<u8, Failure> {
    let (workshop, _) = machine.workshop()?;
    let found = workshop.isolation_status(true).await;
    let show = |found: IsolationStatusReply| {
        let mut checks = found.engine.iter().flatten();
        let is_usable = found.engine.is_some() && checks.all(|check| check.ok);
        if format.quiet {
            // The exit code is the answer.
        } else if format.json {
            output.print_json(&found);
        } else {
            output.print(&text(&found, is_usable));
        }
        exit_code(is_usable)
    };
    found.map(show).map_err(Failure::from)
}

const fn exit_code(is_usable: bool) -> u8 {
    if is_usable { 0 } else { NEEDS_ATTENTION }
}

fn text(found: &IsolationStatusReply, is_usable: bool) -> String {
    let title = if is_usable {
        "tasks can run in the sandbox here"
    } else {
        "tasks cannot run in the sandbox here"
    };
    let mut lines = vec![title.to_owned()];
    lines.extend(found.engine.iter().flatten().map(|check| {
        let mark = if check.ok { "✓" } else { "✗" };
        format!("  {mark} {}: {}", check.name, check.detail)
    }));
    let install = found.engine_install_command.iter().filter(|_| !is_usable);
    lines.extend(install.map(|command| format!("install with: {command}")));
    lines.extend(found.profiles.iter().flatten().map(profile));
    lines.extend(found.users.as_ref().map(users_text));
    let refused = &found.refused_accounts;
    if !refused.is_empty() {
        let names = refused.join(", ");
        lines.push(format!(
            "isolation: strict starts no runner for {names} (kinhin doctor says why)"
        ));
    }
    lines.join("\n")
}

/// Of the separate users of a Mac.
fn users_text(users: &IsolationUsers) -> String {
    let title = match (users.installed, users.ok) {
        (true, true) => "sandbox users for isolation: strict: installed",
        (true, false) => "sandbox users for isolation: strict: installed, with problems",
        (false, _) => "sandbox users not installed: isolation: strict tasks with runtime: sandboxed are refused",
    };
    let mut lines = vec![title.to_owned()];
    lines.extend(users.users.iter().map(|user| {
        let busy = if user.busy { ", running a task" } else { "" };
        format!("  {} (uid {}){busy}", user.name, user.uid)
    }));
    let problems = users.problems.iter().chain(&users.tool_problems);
    lines.extend(problems.map(|problem| format!("problem: {problem}")));
    let has_tools = users.tool_problems.is_empty();
    lines.extend((!has_tools).then(|| format!("install the tools with: {USERS_TOOLS}")));
    lines.extend(users.fix.iter().map(|fix| format!("install with: {fix}")));
    lines.join("\n")
}

fn profile(profile: &IsolationProfile) -> String {
    let hosts = if profile.hosts.is_empty() {
        "no host".to_owned()
    } else {
        profile.hosts.join(", ")
    };
    let (name, writable) = (&profile.name, profile.writable.join(", "));
    format!("profile {name}: writes {writable}; reaches {hosts} without network:")
}

#[cfg(test)]
mod tests {
    use kinhin_schema::rpc::{IsolationEngineCheck, IsolationUser};

    use super::*;

    fn found(is_ok: bool, refused: &[&str]) -> IsolationStatusReply {
        let profile = |name: &str, hosts: &[&str]| IsolationProfile {
            hosts: hosts.iter().copied().map(str::to_owned).collect(),
            name: name.to_owned(),
            opens_shared_temp: false,
            unreadable: vec!["~".to_owned()],
            writable: vec!["<run>/work".to_owned(), "<run>/tmp".to_owned()],
        };
        IsolationStatusReply {
            account_refusals: None,
            engine: Some(vec![IsolationEngineCheck {
                detail: "24.1.0".to_owned(),
                minimum: None,
                name: "node".to_owned(),
                ok: is_ok,
            }]),
            engine_install_command: Some("apt-get install".to_owned()),
            gvisor_installed: None,
            own_user_allowed: Some(true),
            profiles: Some(vec![profile("generic", &[]), profile("node", &["registry.npmjs.org"])]),
            refused_accounts: refused.iter().copied().map(str::to_owned).collect(),
            users: None,
        }
    }

    #[test]
    fn it_says_what_is_missing_and_what_a_task_may_do() {
        let profiles = "profile generic: writes <run>/work, <run>/tmp; reaches no host without network:\n\
                        profile node: writes <run>/work, <run>/tmp; reaches registry.npmjs.org without network:";
        let good = format!("tasks can run in the sandbox here\n  ✓ node: 24.1.0\n{profiles}");
        assert_eq!(text(&found(true, &[]), true), good);
        let bad = format!(
            "tasks cannot run in the sandbox here\n  ✗ node: 24.1.0\ninstall with: apt-get install\n{profiles}\n\
             isolation: strict starts no runner for a, b (kinhin doctor says why)"
        );
        assert_eq!(text(&found(false, &["a", "b"]), false), bad);
        assert_eq!([exit_code(true), exit_code(false)], [0, 1]);
    }

    #[test]
    fn it_says_whether_tasks_can_have_a_user_of_their_own() {
        let users = |installed: bool, ok: bool| IsolationUsers {
            fix: (!ok).then(|| "fix it".to_owned()),
            installed,
            ok,
            per_task_users: None,
            problems: if ok { Vec::new() } else { vec!["bad".to_owned()] },
            tool_problems: if ok { Vec::new() } else { vec!["no srt".to_owned()] },
            users: vec![user("a", false), user("b", true)],
        };
        let good = "sandbox users for isolation: strict: installed\n  a (uid 451)\n  b (uid 451), running a task";
        assert_eq!(users_text(&users(true, true)), good);
        let bad = users_text(&users(true, false));
        assert!(
            bad.starts_with("sandbox users for isolation: strict: installed, with problems\n"),
            "{bad}"
        );
        let end = format!("problem: bad\nproblem: no srt\ninstall the tools with: {USERS_TOOLS}\ninstall with: fix it");
        assert!(bad.ends_with(&end), "{bad}");
        let none = users_text(&users(false, false));
        assert!(
            none.starts_with(
                "sandbox users not installed: isolation: strict tasks with runtime: sandboxed are refused"
            )
        );
        let mut status = found(true, &[]);
        status.users = Some(users(true, true));
        assert!(text(&status, true).ends_with(good));
    }

    fn user(name: &str, busy: bool) -> IsolationUser {
        IsolationUser {
            busy,
            name: name.to_owned(),
            uid: 451,
        }
    }
}
