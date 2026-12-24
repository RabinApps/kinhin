//! How an account finds its pool, and what is said about one in which no job would ever wait.

use std::sync::Arc;

use kinhin_domain::{CategorizedError as _, ErrorCategory, Forge as _, ForgeExitSemantics, ForgeId, ForgeRegistration};
use kinhin_forges::azure_devops::{AzureDevOpsForge, PoolAdvice};

use crate::support::{Rig, Route, requests, routes};
use crate::{AGENTS, Connected, NONE, POOL, POOLS, TOKEN, settings};

// AzureDevOpsForgeTests.testMakeResolvesThePoolAndRegistersWithThePAT
#[tokio::test]
async fn an_account_registers_with_its_own_token() {
    let connected = Connected::new(&[]).await;
    let forge = &connected.forge;
    assert_eq!(
        (forge.id(), forge.name(), forge.account().as_str()),
        (ForgeId::AzureDevOps, "azuredevops".to_owned(), "ado")
    );
    assert_eq!(
        (forge.scope(), forge.labels()),
        ("Mac Fleet", vec!["kinhin".to_owned()])
    );
    assert_eq!(forge.registration(), ForgeRegistration::SharedLongLived);
    assert_eq!(forge.exit_semantics(), ForgeExitSemantics::Deregisters);
    assert!(forge.attributes_by_repo() && forge.refuses_to_remove_busy_runners());
    let organization = format!("{}/acme", connected.server.uri());
    assert_eq!(forge.registration_url(), organization, "without the last slash");
    assert_eq!(forge.mint_registration_token().await.unwrap().expose(), TOKEN);
    assert!(forge.history().is_some() && forge.held_jobs().is_some());
    assert!(connected.requests().await.is_empty());
    let start = "GET /acme/_apis/distributedtask/pools";
    assert_eq!(
        requests(&connected.server).await,
        [
            format!("{start}?poolName=Mac%20Fleet&actionFilter=manage&api-version=7.0"),
            format!("{start}/12/agents?includeCapabilities=true&api-version=7.0"),
        ]
    );
}

// Swift leaves the plus as it is, and Azure then looks for a pool with a space there
#[tokio::test]
async fn a_pool_is_asked_for_by_its_whole_name() {
    let server = routes(&[(
        POOLS,
        200,
        r#"{"value":[{"id":3,"name":"C"},{"id":4,"name":"c++ & Go"}]}"#,
    )])
    .await;
    let client = Rig::new().client(" C++ & Go ", &server.uri());
    let connected = AzureDevOpsForge::connect(client, settings(&[], &Arc::default())).await;
    connected.unwrap();
    let asked = requests(&server).await;
    assert_eq!(
        asked[0],
        format!("{POOLS}?poolName=C%2B%2B%20%26%20Go&actionFilter=manage&api-version=7.0")
    );
    assert!(asked[1].contains("/pools/4/agents?"), "{asked:?}");
}

// AzureDevOpsClientTests.testPoolTheTokenCanOnlySeeIsNotManageable and testMissingPoolIsNamed
#[tokio::test]
async fn a_pool_that_cannot_be_used_is_refused() {
    const VISIBLE: &[Route] = &[
        (
            "GET /acme/_apis/distributedtask/pools?poolName=Mac%20Fleet&actionFilter=manage&api-version=7.0",
            200,
            NONE,
        ),
        POOL,
    ];
    for (table, expected) in [
        (VISIBLE, "Read & manage"),
        (&[(POOLS, 200, NONE)], "'Mac Fleet'"),
        (
            &[
                (
                    "GET /acme/_apis/distributedtask/pools?poolName=Mac%20Fleet&actionFilter=manage&api-version=7.0",
                    200,
                    NONE,
                ),
                (POOLS, 403, "no"),
            ],
            "forbidden",
        ),
        (&[(POOLS, 200, "[]")], "agent pools"),
        (&[(POOLS, 401, "")], "Azure DevOps"),
    ] {
        let server = routes(table).await;
        let client = Rig::new().client("Mac Fleet", &server.uri());
        let refused = AzureDevOpsForge::connect(client, settings(&[], &Arc::default())).await;
        let error = refused.err().unwrap();
        assert!(error.to_string().contains(expected), "{error}");
        let is_format = expected == "agent pools";
        assert_eq!(error.category() == ErrorCategory::Auth, !is_format, "{error}");
    }
}

// AzureDevOpsForgeTests.testTheEmptyPoolWarningIsGivenOncePerPool
#[tokio::test]
async fn a_pool_in_which_no_job_would_wait_is_warned_about_once() {
    let server = routes(&[POOL, (AGENTS, 200, NONE)]).await;
    let (rig, advice) = (Rig::new(), Arc::new(PoolAdvice::default()));
    for labels in [&["kinhin"][..], &["kinhin"], &["other"]] {
        let client = rig.client("Mac Fleet", &server.uri());
        AzureDevOpsForge::connect(client, settings(labels, &advice))
            .await
            .unwrap();
    }
    let log = rig.log();
    assert_eq!(log.len(), 2, "one for each set of labels: {log:?}");
    assert!(
        log[0].starts_with("warn ado: pool 'Mac Fleet' has no agents, so Azure"),
        "{log:?}"
    );
}
