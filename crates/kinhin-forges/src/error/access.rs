//! What an error says about the token, for a client that helps the user with it.

use kinhin_domain::AccessProblem;

use super::Error;

/// `None` when the error is about something else, such as an address that is none.
pub(super) fn problem(error: &Error) -> Option<AccessProblem> {
    match error {
        Error::Network { .. } => Some(AccessProblem::Unreachable),
        Error::Unauthorized { .. } => Some(AccessProblem::TokenRefused),
        Error::Forbidden { .. }
        | Error::InsufficientGitLabScopes(_)
        | Error::InsufficientBuildkiteScopes(_)
        | Error::UnmanageableAzurePool(_) => Some(AccessProblem::MissingPermission),
        Error::NotFound { .. }
        | Error::UnknownBuildkiteCluster { .. }
        | Error::UnknownBitbucketScope(_)
        | Error::UnknownAzurePool(_) => Some(AccessProblem::NotFound),
        Error::RateLimited { .. } | Error::Http { status: 429, .. } => Some(AccessProblem::RateLimited),
        Error::Http { status: 500.., .. } => Some(AccessProblem::ServerError),
        Error::Unverified { source, .. } => problem(source),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::{CategorizedError, ForgeId, RedactedText, Timestamp};
    use kinhin_testkit::control::Unmasked;
    use reqwest::Client;

    use super::*;

    #[test]
    fn a_client_can_tell_the_problems_with_a_token_apart() {
        let forge = ForgeId::Gitea;
        let text = || RedactedText::new("why", &Unmasked);
        let http = |status| Error::Http {
            forge,
            status,
            body: text(),
        };
        let name = || "acme".to_owned();
        let reset_at = Timestamp::from_unix_seconds(0.0).unwrap();
        let verified = Error::Unverified {
            message: text(),
            source: Box::new(Error::Forbidden { forge, why: text() }),
        };
        let unsendable = Client::new().get("no address").build().unwrap_err();
        let silent = Error::network(forge, unsendable, &Unmasked);
        let (denied, missing) = (AccessProblem::MissingPermission, AccessProblem::NotFound);
        for (error, expected) in [
            (silent, Some(AccessProblem::Unreachable)),
            (Error::Unauthorized { forge }, Some(AccessProblem::TokenRefused)),
            (verified, Some(denied)),
            (Error::InsufficientGitLabScopes(vec!["read_api"]), Some(denied)),
            (Error::InsufficientBuildkiteScopes(vec!["read_agents"]), Some(denied)),
            (Error::UnmanageableAzurePool(name()), Some(denied)),
            (Error::NotFound { forge, what: name() }, Some(missing)),
            (Error::UnknownBitbucketScope(name()), Some(missing)),
            (Error::UnknownAzurePool(name()), Some(missing)),
            (Error::RateLimited { forge, reset_at }, Some(AccessProblem::RateLimited)),
            (http(429), Some(AccessProblem::RateLimited)),
            (http(503), Some(AccessProblem::ServerError)),
            (http(400), None),
            (Error::InvalidGitHubScope(name()), None),
        ] {
            assert_eq!(error.access_problem(), expected, "{error}");
        }
    }
}
