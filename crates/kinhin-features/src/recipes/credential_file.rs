//! The files in which common tools keep a sign-in, and how to tell one that holds it from one that only has settings.
//! `RecipeCredentialFile.swift`.

use super::pattern::{Pattern, is_match, pattern};

/// A kind of file.
pub(super) struct CredentialFile {
    /// What such a file holds, for a message.
    pub(super) kind: &'static str,
    /// The names, some with their folder.
    names: &'static [&'static str],
    holds: Pattern,
}

/// A pattern for a value behind `$before` that is not a reference to a variable: that is how these files are kept free of
/// secrets.
macro_rules! value_after {
    ($before:literal) => {
        pattern!(concat!("(?im)", $before, r#"["']?[^$%<"'\s]"#))
    };
}

static FILES: [CredentialFile; 13] = [
    CredentialFile {
        kind: "an SSH private key",
        names: &[
            "id_rsa",
            "id_dsa",
            "id_ecdsa",
            "id_ed25519",
            "id_ecdsa_sk",
            "id_ed25519_sk",
        ],
        holds: pattern!("PRIVATE KEY"),
    },
    CredentialFile {
        kind: "a sign-in to a package registry",
        names: &[".npmrc", "npmrc", ".yarnrc", ".yarnrc.yml", ".pnpmrc"],
        holds: value_after!(r#"(?:_authToken|_auth|_password|npmAuthToken|npmAuthIdent)["']?\s*[=:]\s*"#),
    },
    CredentialFile {
        kind: "a saved password",
        names: &[".netrc", "_netrc"],
        holds: value_after!(r"\bpassword\s+"),
    },
    CredentialFile {
        kind: "a sign-in to an image registry",
        names: &[".docker/config.json", ".dockercfg", "containers/auth.json"],
        holds: pattern!(r#"(?i)"(?:auth|identitytoken|registrytoken|password)"\s*:\s*"[^"]"#),
    },
    CredentialFile {
        kind: "a saved Git sign-in",
        names: &[".git-credentials", "git/credentials"],
        holds: pattern!(r"://[^/\s]*:[^/\s]+@"),
    },
    CredentialFile {
        kind: "an AWS key",
        names: &[".aws/credentials", ".aws/config"],
        holds: value_after!(r"^\s*aws_(?:secret_access_key|session_token)\s*=\s*"),
    },
    CredentialFile {
        kind: "a sign-in to a Kubernetes cluster",
        names: &[".kube/config"],
        holds: value_after!(r"^\s*(?:client-key-data|token|password)\s*:\s*"),
    },
    CredentialFile {
        kind: "a sign-in to GitHub",
        names: &["gh/hosts.yml"],
        holds: value_after!(r"oauth_token\s*:\s*"),
    },
    CredentialFile {
        kind: "a sign-in to GitLab",
        names: &["glab-cli/config.yml"],
        holds: value_after!(r"^\s*token\s*:\s*"),
    },
    CredentialFile {
        kind: "a sign-in to PyPI",
        names: &[".pypirc"],
        holds: value_after!(r"^\s*password\s*[=:]\s*"),
    },
    CredentialFile {
        kind: "a sign-in to crates.io",
        names: &[".cargo/credentials", ".cargo/credentials.toml"],
        holds: value_after!(r"^\s*token\s*=\s*"),
    },
    CredentialFile {
        kind: "a sign-in to RubyGems",
        names: &[".gem/credentials"],
        holds: value_after!(r"api_key\s*:\s*"),
    },
    CredentialFile {
        kind: "a sign-in to Terraform",
        names: &["credentials.tfrc.json"],
        holds: pattern!(r#"(?i)"token"\s*:\s*"[^"]"#),
    },
];

impl CredentialFile {
    /// The kind of the file called `name` in the folder `parent`, both in lowercase.
    pub(super) fn named(name: &str, parent: &str) -> Option<&'static Self> {
        let path = format!("{parent}/{name}");
        let is_it = |file: &&Self| file.names.iter().any(|known| *known == name || *known == path);
        FILES.iter().find(is_it)
    }

    /// Whether `text` has a credential of this kind, and not only settings.
    pub(super) fn holds_one(&self, text: &str) -> bool {
        is_match(&self.holds, text)
    }
}
