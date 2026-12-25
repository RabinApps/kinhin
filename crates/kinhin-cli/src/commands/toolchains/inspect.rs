//! `toolchains inspect`. `ToolchainsInspectCommand.swift`.

use std::collections::BTreeSet;

use kinhin_daemon::Workshop;
use kinhin_schema::rpc::{ToolchainsInspectRequest, ToolchainsInspection, ToolchainsSet};
use serde::Serialize;

use super::evidence::Evidence;
use crate::failure::{CONFIG, Failure};
use crate::output::Output;

/// What `--json` prints.
#[derive(Serialize)]
struct Document<'a> {
    repos: Vec<Row<'a>>,
    summary: Summary,
}

/// `RepoInspectionSummary`
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Summary {
    covered: usize,
    missing: usize,
    not_inspected: usize,
    owners: usize,
    repos: usize,
    with_recommendations: usize,
    with_repo_file: usize,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Row<'a> {
    account: &'a str,
    coverage: Coverage,
    declared_specs: &'a [String],
    declared_stacks: &'a [String],
    #[serde(skip_serializing_if = "Option::is_none")]
    error: Option<&'a str>,
    has_repo_file: bool,
    missing_specs: &'a [String],
    missing_stacks: &'a [String],
    pattern: &'a str,
    recommended_specs: &'a [String],
    recommended_stacks: &'a [String],
    repository: &'a str,
}

/// How what a repository gets compares with what its files need. `RepoInspection.Coverage`
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "snake_case")]
enum Coverage {
    NotInspected,
    NoRecommendations,
    Covered,
    Missing,
}

impl Coverage {
    const fn of(repository: &ToolchainsInspection) -> Self {
        if repository.problem.is_some() {
            Self::NotInspected
        } else if is_empty(&repository.recommended) {
            Self::NoRecommendations
        } else if is_empty(&repository.missing) {
            Self::Covered
        } else {
            Self::Missing
        }
    }

    const fn title(self) -> &'static str {
        match self {
            Self::NotInspected => "not inspected",
            Self::NoRecommendations => "no recommendations",
            Self::Covered => "covered",
            Self::Missing => "missing",
        }
    }
}

const fn is_empty(set: &ToolchainsSet) -> bool {
    set.specs.is_empty() && set.stacks.is_empty()
}

impl Summary {
    fn of(repositories: &[ToolchainsInspection]) -> Self {
        let owner = |name: &str| name.split('/').next().unwrap_or_default().to_lowercase();
        let owners: BTreeSet<_> = repositories.iter().map(|row| owner(&row.repository)).collect();
        let count = |wanted: Coverage| repositories.iter().filter(|row| Coverage::of(row) == wanted).count();
        let (covered, missing) = (count(Coverage::Covered), count(Coverage::Missing));
        Self {
            covered,
            missing,
            not_inspected: count(Coverage::NotInspected),
            owners: owners.len(),
            repos: repositories.len(),
            with_recommendations: covered + missing,
            with_repo_file: repositories.iter().filter(|row| row.has_repo_file).count(),
        }
    }

    fn line(&self) -> String {
        format!(
            "{} repos · {} owners · {} with .kinhin/config.yml · {} covered · {} missing · {} not inspected",
            self.repos, self.owners, self.with_repo_file, self.covered, self.missing, self.not_inspected
        )
    }
}

impl<'a> From<&'a ToolchainsInspection> for Row<'a> {
    fn from(row: &'a ToolchainsInspection) -> Self {
        Self {
            account: row.account.as_deref().unwrap_or_default(),
            coverage: Coverage::of(row),
            declared_specs: &row.declared.specs,
            declared_stacks: &row.declared.stacks,
            error: row.problem.as_deref(),
            has_repo_file: row.has_repo_file,
            missing_specs: &row.missing.specs,
            missing_stacks: &row.missing.stacks,
            pattern: &row.pattern,
            recommended_specs: &row.recommended.specs,
            recommended_stacks: &row.recommended.stacks,
            repository: &row.repository,
        }
    }
}

pub(super) async fn run(
    workshop: &Workshop,
    project: Option<String>,
    git_ref: Option<String>,
    is_json: bool,
    output: &mut Output,
) -> Result<u8, Failure> {
    let is_one = project.is_some();
    let asked = ToolchainsInspectRequest {
        project,
        r#ref: git_ref,
    };
    let found = workshop.inspect_toolchains(&asked).await;
    let found = found.map_err(|why| Failure::new(why.reason(), CONFIG))?.repos;
    if is_json {
        output.print_json(&Document {
            repos: found.iter().map(Row::from).collect(),
            summary: Summary::of(&found),
        });
        return Ok(0);
    }
    if is_one {
        for line in found.iter().flat_map(details) {
            output.print(&line);
        }
        return Ok(0);
    }
    output.print(&Summary::of(&found).line());
    output.print("");
    for row in &found {
        output.print(&line(row));
    }
    if found.is_empty() {
        output.print("  no repos selected: add a projects: entry to config.yaml");
    }
    Ok(0)
}

/// The entries of `set`, or a dash.
fn list(set: &ToolchainsSet) -> String {
    let entries: Vec<_> = set.specs.iter().chain(&set.stacks).map(String::as_str).collect();
    if entries.is_empty() {
        "-".to_owned()
    } else {
        entries.join(", ")
    }
}

/// The word for how it stands, and what that is about.
fn state(row: &ToolchainsInspection) -> String {
    let coverage = Coverage::of(row);
    let about = match coverage {
        Coverage::NotInspected => row.problem.clone(),
        Coverage::NoRecommendations => None,
        Coverage::Covered => Some(list(&row.recommended)),
        Coverage::Missing => Some(list(&row.missing)),
    };
    let about = about.map(|about| format!(": {about}"));
    format!("{}{}", coverage.title(), about.unwrap_or_default())
}

fn line(row: &ToolchainsInspection) -> String {
    format!("  {:30} {}", row.repository, state(row))
}

/// Everything about one repository.
fn details(row: &ToolchainsInspection) -> Vec<String> {
    let config = if row.has_repo_file {
        ".kinhin/config.yml in the repo"
    } else {
        "projects: entry only"
    };
    let problem = row.problem.as_ref().map(|why| format!(": {why}")).unwrap_or_default();
    let mut lines = vec![
        format!("repository:  {}", row.repository),
        format!("account:     {}", row.account.as_deref().unwrap_or("-")),
        format!("config:      {config}"),
        format!("declared:    {}", list(&row.declared)),
        format!("status:      {}{problem}", Coverage::of(row).title()),
    ];
    lines.extend(row.repo_file_problem.iter().map(|why| format!("ignored:     {why}")));
    if row.problem.is_none() {
        let evidence = Evidence {
            findings: row
                .findings
                .iter()
                .map(|found| [&*found.spec, &found.source, &found.reason])
                .collect(),
            unmatched: &row.unmatched,
            advice: row.advice.as_deref(),
        };
        lines.push(String::new());
        lines.extend(evidence.lines());
    }
    lines
}
