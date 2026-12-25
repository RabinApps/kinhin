//! The CI systems that kinhin writes pipeline files for: every forge it has runners for, and Buildkite. `CISystem.swift`.

use std::path::Path;

use reqwest::Url;

use super::Repository;

/// A CI system.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum CiSystem {
    /// GitHub Actions.
    Github,
    /// Gitea Actions.
    Gitea,
    /// Forgejo Actions.
    Forgejo,
    /// GitLab CI.
    Gitlab,
    /// Bitbucket Pipelines.
    Bitbucket,
    /// Azure Pipelines.
    Azure,
    /// Buildkite.
    Buildkite,
}

impl CiSystem {
    /// All of them.
    pub const ALL: [Self; 7] = [
        Self::Github,
        Self::Gitea,
        Self::Forgejo,
        Self::Gitlab,
        Self::Bitbucket,
        Self::Azure,
        Self::Buildkite,
    ];

    /// Its name on a command line.
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::Github => "github",
            Self::Gitea => "gitea",
            Self::Forgejo => "forgejo",
            Self::Gitlab => "gitlab",
            Self::Bitbucket => "bitbucket",
            Self::Azure => "azure",
            Self::Buildkite => "buildkite",
        }
    }

    /// The one that a project uses. The files of Buildkite and Azure count first, because those run for any host, then the
    /// host of the remote `origin`, then the files of the others, and GitHub when nothing says.
    #[must_use]
    pub fn detect(repository: &Repository) -> Self {
        let has = |path: &str| repository.exists(&repository.at(path));
        if has(".buildkite") {
            return Self::Buildkite;
        }
        if has("azure-pipelines.yml") || has(".azure-pipelines") {
            return Self::Azure;
        }
        let config = repository.read(&repository.at(".git/config")).ok();
        let origin = config.as_deref().and_then(origin);
        let files = [
            (".forgejo/workflows", Self::Forgejo),
            (".gitea/workflows", Self::Gitea),
            (".gitlab-ci.yml", Self::Gitlab),
            ("bitbucket-pipelines.yml", Self::Bitbucket),
        ];
        let by_file = || files.into_iter().find(|(path, _)| has(path)).map(|(_, system)| system);
        origin
            .and_then(Self::of_remote)
            .or_else(by_file)
            .unwrap_or(Self::Github)
    }

    /// The one that the host of a remote stands for, if its name says so.
    fn of_remote(remote: &str) -> Option<Self> {
        let name = host(remote)?.to_lowercase();
        let is_azure = matches!(&*name, "dev.azure.com" | "ssh.dev.azure.com") || name.ends_with(".visualstudio.com");
        let names = [
            (name == "github.com" || name.ends_with(".ghe.com"), Self::Github),
            (name == "bitbucket.org", Self::Bitbucket),
            (is_azure, Self::Azure),
            (name == "codeberg.org" || name.contains("forgejo"), Self::Forgejo),
            (name.contains("gitea"), Self::Gitea),
            (name.contains("gitlab"), Self::Gitlab),
        ];
        names.into_iter().find(|(is_it, _)| *is_it).map(|(_, system)| system)
    }
}

/// The host of `https://host/path`, `ssh://host/path` and `user@host:path`.
fn host(remote: &str) -> Option<String> {
    if remote.contains("://") {
        return Url::parse(remote).ok()?.host_str().map(str::to_owned);
    }
    let before_path = remote.split_once(':').map_or(remote, |(host, _)| host);
    // A path on this machine has no host.
    let is_path = Path::new(remote).is_absolute();
    before_path.rsplit('@').next().filter(|_| !is_path).map(str::to_owned)
}

/// The address of the remote `origin` in a `.git/config`.
fn origin(config: &str) -> Option<&str> {
    let mut is_origin = false;
    for line in config.lines().map(str::trim) {
        if line.starts_with('[') {
            is_origin = line == "[remote \"origin\"]";
        } else if let Some((key, value)) = line.split_once('=').filter(|_| is_origin)
            && key.trim() == "url"
        {
            return Some(value.trim());
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use super::super::projects::tests::Rig;
    use super::*;

    #[test]
    fn a_remote_tells_the_system() {
        for (remote, expected) in [
            ("https://github.com/a/b.git", Some(CiSystem::Github)),
            ("git@GitHub.com:a/b.git", Some(CiSystem::Github)),
            ("ssh://git@acme.ghe.com/a/b", Some(CiSystem::Github)),
            ("https://bitbucket.org/a/b", Some(CiSystem::Bitbucket)),
            ("git@ssh.dev.azure.com:v3/a/b/c", Some(CiSystem::Azure)),
            ("https://acme.visualstudio.com/a", Some(CiSystem::Azure)),
            ("https://codeberg.org/a/b", Some(CiSystem::Forgejo)),
            ("https://git.forgejo.example/a", Some(CiSystem::Forgejo)),
            ("gitea.example:a/b", Some(CiSystem::Gitea)),
            ("https://gitlab.com/a/b", Some(CiSystem::Gitlab)),
            ("https://git.example.com/a", None),
            ("https://", None),
            #[cfg(unix)]
            ("/srv/gitlab/a", None),
        ] {
            assert_eq!(CiSystem::of_remote(remote), expected, "{remote}");
        }
    }

    #[test]
    fn files_and_the_remote_say_what_a_project_uses() {
        let rig = Rig::new();
        let mut expected = CiSystem::Github;
        // Each one counts more than those before.
        for (path, text, system) in [
            ("bitbucket-pipelines.yml", "", CiSystem::Bitbucket),
            (".gitlab-ci.yml", "", CiSystem::Gitlab),
            (".gitea/workflows/a.yml", "", CiSystem::Gitea),
            (".forgejo/workflows/a.yml", "", CiSystem::Forgejo),
            (
                ".git/config",
                "[remote \"up\"]\nurl = https://gitlab.com/a\n",
                CiSystem::Forgejo,
            ),
            (
                ".git/config",
                "url = x\n[remote \"origin\"]\n\tfetch = +a\n\turl = https://gitlab.com/a\n",
                CiSystem::Gitlab,
            ),
            (".azure-pipelines/a.yml", "", CiSystem::Azure),
            (".buildkite/a.yml", "", CiSystem::Buildkite),
        ] {
            assert_eq!(CiSystem::detect(&rig.repository), expected);
            rig.write(path, text);
            expected = system;
        }
        assert_eq!(CiSystem::detect(&rig.repository), expected);
        assert_eq!(CiSystem::ALL.map(CiSystem::name).len(), 7);
    }
}
