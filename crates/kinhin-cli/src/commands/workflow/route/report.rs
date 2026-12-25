//! What `workflow route` did, or would do. `WorkflowRouteCommand+Format.swift`.
//!
//! The names and labels come from the repository, so each stays on its line.

use kinhin_features::workflow::WorkflowDocument;
use kinhin_features::workflow::route::{JobEdit, RoutePlan, SkippedJob};
use serde::Serialize;

use super::super::super::live::one_line;
use super::super::super::video::shell_word;
use super::asked::Request;
use super::config_route::Change;
use crate::output::Output;

pub(super) struct Report<'a> {
    pub(super) request: &'a Request,
    pub(super) workflow: &'a WorkflowDocument,
    pub(super) plan: &'a RoutePlan,
    pub(super) change: &'a Change,
}

/// The `--json` document.
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Document<'a> {
    file: String,
    workflow: &'a str,
    runtime: &'a str,
    #[serde(skip_serializing_if = "Option::is_none")]
    pool: Option<&'a str>,
    dry_run: bool,
    jobs: Vec<Job<'a>>,
    route: RouteChange<'a>,
    /// The whole file as it would be.
    #[serde(skip_serializing_if = "Option::is_none")]
    diff: Option<&'a str>,
}

#[derive(Serialize)]
#[serde(untagged)]
enum Job<'a> {
    Edited {
        id: &'a str,
        before: &'a [String],
        after: &'a [String],
        wrote: bool,
    },
    Skipped {
        id: &'a str,
        before: &'a str,
        after: &'a str,
        wrote: bool,
        reason: &'static str,
    },
}

#[derive(Serialize)]
#[serde(tag = "action", rename_all = "camelCase")]
enum RouteChange<'a> {
    Unchanged,
    Added { pattern: &'a str, runtime: &'a str },
    Replaced { previous: &'a str, runtime: &'a str },
}

impl Report<'_> {
    pub(super) fn show(&self, output: &mut Output) {
        if self.request.is_json {
            output.print_json(&self.document());
            return;
        }
        for line in self.lines() {
            output.print(&line);
        }
        if self.request.is_dry_run {
            output.print("\ndiff of planned runs-on: edits:");
            output.print(&self.plan.text);
        }
    }

    fn file(&self) -> String {
        let name = self.workflow.path.file_name().unwrap_or_default();
        name.to_string_lossy().into_owned()
    }

    fn document(&self) -> Document<'_> {
        let runtime = self.request.runtime.as_str();
        let is_dry_run = self.request.is_dry_run;
        let edited = self.plan.edits.iter().map(|edit| Job::Edited {
            id: &edit.id,
            before: &edit.before,
            after: &edit.after,
            wrote: !is_dry_run && edit.is_change(),
        });
        let skipped = self.plan.skipped.iter().map(|job| Job::Skipped {
            id: &job.id,
            before: &job.runs_on,
            after: &job.runs_on,
            wrote: false,
            reason: "cannot edit",
        });
        Document {
            file: self.file(),
            workflow: &self.workflow.name,
            runtime,
            pool: self.request.pool.as_deref(),
            dry_run: is_dry_run,
            jobs: edited.chain(skipped).collect(),
            route: match self.change {
                Change::Unchanged => RouteChange::Unchanged,
                Change::Added(pattern) => RouteChange::Added { pattern, runtime },
                Change::Replaced(previous) => RouteChange::Replaced { previous, runtime },
            },
            diff: is_dry_run.then_some(&self.plan.text),
        }
    }

    fn lines(&self) -> Vec<String> {
        let (file, target) = (one_line(&self.file()), self.request.target());
        let is_dry_run = self.request.is_dry_run;
        let mut lines = if is_dry_run {
            vec![format!("[dry-run] would edit {file} → {target}")]
        } else {
            vec![format!("routed {file} → {target}"), String::new(), "edits:".to_owned()]
        };
        let edits = self.plan.edits.iter().filter(|edit| !is_dry_run || edit.is_change());
        lines.extend(edits.map(edited));
        lines.extend(self.plan.skipped.iter().map(skipped));
        lines.extend(self.route());
        if !is_dry_run {
            let path = shell_word(&one_line(&self.workflow.path.display().to_string()));
            lines.extend([
                String::new(),
                format!("edited {file}; run `git diff -- {path}` to review"),
            ]);
        }
        lines
    }

    /// What became of the routes, after an empty line.
    fn route(&self) -> Vec<String> {
        let (did, would, pattern) = match self.change {
            Change::Unchanged => return Vec::new(),
            Change::Added(pattern) => ("added", "add", pattern),
            Change::Replaced(pattern) => ("replaced", "replace", pattern),
        };
        let route = format!("{} → {}", one_line(pattern), self.request.runtime.as_str());
        let line = if self.request.is_dry_run {
            format!("[dry-run] would {would} config route: {route}")
        } else {
            format!("route: {did} {route}")
        };
        // Not in Swift, where the other jobs move without a word.
        let is_wider = self
            .request
            .job
            .as_ref()
            .map(|_| "  note: a route is about every job of the workflow".to_owned());
        [String::new(), line].into_iter().chain(is_wider).collect()
    }
}

fn edited(edit: &JobEdit) -> String {
    let arrow = if edit.is_change() { "→" } else { "(unchanged)" };
    let [before, after] = [&edit.before, &edit.after].map(|labels| labels.join(", "));
    one_line(&format!("  job {}: {before} {arrow} {after}", edit.id))
}

fn skipped(job: &SkippedJob) -> String {
    one_line(&format!("  job {}: SKIPPED — {}", job.id, job.reason()))
}
