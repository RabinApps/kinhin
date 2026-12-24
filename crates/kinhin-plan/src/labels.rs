//! Which image or container pool serves a job, from the labels in its `runs-on:`. Ported from `LabelMatch.swift` and
//! `ImageRouting.swift`.

use std::collections::BTreeSet;

/// The labels of an image or a container pool. Labels match without regard to case.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Target {
    own: BTreeSet<String>,
    derived: BTreeSet<String>,
}

impl Target {
    /// A target with the labels the config gives it (`own`), and those that name the tools in it (`derived`).
    ///
    /// A derived label is never required of a job, so a new tool in an image does not turn jobs away. It only narrows: a
    /// job that asks for a tool gets a target that has it.
    #[must_use]
    pub fn new<S: AsRef<str>>(own: &[S], derived: &[S]) -> Self {
        Self {
            own: lowercased(own),
            derived: lowercased(derived),
        }
    }

    /// How many of the `requested` labels it carries; `None` when it cannot serve the job. `tools` are the tool labels
    /// that the job asks for.
    fn score(&self, requested: &BTreeSet<String>, tools: &BTreeSet<&String>) -> Option<usize> {
        let carries = |label: &String| self.own.contains(label) || self.derived.contains(label);
        let has_every_tool = tools.iter().all(|label| carries(label));
        // Without labels of its own it only serves a job that asks for one of its tools.
        let is_asked_for = !self.own.is_empty() || !self.derived.is_disjoint(requested);
        let serves = self.own.is_subset(requested) && has_every_tool && is_asked_for;
        serves.then(|| requested.iter().filter(|label| carries(label)).count())
    }
}

fn lowercased<S: AsRef<str>>(labels: &[S]) -> BTreeSet<String> {
    labels.iter().map(|label| label.as_ref().to_lowercase()).collect()
}

/// The index of the target that serves a job asking for `requested`: the one with the most matching labels, and the
/// first among equals. `None` when none can. `known` are more tool labels, which none of `targets` needs to have.
#[must_use]
pub fn best_target<S: AsRef<str>>(targets: &[Target], requested: &[S], known: &[S]) -> Option<usize> {
    let requested = lowercased(requested);
    let known = lowercased(known);
    let is_tool =
        |label: &&String| known.contains(*label) || targets.iter().any(|target| target.derived.contains(*label));
    let tools: BTreeSet<&String> = requested.iter().filter(is_tool).collect();
    let scores = targets.iter().enumerate();
    scores
        .filter_map(|(index, target)| target.score(&requested, &tools).map(|score| (index, score)))
        // `max_by_key` returns the last of equals.
        .rev()
        .max_by_key(|(_, score)| *score)
        .map(|(index, _)| index)
}

/// Why no Tart image can run a job asking for `requested`: neither one of `images`, nor the base image, whose runners
/// carry `base`. `None` when one can.
#[must_use]
pub fn unservable_reason<S: AsRef<str>>(requested: &[S], images: &[Target], base: &[S]) -> Option<String> {
    let base = lowercased(base);
    let requested_labels = lowercased(requested);
    let missing: Vec<&str> = requested_labels.difference(&base).map(String::as_str).collect();
    let is_served = missing.is_empty() || best_target(images, requested, &[]).is_some();
    (!is_served).then(|| format!("no configured image or base runner provides {}", missing.join(", ")))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn best(targets: &[(&[&str], &[&str])], requested: &[&str], known: &[&str]) -> Option<usize> {
        let targets: Vec<Target> = targets.iter().map(|(own, derived)| Target::new(own, derived)).collect();
        best_target(&targets, requested, known)
    }

    // NamedImageRoutingTests, the cases of `ImageRouting.image`
    #[test]
    fn a_job_must_ask_for_every_label_of_its_target() {
        let xcode: (&[&str], &[&str]) = (&["xcode"], &[]);
        let pinned: (&[&str], &[&str]) = (&["Xcode", "xcode-26"], &[]);
        for (targets, requested, expected) in [
            (vec![xcode], &["self-hosted", "macOS", "XCODE"][..], Some(0)),
            (vec![xcode], &["self-hosted", "macos"], None),
            (vec![xcode], &[], None),
            (vec![(&[], &[])], &["xcode"], None),
            (vec![], &["xcode"], None),
            // The most labels win, then the first.
            (vec![xcode, pinned], &["xcode", "xcode-26"], Some(1)),
            (vec![xcode, pinned], &["xcode"], Some(0)),
            (vec![xcode, xcode], &["xcode"], Some(0)),
        ] {
            assert_eq!(best(&targets, requested, &[]), expected, "{targets:?} {requested:?}");
        }
    }

    // ToolchainTargetsTests.testDerivedLabelsNarrowButAreNeverRequired
    #[test]
    fn tool_labels_narrow_and_are_never_required() {
        let go: &[(&[&str], &[&str])] = &[(&["linux"], &["go", "go-1-22-0"]), (&["linux"], &["go", "go-1-23-4"])];
        let only_tools: &[(&[&str], &[&str])] = &[(&[], &["go"])];
        for (targets, requested, known, expected) in [
            (go, &["linux"][..], &[][..], Some(0)),
            (go, &["linux", "go-1-23-4"], &[], Some(1)),
            (go, &["linux", "go"], &[], Some(0)),
            (go, &["linux", "go-1-22-0", "go-1-23-4"], &[], None),
            (only_tools, &["linux"], &[], None),
            (only_tools, &["go"], &[], Some(0)),
            // A label that nothing knows is no tool; one that another part of the fleet derives is.
            (go, &["linux", "rust"], &[], Some(0)),
            (go, &["linux", "rust"], &["Rust"], None),
        ] {
            assert_eq!(best(targets, requested, known), expected, "{requested:?} {known:?}");
        }
    }

    #[test]
    fn a_job_that_nothing_can_run_names_the_missing_labels() {
        let base = ["self-hosted", "macos", "arm64"];
        let images = [Target::new(&["kinhin-xcode"], &[])];
        for (requested, images, expected) in [
            (
                &["self-hosted", "Z-tool", "kinhin-xcode"][..],
                &[][..],
                Some("kinhin-xcode, z-tool"),
            ),
            (&["kinhin-other"], &images, Some("kinhin-other")),
            (&["kinhin-xcode"], &images, None),
            (&["self-hosted", "macOS"], &[], None),
            (&[], &[], None),
        ] {
            let reason = expected.map(|missing| format!("no configured image or base runner provides {missing}"));
            assert_eq!(unservable_reason(requested, images, &base), reason, "{requested:?}");
        }
    }
}
