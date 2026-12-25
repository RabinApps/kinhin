//! What config checks need to know of the tools and stacks kinhin can install: which exist, what they need, and where
//! the version a config names is the one that gets installed.

/// The system of the image that tools are installed in.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ToolchainPlatform {
    /// macOS.
    MacOs,
    /// Linux.
    Linux,
}

impl ToolchainPlatform {
    pub(crate) const fn name(self) -> &'static str {
        match self {
            Self::MacOs => "macOS",
            Self::Linux => "Linux",
        }
    }
}

/// How a tool gets into an image.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Installer {
    /// mise or npm: the version asked for.
    Versioned,
    /// The tool's own GitHub releases: the version asked for, with a checksum.
    Release,
    /// Homebrew, apt or gem: whatever version they carry.
    System,
    /// Homebrew on macOS, mise on Linux.
    SystemOnMac,
}

/// A tool that another one needs.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Requirement {
    Node,
    Java,
    Erlang,
}

impl Requirement {
    /// The id of the tool.
    pub(crate) const fn id(self) -> &'static str {
        match self {
            Self::Node => "node",
            Self::Java => "java",
            Self::Erlang => "erlang",
        }
    }

    /// A `specs` entry that satisfies it, for messages.
    pub(crate) const fn example(self) -> &'static str {
        match self {
            Self::Node => "node@22",
            Self::Java => "java@temurin-21",
            Self::Erlang => "erlang",
        }
    }
}

/// The group that a tool is shown in.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Category {
    /// Languages and what runs them.
    Languages,
    /// Tools of npm, which need Node.
    JavaScript,
    /// What builds and checks.
    Build,
    /// Clouds and their operation.
    Cloud,
}

impl Category {
    /// Its name for a client.
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::Languages => "languages",
            Self::JavaScript => "javascript",
            Self::Build => "build",
            Self::Cloud => "cloud",
        }
    }
}

/// A tool of the catalog. Every one installs on macOS and on Linux.
#[derive(Debug)]
pub struct Tool {
    pub(crate) id: &'static str,
    category: Category,
    pub(crate) installer: Installer,
    pub(crate) requires: Option<Requirement>,
    verify: &'static str,
    default_spec: Option<&'static str>,
}

impl Tool {
    /// Its name in `specs:`.
    #[must_use]
    pub const fn id(&self) -> &'static str {
        self.id
    }

    /// A command that works once it is installed.
    #[must_use]
    pub const fn verify(&self) -> &'static str {
        self.verify
    }

    /// The program that a script calls.
    #[must_use]
    pub fn command(&self) -> &'static str {
        self.verify.split(' ').next().unwrap_or(self.id)
    }

    /// The `specs:` entry for whoever names no version. `None` for a tool that takes none.
    #[must_use]
    pub const fn default_spec(&self) -> Option<&'static str> {
        self.default_spec
    }

    /// The group it is shown in.
    #[must_use]
    pub const fn category(&self) -> Category {
        self.category
    }

    /// Whether a version in the config is the one that is installed, on macOS and on Linux.
    #[must_use]
    pub fn takes_version(&self) -> bool {
        self.honors_version(ToolchainPlatform::MacOs) && self.honors_version(ToolchainPlatform::Linux)
    }

    /// The `specs:` entry of the tool that has to be listed too.
    #[must_use]
    pub fn requires(&self) -> Option<&'static str> {
        self.requires.map(Requirement::example)
    }

    /// The `specs:` entry for `version`, or without one the usual entry.
    #[must_use]
    pub fn spec(&self, version: Option<&str>) -> String {
        match (self.installer, version) {
            (Installer::Versioned | Installer::Release, Some(version)) => format!("{}@{version}", self.id),
            (Installer::Versioned | Installer::Release, None) => self.default_spec.unwrap_or(self.id).to_owned(),
            (Installer::System | Installer::SystemOnMac, _) => self.id.to_owned(),
        }
    }

    /// Whether an image on `platform` gets the version its config names.
    pub(crate) fn honors_version(&self, platform: ToolchainPlatform) -> bool {
        match self.installer {
            Installer::Versioned | Installer::Release => true,
            Installer::System => false,
            Installer::SystemOnMac => platform == ToolchainPlatform::Linux,
        }
    }
}

/// A recipe of several tools.
#[derive(Debug)]
pub struct Stack {
    pub(crate) id: &'static str,
    pub(crate) requires: Option<Requirement>,
    /// Whether it can be given a version.
    pub(crate) has_version: bool,
    default_version: Option<&'static str>,
}

impl Stack {
    /// Its name in `stacks:`.
    #[must_use]
    pub const fn id(&self) -> &'static str {
        self.id
    }

    /// Whether it can be given a version.
    #[must_use]
    pub const fn takes_version(&self) -> bool {
        self.has_version
    }

    /// The version without one, when that is not the newest.
    #[must_use]
    pub const fn default_version(&self) -> Option<&'static str> {
        self.default_version
    }

    /// The `specs:` entry of the tool that has to be listed too.
    #[must_use]
    pub fn requires(&self) -> Option<&'static str> {
        self.requires.map(Requirement::example)
    }

    /// Whether it installs on `platform`. Every tool does on both.
    #[must_use]
    pub fn installs_on(&self, platform: ToolchainPlatform) -> bool {
        platform == ToolchainPlatform::MacOs || self.id != MAC_STACK
    }
}

macro_rules! tool {
    ($id:literal, $category:expr, $installer:expr, $requires:expr, $verify:literal, $default_spec:expr) => {
        Tool {
            id: $id,
            category: $category,
            installer: $installer,
            requires: $requires,
            verify: $verify,
            default_spec: $default_spec,
        }
    };
}

macro_rules! stack {
    ($id:literal, $requires:expr, $has_version:expr, $default_version:expr) => {
        Stack {
            id: $id,
            requires: $requires,
            has_version: $has_version,
            default_version: $default_version,
        }
    };
}

use Category::{Build, Cloud, JavaScript, Languages};
use Installer::{Release, System, SystemOnMac, Versioned};
use Requirement::{Erlang, Java, Node};

static TOOLS: &[Tool] = &[
    tool!(
        "node",
        Languages,
        Versioned,
        None,
        "node --version && npm --version",
        Some("node@22.23.3")
    ),
    tool!("go", Languages, Versioned, None, "go version", Some("go@1.27.2")),
    tool!(
        "rust",
        Languages,
        Versioned,
        None,
        "cargo --version",
        Some("rust@stable")
    ),
    tool!(
        "python",
        Languages,
        Versioned,
        None,
        "python --version",
        Some("python@3.13.16")
    ),
    tool!("ruby", Languages, Versioned, None, "ruby --version", Some("ruby@4.0.7")),
    tool!(
        "java",
        Languages,
        Versioned,
        None,
        "java -version",
        Some("java@temurin-21")
    ),
    tool!("bun", Languages, Versioned, None, "bun --version", Some("bun@latest")),
    tool!("deno", Languages, Versioned, None, "deno --version", Some("deno@2")),
    tool!("uv", Languages, Versioned, None, "uv --version", Some("uv@latest")),
    tool!("zig", Languages, Versioned, None, "zig version", Some("zig@latest")),
    tool!(
        "erlang",
        Languages,
        Versioned,
        None,
        "erl -noshell -eval 'halt().'",
        Some("erlang@latest")
    ),
    tool!(
        "elixir",
        Languages,
        Versioned,
        Some(Erlang),
        "elixir --version",
        Some("elixir@latest")
    ),
    tool!(
        "kotlin",
        Languages,
        Versioned,
        Some(Java),
        "kotlin -version",
        Some("kotlin@latest")
    ),
    tool!(
        "scala",
        Languages,
        Versioned,
        Some(Java),
        "scala --version",
        Some("scala@latest")
    ),
    tool!(
        "clojure",
        Languages,
        Versioned,
        Some(Java),
        "clojure --version",
        Some("clojure@latest")
    ),
    tool!(
        "dart",
        Languages,
        Versioned,
        None,
        "dart --version",
        Some("dart@latest")
    ),
    tool!(
        "swift",
        Languages,
        Versioned,
        None,
        "swift --version",
        Some("swift@6.4.0")
    ),
    tool!("lua", Languages, Versioned, None, "lua -v", Some("lua@latest")),
    tool!(
        "julia",
        Languages,
        Versioned,
        None,
        "julia --version",
        Some("julia@latest")
    ),
    tool!("php", Languages, System, None, "php --version", None),
    tool!("dotnet", Languages, System, None, "dotnet --list-sdks", None),
    tool!("pnpm", JavaScript, Versioned, Some(Node), "pnpm --version", None),
    tool!("yarn", JavaScript, Versioned, Some(Node), "yarn --version", None),
    tool!(
        "playwright",
        JavaScript,
        Versioned,
        Some(Node),
        "playwright --version",
        None
    ),
    tool!("cypress", JavaScript, Versioned, Some(Node), "cypress --version", None),
    tool!(
        "netlify-cli",
        JavaScript,
        Versioned,
        Some(Node),
        "netlify --version",
        None
    ),
    tool!(
        "firebase-tools",
        JavaScript,
        Versioned,
        Some(Node),
        "firebase --version",
        None
    ),
    tool!("typescript", JavaScript, Versioned, Some(Node), "tsc --version", None),
    tool!("eslint", JavaScript, Versioned, Some(Node), "eslint --version", None),
    tool!(
        "prettier",
        JavaScript,
        Versioned,
        Some(Node),
        "prettier --version",
        None
    ),
    tool!("turbo", JavaScript, Versioned, Some(Node), "turbo --version", None),
    tool!("nx", JavaScript, Versioned, Some(Node), "nx --version", None),
    tool!("cmake", Build, Versioned, None, "cmake --version", Some("cmake@latest")),
    tool!("ninja", Build, Versioned, None, "ninja --version", Some("ninja@latest")),
    tool!(
        "maven",
        Build,
        Versioned,
        Some(Java),
        "mvn --version",
        Some("maven@latest")
    ),
    tool!(
        "gradle",
        Build,
        Versioned,
        Some(Java),
        "gradle --version",
        Some("gradle@latest")
    ),
    tool!("sbt", Build, Versioned, Some(Java), "sbt --version", Some("sbt@latest")),
    tool!(
        "trimtest",
        Build,
        Release,
        None,
        "trimtest --version",
        Some("trimtest@latest")
    ),
    tool!("just", Build, Versioned, None, "just --version", Some("just@latest")),
    tool!("task", Build, Versioned, None, "task --version", Some("task@latest")),
    tool!("jq", Build, Versioned, None, "jq --version", Some("jq@latest")),
    tool!("yq", Build, Versioned, None, "yq --version", Some("yq@latest")),
    tool!(
        "direnv",
        Build,
        Versioned,
        None,
        "direnv version",
        Some("direnv@latest")
    ),
    tool!(
        "shellcheck",
        Build,
        Versioned,
        None,
        "shellcheck --version",
        Some("shellcheck@latest")
    ),
    tool!(
        "hadolint",
        Build,
        Versioned,
        None,
        "hadolint --version",
        Some("hadolint@latest")
    ),
    tool!("yamllint", Build, System, None, "yamllint --version", None),
    tool!("composer", Build, System, None, "composer --version", None),
    tool!("fastlane", Build, System, None, "fastlane --version", None),
    tool!(
        "terraform",
        Cloud,
        Versioned,
        None,
        "terraform version",
        Some("terraform@latest")
    ),
    tool!(
        "opentofu",
        Cloud,
        Versioned,
        None,
        "tofu --version",
        Some("opentofu@latest")
    ),
    tool!(
        "kubectl",
        Cloud,
        Versioned,
        None,
        "kubectl version --client",
        Some("kubectl@latest")
    ),
    tool!(
        "helm",
        Cloud,
        Versioned,
        None,
        "helm version --short",
        Some("helm@latest")
    ),
    tool!(
        "kustomize",
        Cloud,
        Versioned,
        None,
        "kustomize version",
        Some("kustomize@latest")
    ),
    tool!("k9s", Cloud, Versioned, None, "k9s version --short", Some("k9s@latest")),
    tool!(
        "pulumi",
        Cloud,
        Versioned,
        None,
        "pulumi version",
        Some("pulumi@latest")
    ),
    tool!(
        "packer",
        Cloud,
        Versioned,
        None,
        "packer --version",
        Some("packer@latest")
    ),
    tool!("vault", Cloud, Versioned, None, "vault version", Some("vault@latest")),
    tool!("gh", Cloud, Versioned, None, "gh --version", Some("gh@latest")),
    tool!("awscli", Cloud, SystemOnMac, None, "aws --version", None),
    tool!("gcloud", Cloud, SystemOnMac, None, "gcloud --version", None),
    tool!("supabase", Cloud, SystemOnMac, None, "supabase --version", None),
    tool!("flyctl", Cloud, SystemOnMac, None, "flyctl version", None),
];

/// React Native without Expo builds for iOS.
const MAC_STACK: &str = "react-native";

static STACKS: &[Stack] = &[
    stack!("flutter", None, true, Some("stable")),
    stack!("expo", Some(Node), true, None),
    stack!("react-native", None, false, None),
    stack!("vercel", Some(Node), true, None),
    stack!("cloudflare", Some(Node), true, None),
];

/// The tools that kinhin can install.
#[must_use]
pub fn catalog() -> &'static [Tool] {
    TOOLS
}

/// The stacks that kinhin can install.
#[must_use]
pub fn stacks() -> &'static [Stack] {
    STACKS
}

/// The tool with this id.
#[must_use]
pub fn find_tool(id: &str) -> Option<&'static Tool> {
    TOOLS.iter().find(|tool| tool.id == id)
}

/// The stack with this id.
pub(crate) fn find_stack(id: &str) -> Option<&'static Stack> {
    STACKS.iter().find(|stack| stack.id == id)
}

/// The ids of every stack.
pub(crate) fn stack_ids() -> impl Iterator<Item = &'static str> {
    STACKS.iter().map(|stack| stack.id)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The Swift catalog is the source until it is ported: the same entries, in the same order.
    #[test]
    fn the_catalog_has_the_tools_and_stacks_of_the_swift_one() {
        let path = concat!(
            env!("CARGO_MANIFEST_DIR"),
            "/../../Sources/KinhinKit/Images/ToolchainCatalog/ToolchainCatalog+Data.swift"
        );
        let source = std::fs::read_to_string(path).unwrap();
        let quoted = |entry: &str, key: &str| {
            let value = entry.split_once(&format!("{key}: \"")).map(|(_, rest)| rest);
            value
                .and_then(|rest| rest.split('"').next())
                .unwrap_or_default()
                .to_owned()
        };
        // Each entry goes from its id to the next one.
        let entries = source.split("\n            id: \"").skip(1);
        let theirs: Vec<_> = entries
            .map(|entry| {
                let id = entry.split('"').next().unwrap_or_default().to_owned();
                let (_, category) = entry.split_once("category: .").unwrap_or_default();
                let category = category.split(')').next().unwrap_or_default().to_owned();
                (id, quoted(entry, "verify"), quoted(entry, "defaultSpec"), category)
            })
            .collect();
        let tools = TOOLS.iter().map(|tool| {
            let spec = tool.default_spec().unwrap_or_default();
            let category = tool.category().name().to_owned();
            (
                tool.id().to_owned(),
                tool.verify().to_owned(),
                spec.to_owned(),
                category,
            )
        });
        let (their_tools, their_stacks) = theirs.split_at(TOOLS.len());
        assert_eq!(tools.collect::<Vec<_>>(), their_tools);
        let stacks: Vec<_> = their_stacks.iter().map(|(id, ..)| id.as_str()).collect();
        assert_eq!(stack_ids().collect::<Vec<_>>(), stacks);
    }

    #[test]
    fn whoever_picks_one_sees_what_it_takes() {
        let tool = |id| {
            let tool = find_tool(id).unwrap();
            (tool.takes_version(), tool.requires())
        };
        assert_eq!(tool("gradle"), (true, Some("java@temurin-21")));
        assert_eq!(tool("awscli"), (false, None));
        let found = stacks().iter().map(|stack| {
            let on_linux = stack.installs_on(ToolchainPlatform::Linux);
            assert!(stack.installs_on(ToolchainPlatform::MacOs));
            (
                stack.id(),
                stack.takes_version(),
                stack.default_version(),
                stack.requires(),
                on_linux,
            )
        });
        let node = Some("node@22");
        let expected = [
            ("flutter", true, Some("stable"), None, true),
            ("expo", true, None, node, true),
            ("react-native", false, None, None, false),
            ("vercel", true, None, node, true),
            ("cloudflare", true, None, node, true),
        ];
        assert_eq!(found.collect::<Vec<_>>(), expected);
    }

    #[test]
    fn some_installers_ignore_the_version() {
        let honors = |id, platform| find_tool(id).unwrap().honors_version(platform);
        assert_eq!(find_tool("node").unwrap().command(), "node");
        assert_eq!(catalog().len(), TOOLS.len());
        for (id, on_mac, on_linux) in [
            ("node", true, true),
            ("trimtest", true, true),
            ("php", false, false),
            ("fastlane", false, false),
            ("awscli", false, true),
        ] {
            assert_eq!(honors(id, ToolchainPlatform::MacOs), on_mac, "{id}");
            assert_eq!(honors(id, ToolchainPlatform::Linux), on_linux, "{id}");
        }
    }
}
