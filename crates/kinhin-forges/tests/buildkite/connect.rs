//! What an account is refused for before it is used, and the token for its agents.

use kinhin_domain::{Forge as _, ForgeExitSemantics, ForgeId, ForgeRegistration, Redactor as _};
use kinhin_forges::Error;
use kinhin_forges::buildkite::BuildkiteForge;

use crate::support::{Rig, Route, requests, route, server};
use crate::{ACCOUNT, Connected, TOKEN, settings};

const CLUSTERS: &str = "GET /v2/organizations/acme/clusters";
const QUEUES: &str = "GET /v2/organizations/acme/clusters/c-1/queues";
const TOKENS: &str = "GET /v2/organizations/acme/clusters/c-1/tokens";
const NEW_TOKEN: &str = "POST /v2/organizations/acme/clusters/c-1/tokens";

/// Connects to a server that answers as [`ACCOUNT`] does, but for the routes in `other`.
async fn connect_with(
    rig: &Rig,
    scope: &str,
    labels: &[&str],
    other: &'static [Route],
) -> (Result<BuildkiteForge, Error>, Vec<String>) {
    let server = server(move |request| {
        let own = route(other, request);
        if own.0 == 404 { route(ACCOUNT, request) } else { own }
    })
    .await;
    let connected = BuildkiteForge::connect(rig.client(scope, &server.uri()), settings(labels)).await;
    (connected, requests(&server).await)
}

// BuildkiteForgeTests.testMakeRevokesOnlyTokensOfDeadProcessesOfThisAccountOnThisHost, the forge
#[tokio::test]
async fn an_account_is_connected_with_a_token_of_its_own() {
    let connected = Connected::new(&["queue=kinhin"], &[]).await;
    let forge = &connected.forge;
    assert_eq!(
        (forge.id(), forge.name(), forge.account().as_str()),
        (ForgeId::Buildkite, "buildkite".to_owned(), "ci")
    );
    assert_eq!(forge.credentials().token.expose(), TOKEN);
    assert_eq!(forge.scope(), "acme/Mac Fleet");
    assert_eq!(forge.labels(), ["queue=kinhin"]);
    assert_eq!(forge.registration(), ForgeRegistration::SharedLongLived);
    assert_eq!(forge.exit_semantics(), ForgeExitSemantics::Deregisters);
    assert!(forge.attributes_by_repo() && forge.covers_many_repositories());
    assert_eq!(forge.registration_url(), "https://agent.buildkite.com/v3");
    let token = forge.mint_registration_token().await.unwrap();
    assert_eq!(token.expose(), "bkct_0123456789abcdef");
    // A log that quotes it is safe.
    let masked = connected.rig.services.redactor.redact(token.expose());
    assert!(!masked.contains("0123456789"), "{masked}");
    assert!(connected.requests().await.is_empty(), "the token is made once");

    let received = connected.server.received_requests().await.unwrap();
    let body: serde_json::Value = received.last().unwrap().body_json().unwrap();
    assert_eq!(body, serde_json::json!({"description": "kinhin: ci @ mac-1/300"}));
    assert_eq!(BuildkiteForge::default_labels(), ["queue=kinhin"]);
}

// BuildkiteClientTests.testResolvesAClusterByNameOrID
#[tokio::test]
async fn a_cluster_is_found_by_its_id_or_its_name() {
    // Another cluster has the id as its name.
    let clusters: &[Route] = &[(
        CLUSTERS,
        200,
        r#"[{"id":"c-0","name":"c-1"},{"id":"c-1","name":"Mac Fleet"}]"#,
    )];
    for scope in ["acme/c-1", "acme/mac fleet", "acme/ Mac Fleet "] {
        let (connected, asked) = connect_with(&Rig::new(), scope, &["queue=mac"], clusters).await;
        // This cluster has no default queue, so agents without a queue would join `default`.
        connected.unwrap();
        assert_eq!(asked[2], format!("{QUEUES}?per_page=100"));
    }
}

// BuildkiteClientTests.testMissingScopesAreNamed and testUnknownClusterIsNamed;
// BuildkiteForgeTests.testMakeFailsEarlyWhenTheQueueDoesNotExist
#[tokio::test]
async fn an_account_that_would_not_work_is_refused() {
    let scopes: &[Route] = &[(
        "GET /v2/access-token",
        200,
        r#"{"scopes":["read_agents","read_builds"]}"#,
    )];
    let no_default: &[Route] = &[(CLUSTERS, 200, r#"[{"id":"c-1","name":"Mac Fleet"}]"#)];
    let odd_id: &[Route] = &[(CLUSTERS, 200, r#"[{"id":"../c-1","name":"Mac Fleet"}]"#)];
    let no_value: &[Route] = &[(NEW_TOKEN, 201, r#"{"id":"t-9","token":""}"#)];
    let cut_off: &[Route] = &[(NEW_TOKEN, 201, r#"{"id":"t-9","token":"bkct"#)];
    let fleet = "acme/Mac Fleet";
    for (scope, labels, other, refusal) in [
        (
            fleet,
            &["queue=kinhin"][..],
            scopes,
            "the Buildkite token is missing scopes: write_agents, read_clusters, write_clusters. It needs",
        ),
        (
            "acme/nope",
            &[],
            &[][..],
            "no cluster 'nope' in the Buildkite organization 'acme'",
        ),
        ("", &[], &[], "invalid Buildkite scope ''"),
        (
            fleet,
            &["queue=macs"],
            &[],
            "the Buildkite cluster 'Mac Fleet' has no queue 'macs' (it has: kinhin, mac)",
        ),
        (fleet, &["os=linux"], no_default, "has no queue 'default'"),
        (fleet, &[], odd_id, "the cluster id is not a plain identifier"),
        (fleet, &[], cut_off, "agent token: JSON that is cut off"),
        (fleet, &[], no_value, "agent token: the response carried no token value"),
    ] {
        let (refused, _) = connect_with(&Rig::new(), scope, labels, other).await;
        let error = refused.err().unwrap().to_string();
        assert!(error.contains(refusal), "{error}");
    }
}

// BuildkiteForgeTests.testMakeRevokesOnlyTokensOfDeadProcessesOfThisAccountOnThisHost, the tokens
#[tokio::test]
async fn what_dead_processes_left_behind_is_revoked() {
    let tokens: &[Route] = &[
        (
            TOKENS,
            200,
            r#"[{"id":"dead","description":"kinhin: ci @ mac-1/100"},
                {"id":"stays","description":"kinhin: ci @ mac-1/101"},
                {"id":"../odd","description":"kinhin: ci @ mac-1/102"},
                {"id":"live","description":"kinhin: ci @ mac-1/200"},
                {"id":"theirs","description":null}]"#,
        ),
        ("DELETE /v2/organizations/acme/clusters/c-1/tokens/dead", 204, ""),
        ("DELETE /v2/organizations/acme/clusters/c-1/tokens/stays", 403, "no"),
    ];
    let rig = Rig::new();
    let (connected, asked) = connect_with(&rig, "acme/Mac Fleet", &[], tokens).await;
    connected.unwrap();
    let deleted: Vec<_> = asked.iter().filter(|request| request.starts_with("DELETE")).collect();
    assert_eq!(
        deleted,
        ["dead", "stays"]
            .map(|id| format!("DELETE /v2/organizations/acme/clusters/c-1/tokens/{id}"))
            .iter()
            .collect::<Vec<_>>()
    );
    let log = rig.log();
    let start = "warn buildkite: revoking the agent token left by process";
    assert!(
        log[0].starts_with(&format!("{start} 101 failed: Buildkite forbidden")),
        "{log:?}"
    );
    assert!(log[1].starts_with(&format!("{start} 102 failed: ")), "{log:?}");
}
