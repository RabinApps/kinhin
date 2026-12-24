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
pub(crate) struct Tool {
    pub(crate) id: &'static str,
    pub(crate) installer: Installer,
    pub(crate) requires: Option<Requirement>,
}

impl Tool {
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
    ($id:literal, $installer:expr, $requires:expr) => {
        Tool {
            id: $id,
            installer: $installer,
            requires: $requires,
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
    tool!("node", Versioned, None),
    tool!("go", Versioned, None),
    tool!("rust", Versioned, None),
    tool!("python", Versioned, None),
    tool!("ruby", Versioned, None),
    tool!("java", Versioned, None),
    tool!("bun", Versioned, None),
    tool!("deno", Versioned, None),
    tool!("uv", Versioned, None),
    tool!("zig", Versioned, None),
    tool!("erlang", Versioned, None),
    tool!("elixir", Versioned, Some(Erlang)),
    tool!("kotlin", Versioned, Some(Java)),
    tool!("scala", Versioned, Some(Java)),
    tool!("clojure", Versioned, Some(Java)),
    tool!("dart", Versioned, None),
    tool!("swift", Versioned, None),
    tool!("lua", Versioned, None),
    tool!("julia", Versioned, None),
    tool!("php", System, None),
    tool!("dotnet", System, None),
    tool!("pnpm", Versioned, Some(Node)),
    tool!("yarn", Versioned, Some(Node)),
    tool!("playwright", Versioned, Some(Node)),
    tool!("cypress", Versioned, Some(Node)),
    tool!("netlify-cli", Versioned, Some(Node)),
    tool!("firebase-tools", Versioned, Some(Node)),
    tool!("typescript", Versioned, Some(Node)),
    tool!("eslint", Versioned, Some(Node)),
    tool!("prettier", Versioned, Some(Node)),
    tool!("turbo", Versioned, Some(Node)),
    tool!("nx", Versioned, Some(Node)),
    tool!("cmake", Versioned, None),
    tool!("ninja", Versioned, None),
    tool!("maven", Versioned, Some(Java)),
    tool!("gradle", Versioned, Some(Java)),
    tool!("sbt", Versioned, Some(Java)),
    tool!("trimtest", Release, None),
    tool!("just", Versioned, None),
    tool!("task", Versioned, None),
    tool!("jq", Versioned, None),
    tool!("yq", Versioned, None),
    tool!("direnv", Versioned, None),
    tool!("shellcheck", Versioned, None),
    tool!("hadolint", Versioned, None),
    tool!("yamllint", System, None),
    tool!("composer", System, None),
    tool!("fastlane", System, None),
    tool!("terraform", Versioned, None),
    tool!("opentofu", Versioned, None),
    tool!("kubectl", Versioned, None),
    tool!("helm", Versioned, None),
    tool!("kustomize", Versioned, None),
    tool!("k9s", Versioned, None),
    tool!("pulumi", Versioned, None),
    tool!("packer", Versioned, None),
    tool!("vault", Versioned, None),
    tool!("gh", Versioned, None),
    tool!("awscli", SystemOnMac, None),
    tool!("gcloud", SystemOnMac, None),
    tool!("supabase", SystemOnMac, None),
    tool!("flyctl", SystemOnMac, None),
];

static STACKS: &[Stack] = &[
    stack!("flutter", None, true),
    stack!("expo", Some(Node), true),
    stack!("react-native", None, false),
    stack!("vercel", Some(Node), true),
    stack!("cloudflare", Some(Node), true),
];

/// The tool with this id.
pub(crate) fn find_tool(id: &str) -> Option<&'static Tool> {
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

    /// The Swift catalog is the source until it is ported: the same ids, in the same order.
    #[test]
    fn the_catalog_has_the_tools_and_stacks_of_the_swift_one() {
        let path = concat!(
            env!("CARGO_MANIFEST_DIR"),
            "/../../Sources/KinhinKit/Images/ToolchainCatalog/ToolchainCatalog+Data.swift"
        );
        let source = std::fs::read_to_string(path).unwrap();
        let ids: Vec<&str> = source
            .lines()
            .filter_map(|line| line.trim_start().strip_prefix("id: \"")?.split('"').next())
            .collect();
        let ours: Vec<&str> = TOOLS.iter().map(|tool| tool.id).chain(stack_ids()).collect();
        assert_eq!(ours, ids);
    }

    #[test]
    fn some_installers_ignore_the_version() {
        let honors = |id, platform| find_tool(id).unwrap().honors_version(platform);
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
