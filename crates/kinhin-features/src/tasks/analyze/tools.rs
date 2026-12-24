//! The tools that a task needs, and which language they stand for.

use kinhin_config::{Tool, catalog, find_tool};

use super::images::root;

/// A tool that a task needs. `TaskAnalysis.Tool`
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct NeededTool {
    /// The program.
    pub command: String,
    /// The entry of `specs:` that installs it, such as `node@22`. `None` when kinhin cannot install it like that.
    pub spec: Option<String>,
    /// A command that works once it is there.
    pub verify: Option<String>,
    /// Whether the script calls it. Otherwise the files of the folder ask for it.
    pub is_called: bool,
}

impl NeededTool {
    /// Where it was found, in English.
    #[must_use]
    pub fn describe_source(&self) -> String {
        if self.is_called {
            format!("the script calls {}", self.command)
        } else {
            "detected".to_owned()
        }
    }

    pub(super) fn is_of_node(&self) -> bool {
        let known = ["node", "npm", "npx", "pnpm", "yarn", "bun", "deno", "tsc", "eslint"];
        known.contains(&self.command.as_str())
    }
}

/// The tools of `specs`, each command once.
pub(super) fn from_specs(specs: Vec<String>) -> Vec<NeededTool> {
    let mut tools: Vec<NeededTool> = Vec::new();
    for spec in specs {
        let known = find_tool(root(&spec)).filter(|tool| tools.iter().all(|other| other.command != tool.command()));
        tools.extend(known.map(|tool| NeededTool {
            command: tool.command().to_owned(),
            spec: Some(spec.clone()),
            verify: Some(tool.verify().to_owned()),
            is_called: false,
        }));
    }
    tools
}

/// The tool that a script calls as `command`, if kinhin knows it.
pub(super) fn called(command: &str) -> Option<NeededTool> {
    let is_it = |tool: &&Tool| tool.command() == command || tool.id() == command;
    let known = provider(command).and_then(find_tool);
    let tool = known.or_else(|| catalog().iter().find(is_it))?;
    Some(NeededTool {
        command: command.to_owned(),
        spec: tool.default_spec().map(str::to_owned),
        verify: Some(tool.verify().to_owned()),
        is_called: true,
    })
}

/// The tool that brings a command of another name.
fn provider(command: &str) -> Option<&'static str> {
    Some(match command {
        "npm" | "npx" | "corepack" | "tsx" => "node",
        "cargo" | "rustc" | "rustup" => "rust",
        "python3" | "pip" | "pip3" | "pytest" => "python",
        "bundle" | "rake" | "gem" => "ruby",
        "mvn" => "maven",
        "xcodebuild" => "swift",
        "flutter" => "dart",
        _ => return None,
    })
}

/// The languages that `tools` are for, each once.
pub(super) fn languages(tools: &[NeededTool]) -> Vec<String> {
    let mut languages: Vec<String> = Vec::new();
    for language in tools.iter().filter_map(|tool| language(&tool.command)) {
        if !languages.iter().any(|known| known == language) {
            languages.push(language.to_owned());
        }
    }
    languages
}

fn language(command: &str) -> Option<&'static str> {
    Some(match command {
        "node" | "npm" | "pnpm" | "yarn" | "bun" => "JavaScript",
        "deno" | "tsc" => "TypeScript",
        "python" => "Python",
        "go" => "Go",
        "cargo" => "Rust",
        "ruby" => "Ruby",
        "java" => "Java",
        "swift" | "xcodebuild" => "Swift",
        "kotlin" => "Kotlin",
        "php" => "PHP",
        "dotnet" => "C#",
        "dart" => "Dart",
        "elixir" => "Elixir",
        "lua" => "Lua",
        "terraform" => "Terraform",
        "scala" => "Scala",
        "clojure" => "Clojure",
        "zig" => "Zig",
        "julia" => "Julia",
        _ => return None,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_command_leads_to_the_tool_that_brings_it() {
        let commands = "npm cargo pytest rake mvn xcodebuild flutter rust go kubectl";
        let specs: Vec<_> = commands
            .split(' ')
            .filter_map(called)
            .filter_map(|tool| tool.spec)
            .collect();
        let roots: Vec<_> = specs.iter().map(|spec| root(spec)).collect();
        assert_eq!(
            roots,
            [
                "node", "rust", "python", "ruby", "maven", "swift", "dart", "rust", "go", "kubectl"
            ]
        );
        assert_eq!(called("docker-compose-x"), None);
        let source = called("npm").map(|tool| tool.describe_source());
        assert_eq!(source.as_deref(), Some("the script calls npm"));
        // One that takes no version cannot be installed by a spec.
        assert_eq!(
            called("aws").map(|tool| (tool.command, tool.spec)),
            Some(("aws".to_owned(), None))
        );
    }

    #[test]
    fn the_tools_of_a_folder_have_the_versions_that_it_names() {
        let specs = ["node@20", "node@22", "nothing@1", "go@1.27"]
            .map(str::to_owned)
            .to_vec();
        let found = from_specs(specs);
        let shown: Vec<_> = found
            .iter()
            .map(|tool| (tool.command.as_str(), tool.spec.as_deref()))
            .collect();
        assert_eq!(shown, [("node", Some("node@20")), ("go", Some("go@1.27"))]);
        assert_eq!(
            found.first().map(NeededTool::describe_source).as_deref(),
            Some("detected")
        );
        assert_eq!(languages(&found), ["JavaScript", "Go"]);
    }

    #[test]
    fn the_languages_of_tools_are_named_once() {
        let commands = "npm node deno python go cargo ruby java swift kotlin php dotnet dart elixir lua terraform scala \
                        clojure zig julia jq";
        let tools: Vec<_> = commands.split(' ').filter_map(called).collect();
        let expected = "JavaScript TypeScript Python Go Rust Ruby Java Swift Kotlin PHP C# Dart Elixir Lua Terraform \
                        Scala Clojure Zig Julia";
        assert_eq!(languages(&tools).join(" "), expected);
    }
}
