//! How a request is made, and what an answer that is none means.

use kinhin_domain::{CategorizedError as _, ErrorCategory, Secret};
use kinhin_forges::azure_devops::{AzureDevOpsClient, AzureDevOpsCredentials};
use kinhin_forges::{Error, ForgeHttp};
use wiremock::matchers::any;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::support::{Rig, assert_masked, requests, routes};
use crate::{POOL, POOLS, TOKEN};

// AzureDevOpsClientTests.testSendsThePATAsBasicAuth and testURLsKeepTheCollectionPathAndPinTheAPIVersion
#[tokio::test]
async fn a_request_has_the_token_and_the_version() {
    let server = routes(&[POOL]).await;
    let client = Rig::new().client("", &server.uri());
    let pools = client.list_scopes().await.unwrap();
    assert_eq!(pools.len(), 1);
    assert_eq!(
        (
            pools[0].full_name.as_str(),
            pools[0].is_private,
            pools[0].has_actions_enabled
        ),
        ("Mac Fleet", false, None)
    );
    let received = server.received_requests().await.unwrap();
    // `:` and the token: Azure takes any user name.
    assert_eq!(
        received[0].headers["authorization"],
        "Basic OnBhdDAxMjM0NTY3ODlhYmNkZWY="
    );
    assert_eq!(
        requests(&server).await,
        [format!("{POOLS}?actionFilter=manage&api-version=7.0")]
    );
}

// AzureDevOpsClientTests.testASignInPageMeansTheTokenWasRejected and
// testARedirectToTheSignInHostMeansTheTokenWasRejected
#[tokio::test]
async fn a_sign_in_page_means_that_the_token_was_refused() {
    let page = "<html>Sign in</html>";
    let redirect = |status| {
        let to = "https://app.vssps.visualstudio.com/_signin?realm=dev.azure.com";
        ResponseTemplate::new(status).insert_header("location", to)
    };
    for answer in [
        ResponseTemplate::new(203).set_body_raw(page, "application/json"),
        ResponseTemplate::new(200).set_body_raw(page, "text/html; charset=utf-8"),
        redirect(301),
        redirect(302),
        redirect(303),
        redirect(307),
        redirect(308),
        ResponseTemplate::new(401),
    ] {
        let server = MockServer::start().await;
        Mock::given(any()).respond_with(answer).mount(&server).await;
        let rig = Rig::new();
        let error = rig.client("", &server.uri()).list_scopes().await.unwrap_err();
        assert!(matches!(error, Error::Unauthorized { .. }), "{error}");
        assert_eq!(error.category(), ErrorCategory::Auth);
        assert!(rig.pauses().is_empty(), "it is not tried again");
        assert_eq!(requests(&server).await.len(), 1);
    }
}

// ForgeTransportTests, the hint of Azure DevOps; AzureDevOpsClientTests.testTransienceAndCategory
#[tokio::test]
async fn a_refusal_says_what_the_token_needs() {
    let server = routes(&[(POOLS, 403, r#"{"message":"no pat0123456789abcdef"}"#)]).await;
    let error = Rig::new().client("", &server.uri()).list_scopes().await.unwrap_err();
    let text = error.to_string();
    assert!(text.starts_with("Azure DevOps forbidden (403): "), "{text}");
    assert!(
        text.ends_with("The token needs the Agent Pools (Read & manage) scope"),
        "{text}"
    );
    assert_masked(&error);
}

#[test]
fn a_token_that_no_header_can_hold_is_refused() {
    let rig = Rig::new();
    let token = Secret::new(format!("{TOKEN}\n"));
    let instance = "https://dev.azure.com/acme";
    let credentials = AzureDevOpsCredentials::new(token, "p", instance, false, &*rig.services.redactor).unwrap();
    let http = ForgeHttp::new(rig.services.clone()).unwrap();
    let error = AzureDevOpsClient::new(http, credentials).err().unwrap();
    assert!(matches!(error, Error::Unauthorized { .. }));
}
