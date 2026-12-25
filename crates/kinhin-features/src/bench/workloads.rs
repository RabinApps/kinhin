//! What each tool does once it is installed. `ToolchainWorkloads.swift`.

use super::scripts;

/// The table. Its first lines say how it is written.
const TABLE: &str = include_str!("workloads.sh");
/// How many files the package has that the Swift compiler gets.
const SWIFT_FILES: u32 = 20;

/// The work for one tool.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) enum Workload {
    Script {
        name: String,
        script: String,
    },
    /// There is nothing that it can do offline, for this reason.
    Nothing(String),
}

/// The work for the tool or stack `id`.
pub(super) fn workload(id: &str) -> Workload {
    if id == "swift" {
        let script = format!("{}\n{}", scripts::swift_setup(SWIFT_FILES), scripts::SWIFT_BUILD);
        return in_folder(id, "swift build", &script);
    }
    let section = |kind: &str| TABLE.split_once(&format!("\n{kind} {id}: "));
    if let Some((_, reason)) = section("#-") {
        return Workload::Nothing(reason.lines().next().unwrap_or_default().to_owned());
    }
    let Some((name, rest)) = section("#:").and_then(|(_, rest)| rest.split_once('\n')) else {
        return Workload::Nothing("no workload defined".to_owned());
    };
    let end = ["\n#: ", "\n#- "].into_iter().filter_map(|next| rest.find(next)).min();
    let script = end.and_then(|end| rest.get(..end)).unwrap_or(rest);
    in_folder(id, name, script.trim_end())
}

/// `script` in an empty folder of its own.
fn in_folder(id: &str, name: &str, script: &str) -> Workload {
    let folder = format!("'tc-{id}'");
    Workload::Script {
        name: name.to_owned(),
        script: format!("rm -rf {folder} && mkdir -p {folder} && cd {folder}\n{script}"),
    }
}

#[cfg(test)]
mod tests {
    use kinhin_config::{catalog, stacks};

    use super::*;

    // ToolchainWorkloadsTests: every tool and stack has an entry.
    #[test]
    fn every_tool_and_stack_has_its_work() {
        let tools = catalog().iter().map(kinhin_config::Tool::id);
        for id in tools.chain(stacks().iter().map(kinhin_config::Stack::id)) {
            assert_ne!(
                workload(id),
                Workload::Nothing("no workload defined".to_owned()),
                "{id}"
            );
        }
        assert_eq!(workload("nope"), Workload::Nothing("no workload defined".to_owned()));
    }

    #[test]
    fn a_script_ends_where_the_next_entry_begins() {
        let script = |name: &str, script: &str| Workload::Script {
            name: name.to_owned(),
            script: script.to_owned(),
        };
        let jq = "rm -rf 'tc-jq' && mkdir -p 'tc-jq' && cd 'tc-jq'\necho '{\"a\":1}' | jq .a";
        assert_eq!(workload("jq"), script("jq", jq));
        let reason = "every gh command talks to github.com";
        assert_eq!(workload("gh"), Workload::Nothing(reason.to_owned()));
        let last = in_folder("x", "name", "true");
        assert_eq!(
            last,
            script("name", "rm -rf 'tc-x' && mkdir -p 'tc-x' && cd 'tc-x'\ntrue")
        );
    }
}
