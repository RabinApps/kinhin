//! Which forge.

use crate::ForgeError;

raw_enum! {
    /// Which platform a VM or credential set belongs to. The order is the one forges are offered in.
    pub enum ForgeId {
        /// GitHub.
        GitHub = "github",
        /// gitlab.com or a self-managed GitLab.
        GitLab = "gitlab",
        /// Gitea.
        Gitea = "gitea",
        /// Forgejo, wire-compatible with Gitea.
        Forgejo = "forgejo",
        /// buildkite.com; the scope is `org/cluster`.
        Buildkite = "buildkite",
        /// Azure Pipelines; the instance is the organization URL and the scope an agent pool.
        AzureDevOps = "azuredevops",
        /// Bitbucket Cloud; the scope is a workspace, or `workspace/repo` to serve one repository.
        Bitbucket = "bitbucket",
        /// Kinhin Relay: this machine as one of a Relay server's, which sends it GitHub Actions jobs. The instance is the
        /// server and the scope the machine's id there.
        KinhinRelay = "kinhin-relay",
    }
}

impl ForgeId {
    /// The product name for UI and messages.
    #[must_use]
    pub const fn display_name(self) -> &'static str {
        match self {
            Self::GitHub => "GitHub",
            Self::GitLab => "GitLab",
            Self::Gitea => "Gitea",
            Self::Forgejo => "Forgejo",
            Self::Buildkite => "Buildkite",
            Self::AzureDevOps => "Azure DevOps",
            Self::Bitbucket => "Bitbucket",
            Self::KinhinRelay => "Kinhin Relay",
        }
    }

    /// Whether `scope` names one repository on a forge whose runners register per repository (orgs, groups, clusters and
    /// pools cover many).
    #[must_use]
    pub fn is_single_repository_scope(self, scope: &str) -> bool {
        match self {
            Self::GitHub | Self::Gitea | Self::Forgejo | Self::Bitbucket => scope.split('/').count() == 2,
            // GitLab paths nest, so a deep one may also be a group: the forge asks the server.
            Self::GitLab => scope.split('/').filter(|part| !part.is_empty()).count() >= 2,
            // A machine gets the jobs of every repository that its workspaces send it.
            Self::Buildkite | Self::AzureDevOps | Self::KinhinRelay => false,
        }
    }

    /// Whether kinhin keeps the runner processes of a shared guest apart. Every forge gives each runner its own OS user,
    /// but Bitbucket's OAuth secret is a process argument its siblings can read.
    #[must_use]
    pub const fn has_per_runner_users(self) -> bool {
        !matches!(self, Self::Bitbucket)
    }

    /// The API id of a runner on a forge that numbers them (GitHub, the Gitea family, GitLab).
    ///
    /// # Errors
    /// [`ForgeError::InvalidRunnerId`] when `id` is not a number.
    pub fn numeric_runner_id(self, id: &str) -> Result<i64, ForgeError> {
        id.parse().map_err(|_| ForgeError::InvalidRunnerId {
            forge: self,
            id: id.to_owned(),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_forge_has_its_product_name() {
        let names: Vec<_> = ForgeId::ALL.iter().map(|forge| forge.display_name()).collect();
        assert_eq!(
            names,
            [
                "GitHub",
                "GitLab",
                "Gitea",
                "Forgejo",
                "Buildkite",
                "Azure DevOps",
                "Bitbucket",
                "Kinhin Relay"
            ]
        );
    }

    #[test]
    fn the_scopes_grammar_says_whether_it_is_one_repository() {
        let single = |scope: &str| {
            ForgeId::ALL
                .iter()
                .copied()
                .filter(|forge| forge.is_single_repository_scope(scope))
                .collect::<Vec<_>>()
        };
        let all_paths = [
            ForgeId::GitHub,
            ForgeId::GitLab,
            ForgeId::Gitea,
            ForgeId::Forgejo,
            ForgeId::Bitbucket,
        ];
        assert_eq!(single("acme"), []);
        assert_eq!(single("acme/web"), all_paths);
        assert_eq!(single("acme/mobile/web"), [ForgeId::GitLab]);
        assert_eq!(
            single("acme/"),
            [ForgeId::GitHub, ForgeId::Gitea, ForgeId::Forgejo, ForgeId::Bitbucket]
        );
    }

    // IsolationPolicyTests.testOnlyBitbucketDoesNotKeepRunnersApart
    #[test]
    fn only_bitbucket_does_not_keep_runners_apart() {
        let shared: Vec<_> = ForgeId::ALL
            .iter()
            .filter(|forge| !forge.has_per_runner_users())
            .collect();
        assert_eq!(shared, [&ForgeId::Bitbucket]);
    }

    // ForgeTests.testNumericForgeDeletesRunnersByStringID, the id check.
    #[test]
    fn a_runner_id_that_is_not_a_number_is_refused() {
        assert_eq!(ForgeId::GitHub.numeric_runner_id("42").unwrap(), 42);
        for bad in ["not-a-number", "", "1/2", " 1"] {
            let error = ForgeId::GitHub.numeric_runner_id(bad).unwrap_err();
            assert_eq!(error.to_string(), format!("'{bad}' is not a GitHub runner id"));
        }
    }
}
