//! `task analyze`. `TaskCommand+Analyze.swift`.

use kinhin_core::host;
use kinhin_daemon::Workshop;
use kinhin_features::tasks::{Images, NeededTool, Proposal, ProposalWarning, analyze};
use serde::Serialize;

use crate::failure::{Failure, NEEDS_ATTENTION};
use crate::output::Output;
use crate::process::Machine;

/// A proposal as `--json` shows it. `TaskAnalysis`
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct ProposalDocument<'a> {
    source: &'a str,
    name: &'a str,
    run: &'a str,
    runtime: &'a str,
    #[serde(skip_serializing_if = "Option::is_none")]
    image: Option<&'a str>,
    isolation: &'a str,
    profile: &'a str,
    network: &'a [String],
    timeout: i64,
    languages: &'a [String],
    tools: Vec<ToolDocument<'a>>,
    warnings: Vec<String>,
    warning_reasons: &'a [ProposalWarning],
}

#[derive(Serialize)]
struct ToolDocument<'a> {
    command: &'a str,
    #[serde(skip_serializing_if = "Option::is_none")]
    spec: Option<&'a str>,
    #[serde(skip_serializing_if = "Option::is_none")]
    verify: Option<&'a str>,
    source: String,
}

/// Prints the entry on standard output, so that it can go into a file, and everything else beside it.
pub(super) fn run(machine: Machine, path: &str, is_json: bool, output: &mut Output) -> Result<u8, Failure> {
    let (workshop, _) = machine.workshop()?;
    let proposal = proposal(&workshop, path)?;
    if is_json {
        output.print_json(&document(&proposal));
        return Ok(0);
    }
    output.print(proposal.yaml().trim_end());
    if !proposal.languages.is_empty() {
        output.note(&format!("language: {}", proposal.languages.join(", ")));
    }
    for tool in &proposal.tools {
        let spec = tool.spec.as_ref().map(|spec| format!(" ({spec})")).unwrap_or_default();
        output.note(&format!("tool: {}{spec} — {}", tool.command, tool.describe_source()));
    }
    warn(&proposal, output);
    output.note(&format!(
        "review the entry, then add it: kinhin task add … or paste it under tasks: in config.yaml (checked with `kinhin \
         task check {}`)",
        proposal.task.name
    ));
    Ok(0)
}

pub(super) fn warn(proposal: &Proposal, output: &mut Output) {
    for warning in &proposal.warnings {
        output.warn(&warning.describe(host::OS));
    }
}

/// The task for what is at `path`. Without a config that loads it says that it does not know the images.
pub(super) fn proposal(workshop: &Workshop, path: &str) -> Result<Proposal, Failure> {
    let config = workshop.config().ok();
    let images = Images::new(config.as_ref(), host::OS);
    // The folder of this command is no folder of the task.
    let whole = std::path::absolute(path).map_or_else(|_| path.into(), |path| path.to_string_lossy().into_owned());
    let proposal = analyze(&*workshop.os, host::OS, &images, &whole);
    proposal.map_err(|why| Failure::new(why.to_string(), NEEDS_ATTENTION))
}

fn document(proposal: &Proposal) -> ProposalDocument<'_> {
    let task = &proposal.task;
    ProposalDocument {
        source: &proposal.source,
        name: &task.name,
        run: &task.run,
        runtime: proposal.runtime.as_str(),
        image: task.image.as_deref(),
        isolation: task.isolation.as_str(),
        profile: task.profile.as_str(),
        network: &task.network,
        timeout: task.timeout,
        languages: &proposal.languages,
        tools: proposal.tools.iter().map(tool).collect(),
        warnings: proposal
            .warnings
            .iter()
            .map(|warning| warning.describe(host::OS))
            .collect(),
        warning_reasons: &proposal.warnings,
    }
}

fn tool(tool: &NeededTool) -> ToolDocument<'_> {
    ToolDocument {
        command: &tool.command,
        spec: tool.spec.as_deref(),
        verify: tool.verify.as_deref(),
        source: tool.describe_source(),
    }
}
