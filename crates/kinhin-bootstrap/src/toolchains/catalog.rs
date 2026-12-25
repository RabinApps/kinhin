//! What kinhin can install, and how. Everything else in `toolchains.specs` goes to mise as it is.

use crate::container::CacheVariable;

/// The name of a formula or a cask of Homebrew.
pub(super) type Formula = &'static str;

/// How a tool gets into an image.
#[derive(Clone, Copy, Debug)]
pub(super) enum Installer {
    /// With mise. This is what is installed when no version is named.
    Mise(&'static str),
    /// With mise on Linux and with Homebrew on macOS.
    MiseOrBrew(&'static str, Formula),
    /// A global npm package.
    Npm(&'static str),
    /// A Ruby gem.
    Gem(&'static str),
    /// A Debian package on Linux, and Homebrew's on macOS.
    AptOrBrew(&'static str, Formula),
    /// The releases of this GitHub repository.
    Release(&'static str),
}

/// One tool.
#[derive(Debug)]
pub(super) struct Tool {
    pub(super) id: &'static str,
    pub(super) summary: &'static str,
    pub(super) installer: Installer,
    /// Runs it, to see that it works.
    pub(super) check: &'static str,
    /// The tool it needs. It is never installed by itself: the config has to name it.
    pub(super) requires: Option<&'static str>,
    pub(super) caches: &'static [CacheVariable],
    /// Debian packages with what it links. `a|b` is one library that has another name in some releases.
    pub(super) libraries: &'static [&'static str],
}

impl Tool {
    const fn new(id: &'static str, summary: &'static str, installer: Installer, check: &'static str) -> Self {
        Self {
            id,
            summary,
            installer,
            check,
            requires: None,
            caches: &[],
            libraries: &[],
        }
    }

    const fn needing(mut self, id: &'static str) -> Self {
        self.requires = Some(id);
        self
    }

    const fn caching(mut self, caches: &'static [CacheVariable]) -> Self {
        self.caches = caches;
        self
    }

    const fn with_libraries(mut self, libraries: &'static [&'static str]) -> Self {
        self.libraries = libraries;
        self
    }

    /// Whether a version can be asked for.
    pub(super) const fn has_version(&self) -> bool {
        match self.installer {
            Installer::Mise(_) | Installer::MiseOrBrew(..) | Installer::Npm(_) | Installer::Release(_) => true,
            Installer::Gem(_) | Installer::AptOrBrew(..) => false,
        }
    }
}

/// How a stack gets into an image.
#[derive(Clone, Copy, Debug)]
pub(super) enum Recipe {
    /// Flutter, from its git repository.
    Flutter,
    /// A global npm package.
    Npm(&'static str),
    /// Not at all: React Native without Expo builds for iOS.
    ReactNative,
}

/// Several tools under one name.
#[derive(Debug)]
pub(super) struct Stack {
    pub(super) id: &'static str,
    pub(super) summary: &'static str,
    pub(super) recipe: Recipe,
    pub(super) check: &'static str,
    pub(super) requires: Option<&'static str>,
}

/// What Flutter needs, and what it builds Linux programs with.
pub(super) const FLUTTER_PACKAGES: [&str; 12] = [
    "curl",
    "git",
    "unzip",
    "xz-utils",
    "zip",
    "libglu1-mesa",
    "clang",
    "cmake",
    "ninja-build",
    "pkg-config",
    "libgtk-3-dev",
    "liblzma-dev",
];

/// The tool with this id.
pub(super) fn find_tool(id: &str) -> Option<&'static Tool> {
    TOOLS.iter().find(|tool| tool.id == id)
}

/// The tool that is this formula of Homebrew.
pub(super) fn find_formula(name: &str) -> Option<&'static Tool> {
    TOOLS.iter().find(|tool| match tool.installer {
        Installer::MiseOrBrew(_, formula) | Installer::AptOrBrew(_, formula) => formula == name,
        _ => false,
    })
}

/// The stack with this id.
pub(super) fn find_stack(id: &str) -> Option<&'static Stack> {
    STACKS.iter().find(|stack| stack.id == id)
}

pub(super) const fn cache(name: &'static str, subdirectory: &'static str) -> CacheVariable {
    CacheVariable { name, subdirectory }
}

pub(super) static TOOLS: &[Tool] = &[
    Tool::new(
        "node",
        "JavaScript runtime (npm included)",
        Installer::Mise("node@22.23.3"),
        "node --version && npm --version",
    )
    .caching(&[cache("NPM_CONFIG_CACHE", "npm")]),
    Tool::new("go", "Go toolchain", Installer::Mise("go@1.27.2"), "go version")
        .caching(&[cache("GOMODCACHE", "go/mod"), cache("GOCACHE", "go/build")]),
    Tool::new(
        "rust",
        "Rust toolchain (rustc + cargo)",
        Installer::Mise("rust@stable"),
        "cargo --version",
    ),
    Tool::new(
        "python",
        "Python (mise-managed)",
        Installer::Mise("python@3.13.16"),
        "python --version",
    )
    .caching(&[cache("UV_CACHE_DIR", "uv"), cache("PIP_CACHE_DIR", "pip")]),
    Tool::new(
        "ruby",
        "Ruby (mise-managed)",
        Installer::Mise("ruby@4.0.7"),
        "ruby --version",
    ),
    Tool::new(
        "java",
        "JDK (Temurin via mise)",
        Installer::Mise("java@temurin-21"),
        "java -version",
    )
    .caching(&[cache("GRADLE_USER_HOME", "gradle")]),
    Tool::new(
        "bun",
        "Bun runtime and package manager",
        Installer::Mise("bun@latest"),
        "bun --version",
    )
    .caching(&[cache("BUN_INSTALL_CACHE_DIR", "bun")]),
    Tool::new("deno", "Deno runtime", Installer::Mise("deno@2"), "deno --version")
        .caching(&[cache("DENO_DIR", "deno")]),
    Tool::new(
        "uv",
        "Astral uv Python package manager",
        Installer::Mise("uv@latest"),
        "uv --version",
    )
    .caching(&[cache("UV_CACHE_DIR", "uv")]),
    Tool::new(
        "zig",
        "Zig compiler and build system",
        Installer::Mise("zig@latest"),
        "zig version",
    ),
    Tool::new(
        "erlang",
        "Erlang/OTP",
        Installer::Mise("erlang@latest"),
        "erl -noshell -eval 'halt().'",
    ),
    Tool::new(
        "elixir",
        "Elixir (needs Erlang)",
        Installer::Mise("elixir@latest"),
        "elixir --version",
    )
    .needing("erlang"),
    Tool::new(
        "kotlin",
        "Kotlin compiler",
        Installer::Mise("kotlin@latest"),
        "kotlin -version",
    )
    .needing("java"),
    Tool::new("scala", "Scala 3", Installer::Mise("scala@latest"), "scala --version").needing("java"),
    Tool::new(
        "clojure",
        "Clojure CLI tools",
        Installer::Mise("clojure@latest"),
        "clojure --version",
    )
    .needing("java"),
    Tool::new("dart", "Dart SDK", Installer::Mise("dart@latest"), "dart --version"),
    Tool::new(
        "swift",
        "Swift toolchain (Linux and macOS)",
        Installer::Mise("swift@6.4.0"),
        "swift --version",
    )
    .with_libraries(&[
        "build-essential",
        "libcurl4t64|libcurl4",
        "libedit2",
        "libncurses6",
        "libpython3-dev",
        "libsqlite3-0",
        "libxml2",
        "tzdata",
    ]),
    Tool::new("lua", "Lua and LuaRocks", Installer::Mise("lua@latest"), "lua -v"),
    Tool::new("julia", "Julia", Installer::Mise("julia@latest"), "julia --version"),
    Tool::new(
        "php",
        "PHP runtime: Homebrew on macOS, apt on Linux (no @version)",
        Installer::AptOrBrew("php-cli", "php"),
        "php --version",
    ),
    Tool::new(
        "dotnet",
        ".NET SDK (C#/F#/VB): brew cask on macOS, apt on Linux; no @version",
        Installer::AptOrBrew("dotnet-sdk-10.0", "dotnet-sdk"),
        "dotnet --list-sdks",
    )
    .caching(&[cache("NUGET_PACKAGES", "nuget")]),
    Tool::new(
        "pnpm",
        "pnpm package manager (global)",
        Installer::Npm("pnpm"),
        "pnpm --version",
    )
    .needing("node")
    .caching(&[cache("npm_config_store_dir", "pnpm-store")]),
    Tool::new(
        "yarn",
        "Yarn classic (global)",
        Installer::Npm("yarn"),
        "yarn --version",
    )
    .needing("node")
    .caching(&[cache("YARN_CACHE_FOLDER", "yarn")]),
    Tool::new(
        "playwright",
        "Playwright e2e runner + browsers cache",
        Installer::Npm("playwright"),
        "playwright --version",
    )
    .needing("node")
    .caching(&[cache("PLAYWRIGHT_BROWSERS_PATH", "playwright")]),
    Tool::new(
        "cypress",
        "Cypress e2e runner + binary cache",
        Installer::Npm("cypress"),
        "cypress --version",
    )
    .needing("node")
    .caching(&[cache("CYPRESS_CACHE_FOLDER", "cypress")]),
    Tool::new(
        "netlify-cli",
        "Netlify deploy CLI",
        Installer::Npm("netlify-cli"),
        "netlify --version",
    )
    .needing("node"),
    Tool::new(
        "firebase-tools",
        "Firebase deploy CLI",
        Installer::Npm("firebase-tools"),
        "firebase --version",
    )
    .needing("node"),
    Tool::new(
        "typescript",
        "TypeScript compiler (tsc)",
        Installer::Npm("typescript"),
        "tsc --version",
    )
    .needing("node"),
    Tool::new("eslint", "ESLint", Installer::Npm("eslint"), "eslint --version").needing("node"),
    Tool::new(
        "prettier",
        "Prettier formatter",
        Installer::Npm("prettier"),
        "prettier --version",
    )
    .needing("node"),
    Tool::new(
        "turbo",
        "Turborepo build system",
        Installer::Npm("turbo"),
        "turbo --version",
    )
    .needing("node"),
    Tool::new("nx", "Nx monorepo build system", Installer::Npm("nx"), "nx --version").needing("node"),
    Tool::new("cmake", "CMake", Installer::Mise("cmake@latest"), "cmake --version"),
    Tool::new(
        "ninja",
        "Ninja build system",
        Installer::Mise("ninja@latest"),
        "ninja --version",
    ),
    Tool::new(
        "maven",
        "Apache Maven",
        Installer::Mise("maven@latest"),
        "mvn --version",
    )
    .needing("java"),
    Tool::new("gradle", "Gradle", Installer::Mise("gradle@latest"), "gradle --version").needing("java"),
    Tool::new(
        "sbt",
        "sbt (Scala build tool)",
        Installer::Mise("sbt@latest"),
        "sbt --version",
    )
    .needing("java"),
    Tool::new(
        "trimtest",
        "trimtest, from its GitHub releases",
        Installer::Release("RabinApps/trimtest"),
        "trimtest --version",
    ),
    Tool::new(
        "just",
        "just command runner",
        Installer::Mise("just@latest"),
        "just --version",
    ),
    Tool::new(
        "task",
        "Task (go-task) runner",
        Installer::Mise("task@latest"),
        "task --version",
    ),
    Tool::new("jq", "jq JSON processor", Installer::Mise("jq@latest"), "jq --version"),
    Tool::new("yq", "yq YAML processor", Installer::Mise("yq@latest"), "yq --version"),
    Tool::new("direnv", "direnv", Installer::Mise("direnv@latest"), "direnv version"),
    Tool::new(
        "shellcheck",
        "ShellCheck shell linter",
        Installer::Mise("shellcheck@latest"),
        "shellcheck --version",
    ),
    Tool::new(
        "hadolint",
        "hadolint Dockerfile linter",
        Installer::Mise("hadolint@latest"),
        "hadolint --version",
    ),
    Tool::new(
        "yamllint",
        "YAML linter: Homebrew on macOS, apt on Linux (no @version)",
        Installer::AptOrBrew("yamllint", "yamllint"),
        "yamllint --version",
    ),
    Tool::new(
        "composer",
        "PHP dependency manager: Homebrew on macOS, apt on Linux (no @version)",
        Installer::AptOrBrew("composer", "composer"),
        "composer --version",
    ),
    Tool::new(
        "fastlane",
        "iOS/Android release automation (gem; needs Ruby, apt provides it on Linux)",
        Installer::Gem("fastlane"),
        "fastlane --version",
    ),
    Tool::new(
        "terraform",
        "Terraform CLI",
        Installer::Mise("terraform@latest"),
        "terraform version",
    ),
    Tool::new(
        "opentofu",
        "OpenTofu (Terraform-compatible CLI)",
        Installer::Mise("opentofu@latest"),
        "tofu --version",
    ),
    Tool::new(
        "kubectl",
        "Kubernetes CLI",
        Installer::Mise("kubectl@latest"),
        "kubectl version --client",
    ),
    Tool::new(
        "helm",
        "Helm (Kubernetes package manager)",
        Installer::Mise("helm@latest"),
        "helm version --short",
    ),
    Tool::new(
        "kustomize",
        "Kustomize",
        Installer::Mise("kustomize@latest"),
        "kustomize version",
    ),
    Tool::new(
        "k9s",
        "k9s Kubernetes TUI",
        Installer::Mise("k9s@latest"),
        "k9s version --short",
    ),
    Tool::new(
        "pulumi",
        "Pulumi CLI",
        Installer::Mise("pulumi@latest"),
        "pulumi version",
    ),
    Tool::new(
        "packer",
        "HashiCorp Packer",
        Installer::Mise("packer@latest"),
        "packer --version",
    ),
    Tool::new(
        "vault",
        "HashiCorp Vault CLI",
        Installer::Mise("vault@latest"),
        "vault version",
    ),
    Tool::new(
        "gh",
        "GitHub CLI (auth via $GH_TOKEN per job)",
        Installer::Mise("gh@latest"),
        "gh --version",
    ),
    Tool::new(
        "awscli",
        "AWS CLI v2: Homebrew on macOS, mise on Linux (no @version on macOS)",
        Installer::MiseOrBrew("awscli@latest", "awscli"),
        "aws --version",
    ),
    Tool::new(
        "gcloud",
        "Google Cloud SDK: Homebrew on macOS, mise on Linux (no @version on macOS)",
        Installer::MiseOrBrew("gcloud@latest", "google-cloud-sdk"),
        "gcloud --version",
    ),
    Tool::new(
        "supabase",
        "Supabase CLI: Homebrew on macOS, mise on Linux (no @version on macOS)",
        Installer::MiseOrBrew("supabase@latest", "supabase"),
        "supabase --version",
    ),
    Tool::new(
        "flyctl",
        "Fly.io deploy CLI: Homebrew on macOS, mise on Linux (no @version on macOS)",
        Installer::MiseOrBrew("flyctl@latest", "flyctl"),
        "flyctl version",
    ),
];

pub(super) static STACKS: &[Stack] = &[
    Stack {
        id: "flutter",
        summary: "Flutter SDK via fvm (+ CocoaPods for iOS builds)",
        recipe: Recipe::Flutter,
        check: "/opt/flutter/bin/flutter --version",
        requires: None,
    },
    Stack {
        id: "expo",
        summary: "Expo application services CLI (eas-cli)",
        recipe: Recipe::Npm("eas-cli"),
        check: "eas --version",
        requires: Some("node"),
    },
    Stack {
        id: "react-native",
        summary: "Direct React Native (no Expo): watchman, CocoaPods, JDK 17 — add node yourself",
        recipe: Recipe::ReactNative,
        check: "watchman --version && pod --version && java -version",
        requires: None,
    },
    Stack {
        id: "vercel",
        summary: "Vercel deploy CLI (auth via $VERCEL_TOKEN per job)",
        recipe: Recipe::Npm("vercel"),
        check: "vercel --version",
        requires: Some("node"),
    },
    Stack {
        id: "cloudflare",
        summary: "Cloudflare Workers deploy CLI (auth via $CLOUDFLARE_API_TOKEN per job)",
        recipe: Recipe::Npm("wrangler"),
        check: "wrangler --version",
        requires: Some("node"),
    },
];

#[cfg(test)]
mod tests {
    use super::*;

    /// The catalog is made by the compiler, so this is the only time that its functions run.
    #[test]
    fn an_entry_says_what_a_tool_needs() {
        let tool = Tool::new("a", "b", Installer::Npm("c"), "d")
            .needing("node")
            .caching(&[])
            .with_libraries(&["libe"]);
        assert_eq!((tool.id, tool.summary, tool.check), ("a", "b", "d"));
        assert_eq!((tool.requires, tool.libraries), (Some("node"), ["libe"].as_slice()));
        assert!(tool.has_version() && tool.caches.is_empty());
        let variable = cache("DIRECTORY", "f");
        assert_eq!((variable.name, variable.subdirectory), ("DIRECTORY", "f"));
    }
}
