//! What happens when an account is opened.

use kinhin_domain::{CategorizedError as _, ErrorCategory, Forge as _, ForgeExitSemantics, ForgeId, ForgeRegistration};
use kinhin_forges::bitbucket::BitbucketForge;

use crate::support::{Rig, Route, requests, routes};
use crate::{Connected, REPOSITORY, WORKSPACE, settings};

// BitbucketForgeTests.testIdentityAndBehavior
#[tokio::test]
async fn a_forge_says_what_it_is() {
    let whole = Connected::new("acme", &[]).await.forge;
    assert_eq!(whole.id(), ForgeId::Bitbucket);
    assert_eq!(whole.name(), "bitbucket");
    assert_eq!(whole.account().as_str(), "bb");
    assert_eq!(whole.labels(), ["kinhin"]);
    assert_eq!(whole.registration(), ForgeRegistration::PerRunner);
    assert_eq!(whole.exit_semantics(), ForgeExitSemantics::IdleGrace);
    assert_eq!(whole.registration_url(), "https://api.bitbucket.org");
    assert!(whole.attributes_by_repo());
    assert!(whole.covers_many_repositories());
    let one = Connected::new("acme/api", &[]).await.forge;
    assert_eq!(one.scope(), "acme/api");
    assert!(!one.attributes_by_repo());
    assert!(!one.covers_many_repositories());
    assert!(one.rate_limit().is_none());
    let error = one.mint_registration_token().await.unwrap_err().to_string();
    assert!(
        error.contains("Bitbucket has no shared registration token; runners are created per instance"),
        "{error}"
    );
}

// BitbucketClientTests.testVerifyScopeAcceptsAWorkspaceAndRejectsAMissingOne
#[tokio::test]
async fn a_scope_that_the_token_does_not_see_is_named() {
    const EMPTY: &[Route] = &[];
    const ONLY_REPOSITORY: &[Route] = &[REPOSITORY];
    const REFUSED: &[Route] = &[("GET /2.0/repositories/acme/api", 403, "no")];
    const ODD: &[Route] = &[("GET /2.0/workspaces/acme", 200, "[]")];
    for (scope, table, asked, message) in [
        (
            "acme",
            EMPTY,
            1,
            "no Bitbucket workspace or repository 'workspace acme': check the slugs and that the token can see them",
        ),
        (
            "acme/api",
            EMPTY,
            1,
            "no Bitbucket workspace or repository 'repository acme/api': check the slugs and that the token can see \
             them",
        ),
        (
            "acme/api",
            ONLY_REPOSITORY,
            2,
            "Bitbucket returned 404 for /2.0/workspaces/acme",
        ),
        ("acme/api", REFUSED, 1, "Bitbucket forbidden (403): no"),
        ("acme", ODD, 1, "workspace"),
    ] {
        let server = routes(table).await;
        let client = Rig::new().client(scope, &server.uri());
        let error = BitbucketForge::connect(client, settings(&[], &[])).await.err().unwrap();
        assert!(error.to_string().contains(message), "{error}");
        assert_eq!(error.category() == ErrorCategory::Auth, message != "workspace");
        assert_eq!(requests(&server).await.len(), asked);
    }
    let server = routes(&[WORKSPACE, REPOSITORY]).await;
    let client = Rig::new().client("acme/api", &server.uri());
    BitbucketForge::connect(client, settings(&[], &[])).await.unwrap();
}
