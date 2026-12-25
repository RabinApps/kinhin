//! `kinhin` alone: how far the setup is, whether a daemon runs, and the one thing to do next. `BareStatus.swift`.

use kinhin_core::host;
use kinhin_schema::rpc::DoctorReply;

use super::VERSION;
use super::setup::status::command;
use crate::failure::Failure;
use crate::output::Output;
use crate::process::Machine;

/// How many characters of the reason fit into a line.
const WIDTH: usize = 94;

/// Only looks. Exits with 0, whatever it finds.
pub(super) async fn run(machine: Machine, output: &mut Output) -> Result<u8, Failure> {
    let is_running = machine.client().is_alive().await;
    // Nobody writes the log: what is wrong is in the answer.
    let (workshop, _) = machine.workshop()?;
    let found = workshop.doctor(false).await.map_err(Failure::from);
    found.map(|found| {
        output.print(&text(&found, is_running));
        0
    })
}

fn text(found: &DoctorReply, is_running: bool) -> String {
    let all = found.checks.len();
    let passing = found.checks.iter().filter(|check| check.ok).count();
    let setup = if found.ready {
        format!("ready ({passing} of {all} checks)")
    } else {
        format!("{} of {all} checks need attention", all.saturating_sub(passing))
    };
    let (next, reason) = next(found, is_running);
    let mut lines = vec![
        format!("kinhin {VERSION} — autoscaling CI runners on your {}", host::OS.noun()),
        String::new(),
        format!("  setup    {setup}"),
        format!("  daemon   {}", if is_running { "running" } else { "not running" }),
        String::new(),
        format!("next: {next}"),
    ];
    lines.extend(wrapped(&reason));
    lines.push(String::new());
    lines.push("`kinhin help` lists every command; `kinhin <command> --help` shows its options.".to_owned());
    lines.join("\n")
}

/// The command to run, and why.
fn next(found: &DoctorReply, is_running: bool) -> (&'static str, String) {
    if let Some(check) = found.checks.iter().find(|check| !check.ok) {
        let command = check.action.as_deref().and_then(command);
        let reason = format!("{}: {}", check.title, check.detail);
        return (command.unwrap_or("kinhin doctor"), reason);
    }
    let (command, reason) = match (found.ready, is_running) {
        (false, _) => ("kinhin setup status", "something outside the checklist needs attention"),
        (true, true) => ("kinhin status", "the fleet is running"),
        (true, false) => ("kinhin start", "everything is ready; start the fleet (Ctrl-C to stop)"),
    };
    (command, reason.to_owned())
}

/// The words of `text` in indented lines.
fn wrapped(text: &str) -> Vec<String> {
    let mut lines: Vec<String> = Vec::new();
    for word in text.split_whitespace() {
        let fits = |line: &&mut String| line.chars().count() + 1 + word.chars().count() <= WIDTH;
        match lines.last_mut().filter(fits) {
            Some(line) => {
                line.push(' ');
                line.push_str(word);
            }
            None => lines.push(word.to_owned()),
        }
    }
    lines.iter().map(|line| format!("      {line}")).collect()
}

#[cfg(test)]
mod tests;
