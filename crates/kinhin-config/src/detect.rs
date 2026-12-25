//! Which tools a checkout needs, from its version files, manifests, build files and GitHub workflows.
//! `ProjectToolchainDetector.swift`, without the evidence for each pick, which nobody asks for yet.
//!
//! Whoever wrote the checkout is not trusted: a version only gets into a spec in the letters that a shell does not read
//! as anything else.

mod builds;
mod hits;
mod manifests;
mod specs;
mod versions;
mod workflows;
mod xcode;

use hits::Hits;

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
    /// What it asks for that kinhin cannot install, sorted.
    pub unmatched: Vec<String>,
    /// Whether it needs all of Xcode, which is no toolchain but comes with an image.
    pub xcode: Option<XcodeNeed>,
}

/// That a checkout needs Xcode.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct XcodeNeed {
    /// The version in `.xcode-version`.
    pub version: Option<String>,
}

/// Looks through `files`.
#[must_use]
pub fn detect(files: &dyn ProjectFiles) -> Detection {
    let mut hits = Hits::default();
    versions::look(files, &mut hits);
    manifests::look(files, &mut hits);
    builds::look(files, &mut hits);
    workflows::look(files, &mut hits);
    let xcode = xcode::need(files);
    if xcode.is_some() {
        // Xcode has a Swift of its own, which another one would hide.
        hits.remove_tool("swift");
    }
    Detection {
        xcode,
        ..specs::from(hits)
    }
}

#[cfg(test)]
mod tests;
