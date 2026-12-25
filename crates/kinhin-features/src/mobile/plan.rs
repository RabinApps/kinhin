//! The files that are to be written, in order. `MobileScaffold.Writer`, but all of them are checked before the first one is
//! written.

use std::path::{Path, PathBuf};

use kinhin_core::os::Os;
use kinhin_core::state_file::read_bounded;

use super::{MobileError, join, templates};
use crate::project_files::{make_folder, real, replace, stays_inside};

/// The largest file that something is added to, in bytes.
const LARGEST: u64 = 1024 * 1024;
/// What is added to a Gemfile without fastlane. React Native has one for `CocoaPods`.
const GEM: &str =
    "\n# Added by kinhin mobile init: fastlane lanes live in ios/ and android/.\ngem \"fastlane\", \"~> 2.240\"\n";

/// What to do in the folder of an app and in the repository around it.
pub(super) struct Plan<'a> {
    os: &'a dyn Os,
    folder: &'a Path,
    repository: &'a Path,
    /// The folder from the repository, with `/`: `apps/mobile`, or `.`.
    app: String,
    force: bool,
    steps: Vec<Step>,
}

enum Step {
    /// Only something to say.
    Say(String),
    Write(Box<File>),
}

struct File {
    path: PathBuf,
    /// What has to be in the repository, with all links followed.
    checked: PathBuf,
    /// How messages call it.
    shown: String,
    text: String,
    /// What to say when it is written, and in a dry run.
    done: String,
    planned: String,
}

/// The path in `folder` that is written as `relative` in a file of the project, so with `/`.
pub(super) fn below(folder: &Path, relative: &str) -> PathBuf {
    let parts = relative.split('/').filter(|part| *part != ".");
    parts.fold(folder.to_owned(), |path, part| path.join(part))
}

impl<'a> Plan<'a> {
    pub(super) fn new(os: &'a dyn Os, folder: &'a Path, repository: &'a Path, force: bool) -> Self {
        let inside = folder.strip_prefix(repository).unwrap_or(folder);
        let parts: Vec<_> = inside.iter().map(|part| part.to_string_lossy()).collect();
        let app = parts.join("/");
        Self {
            os,
            folder,
            repository,
            app: if app.is_empty() { ".".to_owned() } else { app },
            force,
            steps: Vec::new(),
        }
    }

    /// The folder of the app, from the repository.
    pub(super) fn app(&self) -> &str {
        &self.app
    }

    pub(super) fn note(&mut self, text: &str) {
        self.say(format!("  note    {text}"));
    }

    fn say(&mut self, line: String) {
        self.steps.push(Step::Say(line));
    }

    /// Writes `template` to the file `relative` of the app.
    pub(super) fn write(&mut self, relative: &str, template: &str) {
        self.put(
            below(self.folder, relative),
            relative.to_owned(),
            templates::text(template),
        );
    }

    /// The same, but keeps a file that is there also with `--force`, because the app needs what is in it. `advice` says what
    /// to do by hand.
    pub(super) fn write_if_absent(&mut self, relative: &str, template: &str, advice: &str) {
        if self.exists(&below(self.folder, relative)) {
            self.say(format!(
                "  keep    {relative} (exists and is not overwritten: {advice})"
            ));
        } else {
            self.write(relative, template);
        }
    }

    /// Writes `text` to the file `relative` of the repository.
    pub(super) fn write_in_repository(&mut self, relative: &str, text: String) {
        let up = if self.app == "." {
            ".".to_owned()
        } else {
            vec![".."; self.app.split('/').count()].join("/")
        };
        self.put(below(self.repository, relative), join(&up, relative), text);
    }

    fn put(&mut self, path: PathBuf, shown: String, text: String) {
        if !self.force && self.exists(&path) {
            self.say(format!("  keep    {shown} (exists; use --force to overwrite)"));
            return;
        }
        self.steps.push(Step::Write(Box::new(File {
            // The file itself can be a link, which is replaced.
            checked: path.parent().unwrap_or(&path).to_owned(),
            done: format!("  wrote   {shown}"),
            planned: format!("  would write {shown}"),
            path,
            shown,
            text,
        })));
    }

    fn exists(&self, path: &Path) -> bool {
        self.os.metadata(path).is_ok()
    }

    /// Has fastlane in the Gemfile of the app.
    pub(super) fn gemfile(&mut self) -> Result<(), MobileError> {
        let path = self.folder.join("Gemfile");
        if !self.exists(&path) {
            self.write("Gemfile", templates::GEMFILE);
            return Ok(());
        }
        let text = self.read(&path);
        let text = text.ok_or_else(|| MobileError::UnreadableGemfile(path.display().to_string()))?;
        if text.lines().any(installs_fastlane) {
            self.say("  keep    Gemfile (already has fastlane)".to_owned());
            return Ok(());
        }
        // It may be a link to one that several apps share.
        self.steps.push(Step::Write(Box::new(File {
            path: real(&path),
            checked: path,
            shown: "Gemfile".to_owned(),
            text: text + GEM,
            done: "  append  fastlane to Gemfile".to_owned(),
            planned: "  would append fastlane to Gemfile".to_owned(),
        })));
        Ok(())
    }

    fn read(&self, path: &Path) -> Option<String> {
        let bytes = read_bounded(self.os, path, LARGEST).ok()?;
        String::from_utf8(bytes).ok()
    }

    /// Whether the repository has the file `relative`.
    pub(super) fn is_in_repository(&self, relative: &str) -> bool {
        self.exists(&below(self.repository, relative))
    }

    /// Has GitLab run the pipeline at `path`. A file that is there is not changed.
    pub(super) fn include_for_gitlab(&mut self, path: &str) {
        const MAIN: &str = ".gitlab-ci.yml";
        if !self.is_in_repository(MAIN) {
            let text = format!(
                "# Written by kinhin mobile init: the manual mobile release jobs.\ninclude:\n  - local: {path}\n"
            );
            self.write_in_repository(MAIN, text);
        } else if self
            .read(&self.repository.join(MAIN))
            .is_some_and(|text| text.contains(path))
        {
            self.say(format!("  keep    {MAIN} (already includes {path})"));
        } else {
            self.note(&format!(
                "Add this to {MAIN} so the release jobs run: include: [{{ local: {path} }}]"
            ));
        }
    }

    /// Writes the files, unless this is a dry run. Returns what to say about each.
    pub(super) fn carry_out(self, is_dry_run: bool) -> Result<Vec<String>, MobileError> {
        for step in &self.steps {
            if let Step::Write(file) = step
                && !stays_inside(self.os, self.repository, &file.checked)
            {
                let why = "a symbolic link there leads outside the repository";
                return Err(MobileError::NotWritten(file.shown.clone(), why.to_owned()));
            }
        }
        let lines = self.steps.into_iter().map(|step| match step {
            Step::Say(line) => Ok(line),
            Step::Write(file) if is_dry_run => Ok(file.planned),
            Step::Write(file) => {
                let folder = file.path.parent().map_or(Ok(()), |folder| make_folder(self.os, folder));
                let written = folder.and_then(|()| replace(self.os, &file.path, file.text.as_bytes()));
                match written {
                    Ok(()) => Ok(file.done),
                    Err(error) => Err(MobileError::NotWritten(file.shown, error.to_string())),
                }
            }
        });
        lines.collect()
    }
}

/// Whether a line of a Gemfile installs fastlane: `gem "fastlane"`, also with a bracket.
fn installs_fastlane(line: &str) -> bool {
    let gem = line.trim_start().strip_prefix("gem").map(str::trim_start);
    let name = gem.map(|rest| rest.strip_prefix('(').unwrap_or(rest).trim_start());
    let quoted = name.and_then(|name| name.strip_prefix(['"', '\'']));
    let rest = quoted.and_then(|name| name.strip_prefix("fastlane"));
    rest.is_some_and(|rest| rest.starts_with(['"', '\'']))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_a_line_that_counts_installs_fastlane() {
        for line in [
            "gem \"fastlane\"",
            "  gem 'fastlane', '~> 2'\r",
            "gem(\"fastlane\")",
            "gem ( 'fastlane' )",
        ] {
            assert!(installs_fastlane(line), "{line}");
        }
        for line in [
            "# gem \"fastlane\"",
            "gem \"fastlane-plugin\"",
            "gem fastlane",
            "gems",
            "",
        ] {
            assert!(!installs_fastlane(line), "{line}");
        }
    }
}
