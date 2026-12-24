//! `bitbucket-pipelines.yml`, for the labels that each step asks for. Ported from `BitbucketPipelinesFile.swift`.
//!
//! What Bitbucket says about a step does not have them, so they are read from the file at the commit of the pipeline.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

use serde_json::Value;

use super::labels::SELF_HOSTED;

/// The most files that are remembered.
const REMEMBERED: usize = 128;

/// The labels of the steps in one file. A step without any runs in Bitbucket's cloud.
#[derive(Debug, Default, PartialEq, Eq)]
pub(super) struct PipelinesFile {
    named: BTreeMap<String, Vec<String>>,
    /// Those of a step without a name that wants a runner of its own.
    unnamed: Vec<String>,
}

impl PipelinesFile {
    /// Finds the steps in the text of a file, wherever they are.
    pub(super) fn parse(text: &[u8]) -> Result<Self, serde_saphyr::Error> {
        let mut file = Self::default();
        file.visit(&serde_saphyr::from_str(&String::from_utf8_lossy(text))?);
        Ok(file)
    }

    fn visit(&mut self, node: &Value) {
        match node {
            Value::Object(entries) => {
                if let Some(step) = entries.get("step").filter(|step| step.is_object()) {
                    self.add(step);
                }
                entries.values().for_each(|entry| self.visit(entry));
            }
            Value::Array(items) => items.iter().for_each(|item| self.visit(item)),
            Value::Null | Value::Bool(_) | Value::Number(_) | Value::String(_) => {}
        }
    }

    fn add(&mut self, step: &Value) {
        let labels = match step.get("runs-on") {
            Some(Value::String(label)) => vec![label.clone()],
            Some(Value::Array(labels)) => labels.iter().filter_map(Value::as_str).map(str::to_owned).collect(),
            _ => Vec::new(),
        };
        let wants_runner = labels.iter().any(|label| label.to_lowercase() == SELF_HOSTED);
        if let Some(name) = step.get("name").and_then(Value::as_str) {
            // An idle runner costs less than a step that waits for ever.
            if wants_runner || !self.named.contains_key(name) {
                self.named.insert(name.to_owned(), labels);
            }
        } else if wants_runner && self.unnamed.is_empty() {
            self.unnamed = labels;
        }
    }

    /// What the step that Bitbucket calls `name` asks for. It makes up a name for one that has none.
    pub(super) fn labels_of(&self, name: Option<&str>) -> &[String] {
        name.and_then(|name| self.named.get(name)).unwrap_or(&self.unnamed)
    }
}

/// The files by repository and commit. What is in a commit never changes, so nothing here gets old.
#[derive(Default)]
pub(super) struct Files(Mutex<BTreeMap<String, Arc<PipelinesFile>>>);

impl Files {
    fn lock(&self) -> MutexGuard<'_, BTreeMap<String, Arc<PipelinesFile>>> {
        self.0.lock().unwrap_or_else(PoisonError::into_inner)
    }

    pub(super) fn get(&self, commit: &str) -> Option<Arc<PipelinesFile>> {
        self.lock().get(commit).cloned()
    }

    pub(super) fn keep(&self, commit: String, file: PipelinesFile) -> Arc<PipelinesFile> {
        let file = Arc::new(file);
        let mut files = self.lock();
        if files.len() >= REMEMBERED {
            files.clear();
        }
        files.insert(commit, Arc::clone(&file));
        file
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const EVERY_SECTION: &str = "
image: atlassian/default-image:4
definitions:
  steps:
    - step: &build
        name: Build
        runs-on:
          - self.hosted
          - linux.shell
          - 7
        script: [make]
pipelines:
  default:
    - step: *build
    - parallel:
        steps:
          - step:
              name: Lint
              runs-on: self.hosted
              script: [make lint]
          - step:
              name: Docs
              max-time: 5
              script: [make docs]
    - stage:
        name: Release
        steps:
          - step:
              name: Publish
              runs-on: [self.hosted, macos]
              script: [make publish]
  branches:
    main:
      - step:
          name: Smoke
          script: [make smoke]
      - step:
          name: Lint
          script: [make lint]
  pull-requests:
    '**':
      - step:
          script: [make pr]
      - step:
          name: Lint
          script: [make lint]
  custom: { 1.2: null, off: true, step: later }
";

    fn labels(file: &PipelinesFile, name: Option<&str>) -> String {
        file.labels_of(name).join(" ")
    }

    // BitbucketPipelinesFileTests.testStepsAreFoundInEveryPipelineSection
    #[test]
    fn a_step_is_found_wherever_it_is() {
        let file = PipelinesFile::parse(EVERY_SECTION.as_bytes()).unwrap();
        for (name, expected) in [
            ("Build", "self.hosted linux.shell"),
            ("Lint", "self.hosted"),
            ("Publish", "self.hosted macos"),
            ("Docs", ""),
            ("Smoke", ""),
            // The step without a name is one for the cloud.
            ("Nope", ""),
        ] {
            assert_eq!(labels(&file, Some(name)), expected, "{name}");
        }
        assert_eq!(labels(&file, None), "");
    }

    // BitbucketPipelinesFileTests.testAnUnnamedSelfHostedStepAnswersForNamesTheFileDoesNotHave
    #[test]
    fn a_name_that_is_not_in_the_file_was_made_up() {
        let text = "{pipelines: {default: [{step: {runs-on: Self.Hosted}}, {step: {runs-on: [self.hosted, macos]}}]}}";
        let file = PipelinesFile::parse(text.as_bytes()).unwrap();
        assert_eq!(labels(&file, Some("Build and Test")), "Self.Hosted");
    }

    // BitbucketPipelinesFileTests.testAnUnparsableFileThrows
    #[test]
    fn a_file_that_is_no_yaml_is_an_error() {
        assert!(PipelinesFile::parse(b"pipelines: [unclosed").is_err());
    }

    // BitbucketPipelinesFileTests.testCacheRemembersAFilePerCommit
    #[test]
    fn files_are_remembered_up_to_a_limit() {
        let files = Files::default();
        assert_eq!(files.get("acme/api@0"), None);
        for commit in 0..REMEMBERED {
            files.keep(format!("acme/api@{commit}"), PipelinesFile::default());
        }
        assert!(files.get("acme/api@0").is_some());
        files.keep("acme/api@new".to_owned(), PipelinesFile::default());
        assert_eq!(files.get("acme/api@0"), None);
        assert!(files.get("acme/api@new").is_some());
    }
}
