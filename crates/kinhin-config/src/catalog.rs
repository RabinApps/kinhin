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

/// A tool of the catalog. Every one installs on macOS and on Linux.
#[derive(Debug)]
pub struct Tool {
    pub(crate) id: &'static str,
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

    /// The `specs:` entry for `version`, or without one the usual entry.
    pub(crate) fn spec(&self, version: Option<&str>) -> String {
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
pub(crate) struct Stack {
    pub(crate) id: &'static str,
    pub(crate) requires: Option<Requirement>,
    /// Whether it can be given a version.
    pub(crate) has_version: bool,
}

macro_rules! tool {
    ($id:literal, $installer:expr, $requires:expr, $verify:literal, $default_spec:expr) => {
        Tool {
            id: $id,
            installer: $installer,
            requires: $requires,
            verify: $verify,
            default_spec: $default_spec,
        }
    };
}

macro_rules! stack {
    ($id:literal, $requires:expr, $has_version:expr) => {
        Stack {
            id: $id,
            requires: $requires,
            has_version: $has_version,
        }
    };
}

use Installer::{Release, System, SystemOnMac, Versioned};
use Requirement::{Erlang, Java, Node};

static TOOLS: &[Tool] = &[
    tool!(
        "node",
        Versioned,
        None,
        "node --version && npm --version",
        Some("node@22.23.3")
    ),
    tool!("go", Versioned, None, "go version", Some("go@1.27.2")),
    tool!("rust", Versioned, None, "cargo --version", Some("rust@stable")),
    tool!("python", Versioned, None, "python --version", Some("python@3.13.16")),
    tool!("ruby", Versioned, None, "ruby --version", Some("ruby@4.0.7")),
    tool!("java", Versioned, None, "java -version", Some("java@temurin-21")),
    tool!("bun", Versioned, None, "bun --version", Some("bun@latest")),
    tool!("deno", Versioned, None, "deno --version", Some("deno@2")),
    tool!("uv", Versioned, None, "uv --version", Some("uv@latest")),
    tool!("zig", Versioned, None, "zig version", Some("zig@latest")),
    tool!(
        "erlang",
        Versioned,
        None,
        "erl -noshell -eval 'halt().'",
        Some("erlang@latest")
    ),
    tool!(
        "elixir",
        Versioned,
        Some(Erlang),
        "elixir --version",
        Some("elixir@latest")
    ),
    tool!(
        "kotlin",
        Versioned,
        Some(Java),
        "kotlin -version",
        Some("kotlin@latest")
    ),
    tool!("scala", Versioned, Some(Java), "scala --version", Some("scala@latest")),
    tool!(
        "clojure",
        Versioned,
        Some(Java),
        "clojure --version",
        Some("clojure@latest")
    ),
    tool!("dart", Versioned, None, "dart --version", Some("dart@latest")),
    tool!("swift", Versioned, None, "swift --version", Some("swift@6.4.0")),
    tool!("lua", Versioned, None, "lua -v", Some("lua@latest")),
    tool!("julia", Versioned, None, "julia --version", Some("julia@latest")),
    tool!("php", System, None, "php --version", None),
    tool!("dotnet", System, None, "dotnet --list-sdks", None),
    tool!("pnpm", Versioned, Some(Node), "pnpm --version", None),
    tool!("yarn", Versioned, Some(Node), "yarn --version", None),
    tool!("playwright", Versioned, Some(Node), "playwright --version", None),
    tool!("cypress", Versioned, Some(Node), "cypress --version", None),
    tool!("netlify-cli", Versioned, Some(Node), "netlify --version", None),
    tool!("firebase-tools", Versioned, Some(Node), "firebase --version", None),
    tool!("typescript", Versioned, Some(Node), "tsc --version", None),
    tool!("eslint", Versioned, Some(Node), "eslint --version", None),
    tool!("prettier", Versioned, Some(Node), "prettier --version", None),
    tool!("turbo", Versioned, Some(Node), "turbo --version", None),
    tool!("nx", Versioned, Some(Node), "nx --version", None),
    tool!("cmake", Versioned, None, "cmake --version", Some("cmake@latest")),
    tool!("ninja", Versioned, None, "ninja --version", Some("ninja@latest")),
    tool!("maven", Versioned, Some(Java), "mvn --version", Some("maven@latest")),
    tool!(
        "gradle",
        Versioned,
        Some(Java),
        "gradle --version",
        Some("gradle@latest")
    ),
    tool!("sbt", Versioned, Some(Java), "sbt --version", Some("sbt@latest")),
    tool!("trimtest", Release, None, "trimtest --version", Some("trimtest@latest")),
    tool!("just", Versioned, None, "just --version", Some("just@latest")),
    tool!("task", Versioned, None, "task --version", Some("task@latest")),
    tool!("jq", Versioned, None, "jq --version", Some("jq@latest")),
    tool!("yq", Versioned, None, "yq --version", Some("yq@latest")),
    tool!("direnv", Versioned, None, "direnv version", Some("direnv@latest")),
    tool!(
        "shellcheck",
        Versioned,
        None,
        "shellcheck --version",
        Some("shellcheck@latest")
    ),
    tool!(
        "hadolint",
        Versioned,
        None,
        "hadolint --version",
        Some("hadolint@latest")
    ),
    tool!("yamllint", System, None, "yamllint --version", None),
    tool!("composer", System, None, "composer --version", None),
    tool!("fastlane", System, None, "fastlane --version", None),
    tool!(
        "terraform",
        Versioned,
        None,
        "terraform version",
        Some("terraform@latest")
    ),
    tool!("opentofu", Versioned, None, "tofu --version", Some("opentofu@latest")),
    tool!(
        "kubectl",
        Versioned,
        None,
        "kubectl version --client",
        Some("kubectl@latest")
    ),
    tool!("helm", Versioned, None, "helm version --short", Some("helm@latest")),
    tool!(
        "kustomize",
        Versioned,
        None,
        "kustomize version",
        Some("kustomize@latest")
    ),
    tool!("k9s", Versioned, None, "k9s version --short", Some("k9s@latest")),
    tool!("pulumi", Versioned, None, "pulumi version", Some("pulumi@latest")),
    tool!("packer", Versioned, None, "packer --version", Some("packer@latest")),
    tool!("vault", Versioned, None, "vault version", Some("vault@latest")),
    tool!("gh", Versioned, None, "gh --version", Some("gh@latest")),
    tool!("awscli", SystemOnMac, None, "aws --version", None),
    tool!("gcloud", SystemOnMac, None, "gcloud --version", None),
    tool!("supabase", SystemOnMac, None, "supabase --version", None),
    tool!("flyctl", SystemOnMac, None, "flyctl version", None),
];

static STACKS: &[Stack] = &[
    stack!("flutter", None, true),
    stack!("expo", Some(Node), true),
    stack!("react-native", None, false),
    stack!("vercel", Some(Node), true),
    stack!("cloudflare", Some(Node), true),
];

/// The tools that kinhin can install.
#[must_use]
pub fn catalog() -> &'static [Tool] {
    TOOLS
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
                (id, quoted(entry, "verify"), quoted(entry, "defaultSpec"))
            })
            .collect();
        let tools = TOOLS.iter().map(|tool| {
            let spec = tool.default_spec().unwrap_or_default();
            (tool.id().to_owned(), tool.verify().to_owned(), spec.to_owned())
        });
        let (their_tools, their_stacks) = theirs.split_at(TOOLS.len());
        assert_eq!(tools.collect::<Vec<_>>(), their_tools);
        let stacks: Vec<_> = their_stacks.iter().map(|(id, ..)| id.as_str()).collect();
        assert_eq!(stack_ids().collect::<Vec<_>>(), stacks);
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
