//! Which tools a checkout needs, from its version files, manifests, build files and GitHub workflows.
//! `ProjectToolchainDetector.swift`.
//!
//! Whoever wrote the checkout is not trusted: a version only gets into a spec in the letters that a shell does not read
//! as anything else, and what is shown of its texts is short and on one line.

mod builds;
mod hits;
mod manifests;
mod repository;
mod specs;
mod versions;
mod workflows;
mod xcode;

use hits::Hits;

pub use repository::{MOST_FILE_BYTES, RepositoryFiles};

/// The files of a checkout. Paths are below its folder, with `/`.
pub trait ProjectFiles {
    /// Whether there is an ordinary file at `path`.
    fn has(&self, path: &str) -> bool;
    /// The text at `path`. `None` for anything that is no small text file.
    fn text(&self, path: &str) -> Option<String>;
    /// The names in `folder`, sorted. The folder of the checkout itself is "". One that is not there has none.
    fn list(&self, folder: &str) -> Vec<String>;
}

/// What a checkout needs.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Detection {
    /// `toolchains.specs`, sorted.
    pub specs: Vec<String>,
    /// `toolchains.stacks`, sorted.
    pub stacks: Vec<String>,
    /// Why each of them is needed, sorted, and why Xcode is.
    pub evidence: Vec<Finding>,
    /// What it asks for that kinhin cannot install, sorted.
    pub unmatched: Vec<String>,
    /// Whether it needs all of Xcode, which is no toolchain but comes with an image.
    pub xcode: Option<XcodeNeed>,
}

/// One reason for a tool or a stack.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Finding {
    /// The entry of `specs` or `stacks`.
    pub spec: String,
    /// The file that asks for it, or `implied` when something else in the list does.
    pub source: String,
    /// What the file says.
    pub reason: String,
}

/// An image with Xcode. `XcodeDetector.recommendedImage`
pub const XCODE_IMAGE: &str = "ghcr.io/cirruslabs/macos-tahoe-xcode:latest";

/// That a checkout needs Xcode.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct XcodeNeed {
    /// The version in `.xcode-version`.
    pub version: Option<String>,
}

impl Detection {
    /// Whether there is nothing to install.
    #[must_use]
    pub const fn is_empty(&self) -> bool {
        self.specs.is_empty() && self.stacks.is_empty()
    }

    /// `.kinhin/config.yml` for it.
    #[must_use]
    pub fn yaml(&self) -> String {
        if self.is_empty() {
            return "# kinhin: no toolchains detected\n".to_owned();
        }
        let line = |key: &str, entries: &[String]| {
            let entries: Vec<_> = entries.iter().map(|entry| format!("\"{entry}\"")).collect();
            let entries = entries.join(", ");
            (!entries.is_empty()).then(|| format!("  {key}: [{entries}]\n"))
        };
        let lines = [line("specs", &self.specs), line("stacks", &self.stacks)];
        let lines: String = lines.into_iter().flatten().collect();
        format!("toolchains:\n{lines}")
    }
}

impl XcodeNeed {
    /// What to do about it, as no toolchain helps.
    #[must_use]
    pub fn advice(&self) -> String {
        let pin = self.version.as_ref().map(|version| format!(" (pins Xcode {version})"));
        format!(
            "Full Xcode is needed{} and cannot be installed as a toolchain: set base_image: (or `image prepare --source`) \
             to an image that includes it, such as {XCODE_IMAGE}",
            pin.unwrap_or_default()
        )
    }
}

/// Looks through `files`.
#[must_use]
pub fn detect(files: &dyn ProjectFiles) -> Detection {
    let mut hits = Hits::default();
    versions::look(files, &mut hits);
    manifests::look(files, &mut hits);
    builds::look(files, &mut hits);
    workflows::look(files, &mut hits);
    let (xcode, signs) = xcode::need(files);
    if xcode.is_some() {
        // Xcode has a Swift of its own, which another one would hide.
        hits.remove_tool("swift");
    }
    let mut found = specs::from(hits);
    found.evidence.extend(signs);
    found.xcode = xcode;
    found
}

#[cfg(test)]
mod tests;
