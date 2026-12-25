//! A parsed workflow file. `WorkflowDocument.swift`.

use std::collections::BTreeMap;
use std::fmt;
use std::path::{Path, PathBuf};

use super::WorkflowError;
use super::error::name_of;
use super::yaml::{Node, parse};

/// The most jobs of a file. Real ones have a few dozen.
const MOST_JOBS: usize = 500;
/// How much of a name is kept, in characters. One of this length may have been longer.
pub const LONGEST_NAME: usize = 200;
const YES: [&str; 3] = ["true", "yes", "on"];

/// A workflow.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WorkflowDocument {
    /// Its `name:`, or that of its file.
    pub name: String,
    /// The file.
    pub path: PathBuf,
    /// The variables of every job.
    pub env: BTreeMap<String, String>,
    /// How its steps run unless they say otherwise.
    pub defaults: RunDefaults,
    /// Its jobs, in the order of the file.
    pub jobs: Vec<WorkflowJob>,
}

/// `defaults.run`.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct RunDefaults {
    /// The folder that a step starts in.
    pub working_directory: Option<String>,
    /// The shell that reads its script.
    pub shell: Option<String>,
}

/// A job.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WorkflowJob {
    /// Its key in the file, which `needs:` and `--job` name.
    pub id: String,
    /// Its `name:`, or its id.
    pub name: String,
    /// The ids of the jobs that have to succeed before it.
    pub needs: Vec<String>,
    /// Its variables.
    pub env: BTreeMap<String, String>,
    /// How its steps run unless they say otherwise.
    pub defaults: RunDefaults,
    /// How long each of its steps may take, unless that says otherwise.
    pub timeout_minutes: Option<i64>,
    /// Whether the workflow goes on as if it succeeded when it fails.
    pub continue_on_error: bool,
    /// Whether it has an `if:`, which is not read.
    pub has_condition: bool,
    /// What asks for a machine.
    pub runs_on: RunsOn,
    /// Why it cannot run here.
    pub gap: Option<JobGap>,
    /// Its steps.
    pub steps: Vec<WorkflowStep>,
}

/// A step.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct WorkflowStep {
    /// Its `name:`, or what it does.
    pub name: String,
    /// An action.
    pub uses: Option<String>,
    /// A script.
    pub run: Option<String>,
    /// The folder that it starts in.
    pub working_directory: Option<String>,
    /// The shell that reads the script.
    pub shell: Option<String>,
    /// Its variables.
    pub env: BTreeMap<String, String>,
    /// Whether the job goes on as if it succeeded when it fails.
    pub continue_on_error: bool,
    /// How long it may take.
    pub timeout_minutes: Option<i64>,
    /// Its `if:`.
    pub condition: Option<String>,
}

/// `runs-on:`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum RunsOn {
    /// It is not there.
    Absent,
    /// One label.
    Label(String),
    /// Several.
    Labels(Vec<String>),
    /// Something that only the forge can work out.
    Expression(String),
    /// A group of runners.
    Group {
        /// Its name.
        name: Option<String>,
        /// What the runner has to have besides.
        labels: Vec<String>,
    },
}

/// Why a job cannot run in a container of this machine.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum JobGap {
    /// It is many jobs.
    Matrix,
    /// It has to run in an image of its own.
    Container,
    /// It needs other containers beside it.
    Services,
    /// It is a workflow of another file.
    CalledWorkflow,
    /// It has to run on this system.
    System(&'static str),
}

impl JobGap {
    /// The same for a person.
    #[must_use]
    pub fn describe(self) -> String {
        match self {
            Self::Matrix => "matrix job skipped (matrix expansion is not supported)".to_owned(),
            Self::Container => "job with `container:` skipped (it needs an image of its own)".to_owned(),
            Self::Services => "job with `services:` skipped (service containers are not supported)".to_owned(),
            Self::CalledWorkflow => "job that calls another workflow skipped (that is not supported)".to_owned(),
            Self::System(name) => format!("{name} job skipped (jobs run in Linux containers here)"),
        }
    }
}

impl fmt::Display for RunsOn {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Absent => f.write_str("absent"),
            Self::Label(text) | Self::Expression(text) => f.write_str(text),
            Self::Labels(labels) | Self::Group { name: None, labels } => write!(f, "[{}]", labels.join(", ")),
            Self::Group {
                name: Some(name),
                labels,
            } => write!(f, "{name}: [{}]", labels.join(", ")),
        }
    }
}

impl RunsOn {
    fn read(node: Option<&Node>) -> Self {
        let Some(node) = node else { return Self::Absent };
        if let Some(text) = node.text() {
            // `${{ matrix.os }}` is no label.
            let text = text.to_owned();
            return if text.contains("${{") {
                Self::Expression(text)
            } else {
                Self::Label(text)
            };
        }
        if node.is_mapping() {
            return Self::Group {
                name: node.text_of("group").map(str::to_owned),
                labels: node.child("labels").map(texts).unwrap_or_default(),
            };
        }
        let labels = texts(node);
        if labels.is_empty() {
            Self::Absent
        } else if labels.iter().any(|label| label.contains("${{")) {
            Self::Expression(labels.join(" "))
        } else {
            Self::Labels(labels)
        }
    }

    /// The system that one of the labels names, unless that is Linux.
    fn foreign_system(&self) -> Option<&'static str> {
        let labels = match self {
            Self::Absent | Self::Expression(_) => &[][..],
            Self::Label(label) => std::slice::from_ref(label),
            Self::Labels(labels) | Self::Group { labels, .. } => labels,
        };
        labels.iter().find_map(|label| {
            let label = label.to_lowercase();
            let names = |system: &str| label.split('-').next() == Some(system);
            [("macos", "macOS"), ("windows", "Windows")]
                .into_iter()
                .find_map(|(system, name)| names(system).then_some(name))
        })
    }
}

impl WorkflowDocument {
    /// Reads `bytes` of the file at `path`.
    ///
    /// # Errors
    ///
    /// When they are no workflow with a job.
    pub fn parse(bytes: &[u8], path: &Path) -> Result<Self, WorkflowError> {
        let file = || name_of(path);
        let not_text = |_| WorkflowError::Unreadable(file(), "file is not valid UTF-8".to_owned());
        let text = std::str::from_utf8(bytes).map_err(not_text)?;
        let root = parse(text).map_err(|error| WorkflowError::InvalidYaml(file(), error.to_string()))?;
        let root = root.ok_or_else(|| WorkflowError::NoJobs(file()))?;
        let entries = root.child("jobs").map(Node::entries).unwrap_or_default();
        if entries.len() > MOST_JOBS {
            return Err(WorkflowError::TooManyJobs(file(), MOST_JOBS));
        }
        let jobs = entries.iter().filter(|(_, value)| value.is_mapping());
        let jobs = jobs.filter_map(|(key, value)| key.text().map(|id| job(id, value)));
        let jobs: Vec<_> = jobs.collect();
        if jobs.is_empty() {
            return Err(WorkflowError::NoJobs(file()));
        }
        let stem = path.file_stem().unwrap_or_default().to_string_lossy();
        Ok(Self {
            name: short(root.text_of("name").unwrap_or(&stem)),
            path: path.to_owned(),
            env: variables(&root),
            defaults: defaults(&root),
            jobs,
        })
    }
}

fn job(id: &str, node: &Node) -> WorkflowJob {
    let runs_on = RunsOn::read(node.child("runs-on"));
    let gap = if node
        .child("strategy")
        .and_then(|strategy| strategy.child("matrix"))
        .is_some()
    {
        Some(JobGap::Matrix)
    } else if node.text_of("uses").is_some() {
        Some(JobGap::CalledWorkflow)
    } else if node.child("container").is_some() {
        Some(JobGap::Container)
    } else if node.child("services").is_some() {
        Some(JobGap::Services)
    } else {
        runs_on.foreign_system().map(JobGap::System)
    };
    let steps = node.child("steps").map(Node::items).unwrap_or_default();
    let needs = node.child("needs");
    let one = node.text_of("needs").map(|need| vec![need.to_owned()]);
    WorkflowJob {
        id: id.to_owned(),
        name: short(node.text_of("name").unwrap_or(id)),
        needs: one.or_else(|| needs.map(texts)).unwrap_or_default(),
        env: variables(node),
        defaults: defaults(node),
        timeout_minutes: number(node, "timeout-minutes"),
        continue_on_error: is_on(node, "continue-on-error"),
        has_condition: node.child("if").is_some(),
        runs_on,
        gap,
        steps: steps.iter().zip(1..).map(|(node, number)| step(node, number)).collect(),
    }
}

fn step(node: &Node, number: usize) -> WorkflowStep {
    let text = |key: &str| node.text_of(key).map(str::to_owned);
    let (uses, run) = (text("uses"), text("run"));
    let does = run.as_ref().map(|run| {
        let first = run.lines().find(|line| !line.is_empty());
        format!("Run {}", first.unwrap_or_default())
    });
    let name = text("name").or(does).or_else(|| uses.clone());
    WorkflowStep {
        name: short(&name.unwrap_or_else(|| format!("Step {number}"))),
        uses,
        run,
        working_directory: text("working-directory"),
        shell: text("shell"),
        env: variables(node),
        continue_on_error: is_on(node, "continue-on-error"),
        timeout_minutes: self::number(node, "timeout-minutes"),
        condition: text("if"),
    }
}

/// `defaults.run` of `node`.
fn defaults(node: &Node) -> RunDefaults {
    let run = node.child("defaults").and_then(|defaults| defaults.child("run"));
    let text = |key: &str| run.and_then(|run| run.text_of(key)).map(str::to_owned);
    RunDefaults {
        working_directory: text("working-directory"),
        shell: text("shell"),
    }
}

/// `env` of `node`.
fn variables(node: &Node) -> BTreeMap<String, String> {
    let entries = node.child("env").map(Node::entries).unwrap_or_default();
    let pairs = entries.iter().filter_map(|(key, value)| key.text().zip(value.text()));
    pairs.map(|(key, value)| (key.to_owned(), value.to_owned())).collect()
}

/// The texts of a list, or the one that is there instead.
fn texts(node: &Node) -> Vec<String> {
    let items = node.items().iter().filter_map(|item| item.text());
    node.text().into_iter().chain(items).map(str::to_owned).collect()
}

fn is_on(node: &Node, key: &str) -> bool {
    node.text_of(key)
        .is_some_and(|text| YES.contains(&text.to_lowercase().as_str()))
}

fn number(node: &Node, key: &str) -> Option<i64> {
    node.text_of(key)?.parse().ok()
}

fn short(name: &str) -> String {
    name.chars().take(LONGEST_NAME).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn read(text: &str) -> Result<WorkflowDocument, WorkflowError> {
        WorkflowDocument::parse(text.as_bytes(), Path::new("/repo/.github/workflows/ci.yml"))
    }

    fn job_with(line: &str) -> WorkflowJob {
        read(&format!("jobs:\n  a:\n    {line}\n")).unwrap().jobs.remove(0)
    }

    /// `WorkflowDocumentTests.testParsesJobsEnvironmentDefaultsAndStepMetadata`
    #[test]
    fn jobs_variables_defaults_and_steps_are_read() {
        let workflow = read(
            "name: CI
env:
  GLOBAL: yes
  VERSION: 1.10
defaults:
  run:
    shell: bash
    working-directory: Sources
jobs:
  build:
    needs: [lint]
    env:
      JOB_VALUE: two
      LIST: [no text]
    timeout-minutes: 12
    continue-on-error: true
    strategy:
      matrix:
        os: [macos-latest, ubuntu-latest]
    steps:
      - run: echo hello
        if: ${{ success() }}
        timeout-minutes: 2
        continue-on-error: true
        working-directory: Tests
      - uses: actions/checkout@v4
      - shell: sh
  lint:
    needs: setup
    if: false
    steps:
      - name: Check
        run: swift test
  no-job: text
  ? [no id]
  : steps: []
",
        )
        .unwrap();
        let text = |text: &str| Some(text.to_owned());
        assert_eq!(workflow.name, "CI");
        assert_eq!(workflow.env["GLOBAL"], "yes");
        assert_eq!(workflow.env["VERSION"], "1.10");
        assert_eq!(workflow.defaults.shell, text("bash"));
        assert_eq!(workflow.defaults.working_directory, text("Sources"));
        let ids: Vec<_> = workflow.jobs.iter().map(|job| job.id.as_str()).collect();
        assert_eq!(ids, ["build", "lint"]);
        let build = &workflow.jobs[0];
        assert_eq!(
            (build.name.as_str(), build.needs.as_slice()),
            ("build", &["lint".to_owned()][..])
        );
        assert_eq!((build.timeout_minutes, build.continue_on_error), (Some(12), true));
        assert_eq!((build.gap, build.has_condition), (Some(JobGap::Matrix), false));
        assert_eq!(build.env.len(), 1);
        let step = &build.steps[0];
        assert_eq!(
            (step.name.as_str(), step.condition.as_deref()),
            ("Run echo hello", Some("${{ success() }}"))
        );
        assert_eq!(
            (step.working_directory.as_deref(), step.timeout_minutes),
            (Some("Tests"), Some(2))
        );
        assert!(step.continue_on_error);
        assert_eq!(build.steps[1].name, "actions/checkout@v4");
        assert_eq!(build.steps[2].name, "Step 3");
        let lint = &workflow.jobs[1];
        assert_eq!(
            (lint.needs.as_slice(), lint.has_condition),
            (&["setup".to_owned()][..], true)
        );
        assert_eq!((lint.steps[0].name.as_str(), lint.gap), ("Check", None));
    }

    /// `WorkflowDocumentTests.testReportsInvalidYamlAndNoJobs`
    #[test]
    fn what_is_no_workflow_is_refused() {
        for text in ["name: empty\n", "", "jobs: {}\n", "jobs: {a: b}\n", "- jobs\n"] {
            assert_eq!(read(text).unwrap_err().to_string(), "ci.yml defines no jobs");
        }
        let invalid = read("jobs: [").unwrap_err().to_string();
        assert!(invalid.starts_with("invalid YAML in ci.yml: "), "{invalid}");
        let bytes = WorkflowDocument::parse(&[0xE9], Path::new("ci.yml")).unwrap_err();
        assert_eq!(bytes.to_string(), "could not read ci.yml: file is not valid UTF-8");
        let jobs = |count: usize| {
            let jobs = (0..count).map(|number| format!("  j{number}: {{steps: []}}\n"));
            read(&format!("jobs:\n{}", jobs.collect::<String>()))
        };
        assert_eq!(jobs(500).unwrap().jobs.len(), 500);
        assert_eq!(jobs(501).unwrap_err().to_string(), "ci.yml defines more than 500 jobs");
    }

    #[test]
    fn a_workflow_without_a_name_has_that_of_its_file() {
        assert_eq!(read("jobs: {a: {steps: []}}").unwrap().name, "ci");
        let long = job_with(&format!("name: {}", "é".repeat(300)));
        assert_eq!(long.name.chars().count(), 200);
        assert_eq!(job_with("steps: [{run: ' '}]").steps[0].name, "Run  ");
    }

    #[test]
    fn a_machine_is_named_in_many_ways() {
        for (line, shown, gap) in [
            ("steps: []", "absent", None),
            ("runs-on: ubuntu-latest", "ubuntu-latest", None),
            ("runs-on: macos-15", "macos-15", Some("macOS")),
            (
                "runs-on: [self-hosted, Windows]",
                "[self-hosted, Windows]",
                Some("Windows"),
            ),
            ("runs-on: [self-hosted, my-macos]", "[self-hosted, my-macos]", None),
            ("runs-on: []", "absent", None),
            ("runs-on: ${{ inputs.os }}", "${{ inputs.os }}", None),
            ("runs-on: [a, '${{ inputs.os }}']", "a ${{ inputs.os }}", None),
            ("runs-on: {group: big, labels: [macos]}", "big: [macos]", Some("macOS")),
            ("runs-on: {labels: linux}", "[linux]", None),
            ("runs-on: {group: big}", "big: []", None),
        ] {
            let job = job_with(line);
            assert_eq!(job.runs_on.to_string(), shown);
            assert_eq!(job.gap, gap.map(JobGap::System), "{line}");
        }
    }

    #[test]
    fn what_a_job_cannot_have_here_is_known_before_it_starts() {
        for (line, why) in [
            ("strategy: {matrix: {a: [1]}}", "matrix job skipped"),
            ("uses: ./.github/workflows/b.yml", "job that calls another workflow"),
            ("container: node:20", "job with `container:`"),
            ("services: {db: {image: postgres}}", "job with `services:`"),
            ("runs-on: windows-latest", "Windows job skipped"),
        ] {
            let told = job_with(line).gap.unwrap().describe();
            assert!(told.starts_with(why), "{told}");
        }
        assert_eq!(job_with("strategy: {fail-fast: true}").gap, None);
    }
}
