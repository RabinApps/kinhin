//! `setup status`, and `setup-status` as it was called first. `SetupStatusCommand.swift`.

use kinhin_core::host;
use kinhin_daemon::Workshop;
use kinhin_domain::HostOs;
use kinhin_schema::rpc::{DoctorReply, DoctorReplyCheck};
use serde::Serialize;
use serde_json::Value;

use crate::arguments::Format;
use crate::failure::{Failure, NEEDS_ATTENTION};
use crate::output::Output;
use crate::process::Machine;

/// Rows of Swift's list that nobody can fill in yet. A gap must not look like good news.
const NOT_CHECKED: &[&str] = &["host-agent", "docker-provision-script"];
/// Those that only a Mac has.
const NOT_CHECKED_ON_A_MAC: &[&str] = &["clt", "image-provision-script"];

/// What a new setup still lacks. `SetupStatus` in Swift, which has no `notChecked`.
#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
struct Checklist {
    checks: Vec<DoctorReplyCheck>,
    not_checked: Vec<&'static str>,
    ready: bool,
}

/// Shows the list. Exits with 0 when a fleet can run, else with 1.
pub(super) async fn status(machine: Machine, format: Format, output: &mut Output) -> Result<u8, Failure> {
    // Nobody writes the log: what is wrong is in the answer.
    let (workshop, _) = machine.workshop()?;
    let found = workshop.doctor(false).await;
    let show = |found: DoctorReply| {
        let list = Checklist::new(found);
        if format.quiet {
            // The exit code is the answer.
        } else if format.json {
            output.print_json(&list);
        } else {
            output.print(&list.text());
        }
        list.exit_code()
    };
    found.map(show).map_err(Failure::from)
}

/// The `--json` document.
pub(crate) async fn document(workshop: &Workshop) -> Result<Value, Failure> {
    let list = workshop.doctor(false).await.map(Checklist::new);
    let document = list.map(|list| serde_json::to_value(list).unwrap_or_default());
    document.map_err(Failure::from)
}

fn not_checked(os: HostOs) -> Vec<&'static str> {
    let of_a_mac = if os == HostOs::MacOs { NOT_CHECKED_ON_A_MAC } else { &[] };
    [NOT_CHECKED, of_a_mac].concat()
}

impl Checklist {
    fn new(found: DoctorReply) -> Self {
        Self {
            checks: found.checks,
            not_checked: not_checked(host::facts().os),
            ready: found.ready,
        }
    }

    const fn exit_code(&self) -> u8 {
        if self.ready { 0 } else { NEEDS_ATTENTION }
    }

    /// One line for each check, then the verdict.
    fn text(&self) -> String {
        let mut lines: Vec<_> = self.checks.iter().map(line).collect();
        if !self.not_checked.is_empty() {
            lines.push(format!("not checked: {}", self.not_checked.join(", ")));
        }
        let verdict = if self.ready {
            "yes — kinhin start when you're ready"
        } else if self.checks.iter().all(|check| check.ok) {
            // Such as an isolation that this machine cannot give.
            "no — kinhin doctor says why"
        } else {
            "no"
        };
        lines.push(format!("ready: {verdict}"));
        lines.join("\n")
    }
}

fn line(check: &DoctorReplyCheck) -> String {
    let mark = if check.ok { "✓" } else { "✗" };
    let action = check.action.as_deref().map(|action| {
        let command = command(action).map(|command| format!(" ({command})"));
        format!("  → {}{}", title(action), command.unwrap_or_default())
    });
    let action = action.unwrap_or_default();
    format!("  [{mark}] {}: {}{action}", check.title, check.detail)
}

/// What the app writes on the button for `action`. `SetupAction.title`.
fn title(action: &str) -> &str {
    match action {
        "fix_clt" => "Reinstall Command Line Tools",
        "install_tart" => "Install via Homebrew",
        "rollback_tart" => "Reinstall from OpenAI Tap",
        "reinstall_tart" => "Reinstall via Homebrew",
        "create_config" => "Create Config",
        "edit_config" => "Edit Config",
        "enter_account_token" => "Enter Token…",
        "replace_account_token" => "Replace Token…",
        "install_container_cli" => "Install Apple container",
        "install_docker" => "Install Docker",
        "start_container_system" => "Start container system",
        "install_container_kernel" => "Install Linux kernel",
        "prepare_container_image" => "Prepare Container Image",
        "prepare_docker_image" => "Prepare Docker Image",
        "install_host_agent" => "Install Host Runner Agent",
        "prepare_image" => "Prepare Image",
        "fix_base_image" => "Fix Base Image…",
        "repair_provision_script" => "Fix Provision Script…",
        "create_toolchain_cache" => "Create Toolchain Cache",
        action => action,
    }
}

/// The command that does it, if there is one.
pub(crate) fn command(action: &str) -> Option<&'static str> {
    match action {
        "install_tart" => Some("kinhin setup repair tart"),
        "install_container_cli" => Some("kinhin setup repair container"),
        "install_docker" => Some("kinhin setup repair docker"),
        "install_host_agent" => Some("kinhin setup repair host-agent"),
        "create_config" => Some("kinhin config init"),
        "enter_account_token" | "replace_account_token" => Some("kinhin auth set"),
        "prepare_image" => Some("kinhin image prepare"),
        "prepare_container_image" => Some("kinhin image prepare --container"),
        "prepare_docker_image" => Some("kinhin image prepare --docker"),
        "fix_base_image" => Some("edit base_image: in config.yaml"),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use std::collections::BTreeSet;

    use serde::Deserialize;

    use super::*;

    /// What Swift printed.
    const GOLDEN: &str = include_str!("../../../../../scripts/golden/expected/setup.txt");
    const SWIFT: &str = include_str!("../../../../../Sources/KinhinKit/Setup/SetupStatus/SetupStatus.swift");
    const SWIFT_COMMANDS: &str = include_str!("../../../../../Sources/kinhin/Commands/SetupStatusCommand.swift");

    #[derive(Deserialize)]
    struct Swift {
        checks: Vec<DoctorReplyCheck>,
        ready: bool,
    }

    /// The standard output of `command` there.
    fn golden(command: &str) -> String {
        let start = format!("$ {command}");
        let after = GOLDEN.lines().skip_while(|line| *line != start);
        let output = after.skip_while(|line| *line != "--- stdout").skip(1);
        let output = output.take_while(|line| !line.is_empty() && *line != "--- stderr");
        output.collect::<Vec<_>>().join("\n")
    }

    fn checklist(ready: bool, are_ok: bool) -> Checklist {
        let check = DoctorReplyCheck {
            action: Some("rename_me".to_owned()),
            detail: "found".to_owned(),
            id: "x".to_owned(),
            ok: are_ok,
            title: "Something".to_owned(),
        };
        Checklist {
            checks: vec![check],
            not_checked: vec!["clt"],
            ready,
        }
    }

    #[test]
    fn the_same_checks_read_as_in_swift() {
        for name in ["kinhin setup status", "kinhin setup-status"] {
            let swift: Swift = serde_json::from_str(&golden(&format!("{name} --json"))).unwrap();
            let list = Checklist {
                checks: swift.checks,
                not_checked: Vec::new(),
                ready: swift.ready,
            };
            assert_eq!(list.text(), golden(name));
        }
    }

    /// The texts that Swift has for each action.
    #[test]
    fn every_action_has_the_words_of_swift() {
        let mut seen = BTreeSet::new();
        for (source, is_title) in [(SWIFT, true), (SWIFT_COMMANDS, false)] {
            for row in source.lines().filter(|row| row.trim().starts_with("case \"")) {
                let (actions, words) = row.split_once(": return ").unwrap();
                let words = words.trim().trim_matches('"');
                for action in actions.split('"').skip(1).step_by(2) {
                    let ours = if is_title { Some(title(action)) } else { command(action) };
                    assert_eq!(ours, Some(words), "{action}");
                    seen.insert((is_title, action.to_owned()));
                }
            }
        }
        assert_eq!(seen.len(), 19 + 11);
        assert_eq!((title("new"), command("new")), ("new", None));
    }

    #[test]
    fn the_verdict_says_where_to_look() {
        let first = "  [✓] Something: found  → rename_me\nnot checked: clt\nready: ";
        let ready = checklist(true, true);
        assert_eq!(ready.text(), format!("{first}yes — kinhin start when you're ready"));
        assert_eq!(ready.exit_code(), 0);
        let other = checklist(false, true);
        assert_eq!(other.text(), format!("{first}no — kinhin doctor says why"));
        assert_eq!(other.exit_code(), 1);
        assert!(checklist(false, false).text().ends_with("\nready: no"));
    }

    #[test]
    fn a_mac_has_more_that_nobody_looks_at() {
        assert_eq!(not_checked(HostOs::Linux), NOT_CHECKED);
        assert_eq!(not_checked(HostOs::MacOs).len(), 4);
    }
}
