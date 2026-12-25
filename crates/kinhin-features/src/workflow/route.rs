//! `kinhin workflow route`: other labels in the `runs-on:` of the jobs of a workflow, and nothing else in its file.
//! `WorkflowRouteEditor.swift` and the parts of `WorkflowRouteCommand` that look at files.
//!
//! The file can come from anybody. It is read within the bounds of the other commands, only written when it is in its
//! repository, and only when what is new reads like the old one except for those labels.

mod error;
mod labels;
mod place;

use std::path::{Path, PathBuf};

use kinhin_core::os::Os;
use kinhin_core::state_file::read_bounded;

use super::error::name_of;
use super::source::{FOLDER, LARGEST, is_workflow};
use super::{RunsOn, WorkflowDocument, WorkflowError, WorkflowJob};
use crate::project_files::{real, replace, stays_inside, without_dots};
pub use error::RouteError;
use labels::flow;
pub use labels::{Offer, marker, pool_marker, relabel};
use place::{apply, places};

/// A workflow file whose jobs can be routed.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RoutableWorkflow {
    /// What it says.
    pub document: WorkflowDocument,
    text: String,
}

/// What a job asks for, and what it is to ask for.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct JobEdit {
    /// The id of the job.
    pub id: String,
    /// Its labels.
    pub before: Vec<String>,
    /// Those that it gets.
    pub after: Vec<String>,
}

impl JobEdit {
    /// Whether it gets others.
    #[must_use]
    pub fn is_change(&self) -> bool {
        self.before != self.after
    }
}

/// A job that has no labels of its own to change.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SkippedJob {
    /// The id of the job.
    pub id: String,
    /// What it says instead.
    pub runs_on: String,
}

impl SkippedJob {
    /// Why it is left alone.
    #[must_use]
    pub fn reason(&self) -> String {
        let Self { id, runs_on } = self;
        let way_out = "route it with `kinhin runtimes route add` or edit the workflow by hand";
        format!("cannot edit job '{id}': its runs-on: is '{runs_on}'; {way_out}")
    }
}

/// What is to change in a workflow file.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RoutePlan {
    /// The jobs whose labels are known, in the order of the file, also those that stay as they are.
    pub edits: Vec<JobEdit>,
    /// The others.
    pub skipped: Vec<SkippedJob>,
    /// The whole file as it is to be.
    pub text: String,
}

/// The file of the workflow `name` in the repository at `folder`. One that cannot be read has no name.
///
/// # Errors
/// When there is none, or more than one.
pub fn find_workflow(os: &dyn Os, folder: &Path, name: &str) -> Result<PathBuf, RouteError> {
    let workflows = FOLDER.iter().fold(folder.to_owned(), |folder, part| folder.join(part));
    let files = os.read_dir(&workflows);
    let files = files.map_err(|_| RouteError::NoFolder(folder.display().to_string()))?;
    let wanted = name.to_lowercase();
    let is_wanted = |path: &PathBuf| {
        let workflow = RoutableWorkflow::open(os, path);
        workflow.is_ok_and(|workflow| workflow.document.name.to_lowercase() == wanted)
    };
    let files = files.iter().map(|file| workflows.join(file));
    let mut found: Vec<_> = files.filter(|path| is_workflow(path)).filter(is_wanted).collect();
    found.sort();
    match &found[..] {
        [only] => Ok(only.clone()),
        [] => Err(RouteError::NoneNamed(name.to_owned(), workflows.display().to_string())),
        several => {
            let files = several.iter().map(|path| name_of(path)).collect();
            Err(RouteError::SeveralNamed(name.to_owned(), files))
        }
    }
}

impl RoutableWorkflow {
    /// Reads the file at `path`, which is a full one.
    ///
    /// # Errors
    /// When it is not there, is no workflow, or is a link that leads out of its repository.
    pub fn open(os: &dyn Os, path: &Path) -> Result<Self, RouteError> {
        let path = without_dots(path);
        let shown = || path.display().to_string();
        if os.metadata(&path).is_err() {
            return Err(RouteError::NoFile(shown()));
        }
        if !stays_inside(os, repository(os, &path), &path) {
            return Err(RouteError::Outside(shown()));
        }
        let unreadable = |why: String| WorkflowError::Unreadable(name_of(&path), why);
        let bytes = read_bounded(os, &real(&path), LARGEST).map_err(|error| unreadable(error.to_string()))?;
        let document = WorkflowDocument::parse(&bytes, &path)?;
        // Nothing is lost: a document is only read from text.
        let text = String::from_utf8_lossy(&bytes).into_owned();
        Ok(Self { document, text })
    }

    /// All jobs, or the one with the id or the name `job`.
    ///
    /// # Errors
    /// When there is none.
    pub fn jobs(&self, job: Option<&str>) -> Result<Vec<&WorkflowJob>, RouteError> {
        let jobs = &self.document.jobs;
        let Some(asked) = job else {
            return Ok(jobs.iter().collect());
        };
        let wanted = asked.to_lowercase();
        let is_it = |job: &&WorkflowJob| job.id.to_lowercase() == wanted || job.name.to_lowercase() == wanted;
        let known = || jobs.iter().map(|job| format!("{} ({})", job.id, job.name)).collect();
        let found = jobs.iter().find(is_it);
        found
            .map(|job| vec![job])
            .ok_or_else(|| RouteError::UnknownJob(asked.to_owned(), known()))
    }

    /// What happens when each of `jobs` gets the labels that `relabel` makes of its own.
    ///
    /// # Errors
    /// When more than these labels would change.
    pub fn plan(
        &self,
        jobs: &[&WorkflowJob],
        relabel: impl Fn(&[String]) -> Vec<String>,
    ) -> Result<RoutePlan, RouteError> {
        let places = places(&self.text);
        let (mut edits, mut skipped, mut splices) = (Vec::new(), Vec::new(), Vec::new());
        for job in jobs {
            let edit = own_labels(&job.runs_on).map(|before| JobEdit {
                id: job.id.clone(),
                after: relabel(&before),
                before,
            });
            let new = |edit: &JobEdit| places.get(&job.id)?.put(&self.text, &flow(&edit.after));
            match edit.and_then(|edit| Some((new(&edit)?, edit))) {
                Some((new, edit)) => {
                    splices.extend(new.into_iter().filter(|_| edit.is_change()));
                    edits.push(edit);
                }
                None => skipped.push(SkippedJob {
                    id: job.id.clone(),
                    runs_on: job.runs_on.to_string(),
                }),
            }
        }
        let text = apply(&self.text, splices).filter(|text| self.only_differs_in(&edits, text));
        let text = text.ok_or_else(|| RouteError::Entangled(name_of(&self.document.path)))?;
        Ok(RoutePlan { edits, skipped, text })
    }

    /// Whether `text` says the same as this file, except for what `edits` are about.
    fn only_differs_in(&self, edits: &[JobEdit], text: &str) -> bool {
        let mut expected = self.document.clone();
        for job in &mut expected.jobs {
            if let Some(edit) = edits.iter().find(|edit| edit.id == job.id && edit.is_change()) {
                job.runs_on = RunsOn::Labels(edit.after.clone());
            }
        }
        let document = WorkflowDocument::parse(text.as_bytes(), &self.document.path);
        document.is_ok_and(|document| without_gaps(document) == without_gaps(expected))
    }

    /// Writes what `plan` says into the file, all at once. A link to it stays one.
    ///
    /// # Errors
    /// When the file is not as it was, or cannot be written. It stays as it is then.
    pub fn write(&self, os: &dyn Os, plan: &RoutePlan) -> Result<(), RouteError> {
        let path = &self.document.path;
        let file = real(path);
        let now = read_bounded(os, &file, LARGEST);
        let is_same = now.is_ok_and(|now| now == self.text.as_bytes()) && stays_inside(os, repository(os, path), path);
        if !is_same {
            return Err(RouteError::Changed(name_of(path)));
        }
        let written = replace(os, &file, plan.text.as_bytes());
        written.map_err(|error| RouteError::NotWritten(path.display().to_string(), error.to_string()))
    }
}

/// The labels of a job that names some.
fn own_labels(runs_on: &RunsOn) -> Option<Vec<String>> {
    let labels = match runs_on {
        RunsOn::Label(label) => vec![label.clone()],
        RunsOn::Labels(labels) => labels.clone(),
        RunsOn::Absent | RunsOn::Expression(_) | RunsOn::Group { .. } => return None,
    };
    // One without a text is a mistake that only a person can put right.
    (!labels.iter().any(String::is_empty)).then_some(labels)
}

/// Why a job cannot run here follows from its labels too.
fn without_gaps(mut document: WorkflowDocument) -> WorkflowDocument {
    for job in &mut document.jobs {
        job.gap = None;
    }
    document
}

/// The nearest folder around the file at `path` that is a repository, or the one that it is in. By its name, not by where a
/// link leads: that is what must not lead out of it.
fn repository<'a>(os: &dyn Os, path: &'a Path) -> &'a Path {
    let own = path.parent().unwrap_or(path);
    let is_repository = |folder: &&Path| os.symlink_metadata(&folder.join(".git")).is_ok();
    own.ancestors().find(is_repository).unwrap_or(own)
}

#[cfg(test)]
mod tests;
