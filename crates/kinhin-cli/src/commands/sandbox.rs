//! `sandbox`. `SandboxCommand.swift`, whose `status` is only about the separate macOS users. This one says what the
//! sandbox needs on every system.

use kinhin_core::host;
use kinhin_daemon::own_user_refusal;
use kinhin_domain::HostOs;
use kinhin_schema::rpc::{IsolationProfile, IsolationStatusReply};

use crate::arguments::{Format, SandboxCommand};
use crate::failure::{Failure, NEEDS_ATTENTION};
use crate::output::Output;
use crate::process::Machine;

pub(super) async fn run(machine: Machine, command: SandboxCommand, output: &mut Output) -> Result<u8, Failure> {
    let why = match command {
        SandboxCommand::Status(format) => return status(machine, format, output).await,
        SandboxCommand::Install(_) | SandboxCommand::Uninstall(_) => users_refusal(host::OS),
        SandboxCommand::AllowOwnUser | SandboxCommand::RefuseOwnUser => own_user_refusal(host::OS),
    };
    Err(Failure {
        message: why.to_owned(),
        code: NEEDS_ATTENTION,
    })
}

const fn users_refusal(os: HostOs) -> &'static str {
    match os {
        HostOs::MacOs => "this version of kinhin cannot manage the sandbox users yet",
        HostOs::Linux | HostOs::Windows => "the sandbox users exist on macOS only",
    }
}

/// Looks itself, also when a daemon runs.
async fn status(machine: Machine, format: Format, output: &mut Output) -> Result<u8, Failure> {
    let (workshop, _) = machine.workshop()?;
    let found = workshop.isolation_status().await;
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
    let refused = &found.refused_accounts;
    if !refused.is_empty() {
        let names = refused.join(", ");
        lines.push(format!(
            "isolation: strict starts no runner for {names} (kinhin doctor says why)"
        ));
    }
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
    use kinhin_schema::rpc::IsolationEngineCheck;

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
    fn only_a_mac_has_sandbox_users() {
        let texts = [HostOs::MacOs, HostOs::Linux, HostOs::Windows].map(users_refusal);
        assert!(texts[0].contains("yet") && texts[1].contains("macOS only") && texts[2].contains("macOS only"));
    }
}
