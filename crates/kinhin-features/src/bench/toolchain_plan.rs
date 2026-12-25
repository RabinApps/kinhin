//! Which tools and stacks are measured in a guest, and in which order. `ToolchainBenchPlan.swift`.

use kinhin_config::{Category, Stack, Tool, ToolchainPlatform, catalog, stacks};
use kinhin_images::{Installation, RunningGuest, installation};

use super::workloads::{Workload, workload};

/// What an image of Linux lacks for some tools: a compiler to build Lua or to link Rust, and headers.
const PACKAGES: [(&str, &[&str]); 4] = [
    ("lua", &["build-essential", "libreadline-dev"]),
    ("rust", &["build-essential"]),
    ("cmake", &["build-essential"]),
    ("gcloud", &["python3", "python-is-python3"]),
];

/// One tool or stack in one kind of guest.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct ToolPlan {
    pub(super) id: &'static str,
    pub(super) category: Category,
    /// The tool that has to be there first.
    pub(super) requires: Option<&'static str>,
    pub(super) installation: Installation,
    /// The Debian packages that it needs too.
    pub(super) packages: Vec<&'static str>,
    pub(super) workload: Workload,
}

/// All that installs in `guest`, or those of `ids`, with what needs another tool at the end.
pub(super) fn plans(guest: RunningGuest, ids: Option<&[String]>) -> Vec<ToolPlan> {
    let platform = match guest {
        RunningGuest::MacVm => ToolchainPlatform::MacOs,
        RunningGuest::Container | RunningGuest::LinuxVm => ToolchainPlatform::Linux,
    };
    let stacks = stacks().iter().filter(|stack| stack.installs_on(platform));
    let all = catalog().iter().map(Tool::id).chain(stacks.map(Stack::id));
    let wanted = all.filter(|id| ids.is_none_or(|ids| ids.iter().any(|wanted| wanted == id)));
    let mut plans: Vec<ToolPlan> = wanted.filter_map(|id| plan(id, guest)).collect();
    plans.sort_by_key(|plan| plan.requires.is_some());
    plans
}

pub(super) fn plan(id: &'static str, guest: RunningGuest) -> Option<ToolPlan> {
    let installation = installation(id, guest)?;
    let tool = catalog().iter().find(|tool| tool.id() == id);
    let stack = stacks().iter().find(|stack| stack.id() == id);
    let requires = tool.and_then(Tool::requires).or(stack.and_then(Stack::requires));
    let mut packages = Vec::new();
    if guest != RunningGuest::MacVm {
        let own = PACKAGES.iter().filter(|(tool, _)| *tool == id);
        packages.extend(own.flat_map(|(_, packages)| *packages));
        packages.extend(installation.libraries);
    }
    Some(ToolPlan {
        id,
        category: tool.map_or_else(|| category_of_stack(id), Tool::category),
        requires: requires.and_then(|spec| spec.split('@').next()),
        installation,
        packages,
        workload: workload(id),
    })
}

/// A stack is in the group of what it is made of.
fn category_of_stack(id: &str) -> Category {
    match id {
        "flutter" => Category::Languages,
        "react-native" => Category::Build,
        _ => Category::JavaScript,
    }
}

/// Puts those of a category together, since a thorough run boots one VM for each, and in it what needs another tool last.
pub(super) fn by_category(mut plans: Vec<ToolPlan>) -> Vec<ToolPlan> {
    let place = |category: Category| match category {
        Category::Languages => 0,
        Category::JavaScript => 1,
        Category::Build => 2,
        Category::Cloud => 3,
    };
    plans.sort_by_key(|plan| (place(plan.category), plan.requires.is_some()));
    plans
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ids(plans: &[ToolPlan]) -> Vec<&str> {
        plans.iter().map(|plan| plan.id).collect()
    }

    // ToolchainBenchTests: every entry has a plan, and requirements come first.
    #[test]
    fn everything_that_installs_in_a_guest_has_a_plan() {
        for guest in [RunningGuest::Container, RunningGuest::LinuxVm, RunningGuest::MacVm] {
            let all = plans(guest, None);
            assert!(all.len() >= catalog().len(), "{guest:?}");
            let first = all.iter().position(|plan| plan.requires.is_some()).unwrap();
            assert!(all[first..].iter().all(|plan| plan.requires.is_some()));
        }
        let wanted = ["typescript", "node", "nope"].map(str::to_owned);
        let some = plans(RunningGuest::Container, Some(&wanted));
        assert_eq!(ids(&some), ["node", "typescript"]);
        assert_eq!(some[1].requires, Some("node"));
        assert_eq!(plan("nope", RunningGuest::Container), None);
    }

    #[test]
    fn a_linux_guest_gets_the_packages_that_a_tool_needs() {
        let packages = |id, guest| plan(id, guest).unwrap().packages;
        assert_eq!(
            packages("lua", RunningGuest::Container),
            ["build-essential", "libreadline-dev"]
        );
        assert!(packages("lua", RunningGuest::MacVm).is_empty());
        assert!(!packages("swift", RunningGuest::LinuxVm).is_empty());
    }

    #[test]
    fn a_category_stays_together() {
        let sorted = by_category(plans(RunningGuest::MacVm, None));
        let mut groups: Vec<Category> = sorted.iter().map(|plan| plan.category).collect();
        groups.dedup();
        let all = [
            Category::Languages,
            Category::JavaScript,
            Category::Build,
            Category::Cloud,
        ];
        assert_eq!(groups, all);
        let category = |id| plan(id, RunningGuest::MacVm).unwrap().category;
        assert_eq!(category("flutter"), Category::Languages);
        assert_eq!(category("react-native"), Category::Build);
        assert_eq!(category("expo"), Category::JavaScript);
    }
}
