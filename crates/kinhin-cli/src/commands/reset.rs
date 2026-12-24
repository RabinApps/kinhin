//! `reset`. `ResetCommand.swift`.

use kinhin_core::paths::Platform;
use kinhin_daemon::{ResetPlan, ResetScope};
use tokio::task::spawn_blocking;

use crate::failure::{Failure, NEEDS_ATTENTION, USAGE};
use crate::output::Output;
use crate::process::{Input, Machine};

/// What the user types in the end, exactly.
const WORD: &str = "reset";

/// Shows what goes, asks twice unless `is_confirmed`, and removes it. Exits with 1 when something was left behind.
pub(super) async fn run(
    mut machine: Machine,
    scope: Option<&str>,
    is_confirmed: bool,
    output: &mut Output,
) -> Result<u8, Failure> {
    let input = machine.input();
    let scope = match scope {
        Some(name) => named(name, machine.platform)?,
        None if machine.is_interactive => pick(&input, machine.platform, output).await?,
        None => {
            let scopes = names(machine.platform, "|");
            let text = format!(
                "kinhin reset needs --scope {scopes} when stdin is not a terminal (add --yes to run without prompts)"
            );
            return Err(Failure::new(text, USAGE));
        }
    };
    let (reset, writer) = machine.reset()?;
    let plan = reset.plan(scope).await?;
    if !is_confirmed && !confirm(&plan, &input, output).await {
        output.print("cancelled — nothing was changed");
        return Ok(0);
    }
    for note in plan.notes() {
        output.warn(&note);
    }
    let log = reset.workshop.log.clone();
    let writing = spawn_blocking(|| writer.run());
    let report = reset.execute(plan).await;
    log.close();
    // The log is where one would say that writing it failed.
    drop(writing.await);
    let report = report?;
    for left in &report.left_behind {
        output.warn(left);
    }
    for done in &report.completed {
        output.print(done);
    }
    output.print(next_steps(scope));
    let count = report.left_behind.len();
    if count == 0 {
        return Ok(0);
    }
    let text = format!("kinhin reset finished, but {count} item(s) were left behind; see the warnings above");
    output.note(&text);
    Ok(NEEDS_ATTENTION)
}

fn names(platform: Platform, between: &str) -> String {
    let names: Vec<_> = ResetScope::offered(platform)
        .iter()
        .map(|scope| scope.as_str())
        .collect();
    names.join(between)
}

fn named(name: &str, platform: Platform) -> Result<ResetScope, Failure> {
    let wrong = || Failure::new(format!("--scope must be one of: {}", names(platform, ", ")), USAGE);
    ResetScope::named(name).ok_or_else(wrong)
}

/// The menu.
async fn pick(input: &Input, platform: Platform, output: &mut Output) -> Result<ResetScope, Failure> {
    let scopes = || {
        (1..)
            .map(|number: usize| number.to_string())
            .zip(ResetScope::offered(platform))
    };
    let count = ResetScope::offered(platform).len();
    output.print("What should kinhin reset?");
    for (number, scope) in scopes() {
        output.print(&format!("  {number}. {} — {}", scope.label(), scope.summary()));
    }
    output.ask(&format!("Choice [1-{count}]: "));
    let answer = input.line().await.unwrap_or_default();
    let picked = scopes().find(|(number, _)| *number == answer);
    let wrong = || Failure::new(format!("pick a number between 1 and {count}"), USAGE);
    picked.map(|(_, scope)| *scope).ok_or_else(wrong)
}

/// Shows the plan and asks twice. Everything but `y` or `yes` and then the word cancels, and so does the end of the input.
async fn confirm(plan: &ResetPlan, input: &Input, output: &mut Output) -> bool {
    output.print(&plan.describe());
    output.print("");
    output.ask("Proceed? This cannot be undone [y/N]: ");
    let answer = input.line().await.unwrap_or_default().to_lowercase();
    if !["y", "yes"].contains(&answer.as_str()) {
        return false;
    }
    output.ask(&format!("Type {WORD} to erase the above (anything else cancels): "));
    input.line().await.is_some_and(|answer| answer == WORD)
}

const fn next_steps(scope: ResetScope) -> &'static str {
    match scope {
        ResetScope::Daemon => "daemon removed — `kinhin daemon install` reinstalls it",
        // Swift's next command makes a starter config by itself.
        ResetScope::Sandbox => "`kinhin sandbox setup` makes the sandbox users again",
        ResetScope::Config | ResetScope::All => {
            "kinhin has been reset — `kinhin config init` makes a starter config; store a token with `kinhin auth set`"
        }
    }
}
