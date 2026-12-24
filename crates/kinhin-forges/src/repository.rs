//! The repositories a token can see.

/// A repository in the list a user picks from.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RepoRef {
    /// `owner/name`.
    pub full_name: String,
    /// Whether it is private.
    pub is_private: bool,
    /// Whether it can run jobs; `None` when the server does not say.
    pub has_actions_enabled: Option<bool>,
}

impl RepoRef {
    /// Puts the repositories that can run jobs first, each group by name without regard to case.
    pub(crate) fn sort(repositories: &mut [Self]) {
        repositories.sort_by_cached_key(|repository| {
            let has_actions = repository.has_actions_enabled.unwrap_or(true);
            (!has_actions, repository.full_name.to_lowercase())
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // GiteaClientTests.testListRepositoriesReadsWrappedResponse, the order.
    #[test]
    fn repositories_that_can_run_jobs_come_first() {
        let named = |full_name: &str, has_actions_enabled| RepoRef {
            full_name: full_name.to_owned(),
            is_private: false,
            has_actions_enabled,
        };
        let mut repositories = [
            named("acme/a", Some(false)),
            named("acme/c", Some(true)),
            named("acme/B", None),
        ];
        RepoRef::sort(&mut repositories);
        assert_eq!(repositories.map(|one| one.full_name), ["acme/B", "acme/c", "acme/a"]);
    }
}
