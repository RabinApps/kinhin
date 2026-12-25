//! `toolchains detect`. `ToolchainsDetectCommand.swift`.
//!
//! The project is not trusted: a repository that was just cloned can be anybody's. Its files are read within bounds, and
//! no link in it leads the proposal to another place.

use std::fs;
use std::path::{Path, PathBuf};

use kinhin_config::{Detection, Finding, PROJECT_FILE_PATHS, XCODE_IMAGE, XcodeNeed};
use kinhin_core::os::SystemOs;
use kinhin_core::private_file::write_private_file;
use kinhin_features::tasks::detect_toolchains;
use serde::Serialize;

use super::evidence::Evidence;
use crate::arguments::Detect;
use crate::failure::{CONFIG, Failure, RUNTIME};
use crate::output::Output;

/// What `--json` prints. `ToolchainDetection`
#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Document<'a> {
    evidence: Vec<Why<'a>>,
    recommendations: Vec<String>,
    specs: &'a [String],
    stacks: &'a [String],
    unmatched: &'a [String],
    #[serde(skip_serializing_if = "Option::is_none")]
    xcode_recommendation: Option<Xcode<'a>>,
}

#[derive(Serialize)]
struct Why<'a> {
    reason: &'a str,
    source: &'a str,
    spec: &'a str,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Xcode<'a> {
    image: &'a str,
    #[serde(skip_serializing_if = "Option::is_none")]
    pinned_version: Option<&'a str>,
}

impl<'a> From<&'a Detection> for Document<'a> {
    fn from(found: &'a Detection) -> Self {
        let reason = |Finding { spec, source, reason }: &'a Finding| Why { reason, source, spec };
        Self {
            evidence: found.evidence.iter().map(reason).collect(),
            recommendations: found.xcode.iter().map(XcodeNeed::advice).collect(),
            specs: &found.specs,
            stacks: &found.stacks,
            unmatched: &found.unmatched,
            xcode_recommendation: found.xcode.as_ref().map(|need| Xcode {
                image: XCODE_IMAGE,
                pinned_version: need.version.as_deref(),
            }),
        }
    }
}

pub(super) fn run(directory: &Path, asked: &Detect, output: &mut Output) -> Result<u8, Failure> {
    // Without the `.` that it can end with.
    let folder: PathBuf = directory.join(&asked.path).components().collect();
    let shown = folder.display().to_string();
    let found = detect_toolchains(&SystemOs, &folder.to_string_lossy());
    let found = found.ok_or_else(|| Failure::new(format!("project directory not found at {shown}"), CONFIG))?;
    if asked.json {
        output.print_json(&Document::from(&found));
        return Ok(0);
    }
    let written = asked.write.then(|| write(&folder, &found, asked.force)).transpose()?;
    if written.is_none() {
        let yaml = found.yaml();
        output.print(yaml.trim_end());
    }
    let advice = found.xcode.as_ref().map(XcodeNeed::advice);
    let evidence = Evidence {
        findings: found
            .evidence
            .iter()
            .map(|Finding { spec, source, reason }| [&**spec, source, reason])
            .collect(),
        unmatched: &found.unmatched,
        advice: advice.as_deref(),
    };
    for line in evidence.lines() {
        output.note(&line);
    }
    if let Some(path) = written {
        output.note(&format!("Wrote {}", path.display()));
    }
    Ok(0)
}

/// Writes what was `found` to the config file of the project in `folder`, and says where that is.
fn write(folder: &Path, found: &Detection, is_forced: bool) -> Result<PathBuf, Failure> {
    if found.is_empty() {
        return Err(Failure::new("nothing detected, so no file was written", CONFIG));
    }
    let mut there = PROJECT_FILE_PATHS.iter().map(|path| place(folder, path));
    let there = there.find(|file| fs::symlink_metadata(file).is_ok());
    if let Some(file) = there.filter(|_| !is_forced) {
        let text = format!("{} already exists (use --force to overwrite)", file.display());
        return Err(Failure::new(text, CONFIG));
    }
    let [preferred, _] = PROJECT_FILE_PATHS;
    let file = place(folder, preferred);
    let failed = |why: String| Failure::new(format!("could not write {}: {why}", file.display()), RUNTIME);
    let parent = file.parent().unwrap_or(folder);
    // One that is there already will do, unless it is a link.
    fs::create_dir(parent).ok();
    if !fs::symlink_metadata(parent).is_ok_and(|found| found.is_dir()) {
        return Err(failed(format!("{} is no folder", parent.display())));
    }
    // It takes the place of a link, and never follows one.
    let written = write_private_file(&SystemOs, found.yaml().as_bytes(), &file);
    written
        .map_err(|error| failed(error.to_string()))
        .map(|()| file.clone())
}

/// The file at `path`, whose parts stand between `/`, below `folder`.
fn place(folder: &Path, path: &str) -> PathBuf {
    path.split('/').fold(folder.to_owned(), |place, part| place.join(part))
}
