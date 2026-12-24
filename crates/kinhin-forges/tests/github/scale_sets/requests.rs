//! The scale set, its runners, and the tokens.

use kinhin_domain::{
    Forge as _, ForgeId, JobCorrelation, ListenerForge as _, PipelineJob, PipelineStepState, RuntimeId, Secret,
};
use serde_json::json;

use super::{Fake, LONG, SETS, admin_token, session, target};
use crate::TOKEN;
use crate::support::owned;

const REGISTER: &str = "POST /api/v3/actions/runner-registration";
const GROUPS: &str = "GET /_services/x/_apis/runtime/runnergroups/";

impl Fake {
    async fn config(&self) -> Result<Option<Secret<String>>, kinhin_domain::ForgeError> {
        self.forge
            .jit()
            .unwrap()
            .jit_runner_config("kinhin-1", &owned(&["Linux", "other"]))
            .await
    }

    async fn failure(&self) -> String {
        let error = self.config().await.unwrap_err();
        Self::assert_no_token_in(&[error.to_string(), format!("{error:?}")]);
        error.to_string()
    }
}

// GitHubScaleSetClientTests
#[tokio::test]
async fn a_runner_gets_its_config() {
    let fake = Fake::new().await;
    assert_eq!(fake.config().await.unwrap().unwrap().expose(), "Sml0");
    let api = "api-version=6.0-preview";
    assert_eq!(
        fake.script().log.clone(),
        [
            format!("POST /api/v3/repos/acme/web/actions/runners/registration-token [Bearer {TOKEN}]"),
            format!(
                r#"{REGISTER} [RemoteAuth REGISTRATION] {{"runner_event":"register","url":"{}/acme/web"}}"#,
                fake.uri
            ),
            format!("{GROUPS}?groupName=default&{api} [Bearer admin1]"),
            format!("GET {SETS}?runnerGroupId=1&name=kinhin&{api} [Bearer admin1]"),
            format!(
                r#"POST {SETS}/5/generatejitconfig?{api} [Bearer admin1] {{"name":"kinhin-1","workFolder":"_work"}}"#
            ),
        ]
    );
    fake.config().await.unwrap();
    assert_eq!(fake.script().log.len(), 6, "the token and the number are kept");
    assert!(fake.rig.log()[0].ends_with("scale set 'kinhin' (id 5) ready — use `runs-on: kinhin`"));
    Fake::assert_no_token_in(&fake.rig.log());
    assert!(fake.rig.services.redactor.finds_known("x Sml0") || !fake.rig.services.redactor.finds_known("x"));
}

// ScaleSetTargetsTests, the runner's labels
#[tokio::test]
async fn a_runner_joins_the_scale_set_of_its_labels() {
    let targets = [
        target("kinhin", RuntimeId::Docker, &["linux"]),
        target("kinhin-host", RuntimeId::Host, &["linux", "kinhin-host"]),
    ];
    let fake = Fake::with(&targets, LONG).await;
    let jit = fake.forge.jit().unwrap();
    jit.jit_runner_config("r", &owned(&["kinhin-host", "linux"]))
        .await
        .unwrap()
        .unwrap();
    assert_eq!(fake.seen("name=kinhin-host&").len(), 1);
    assert!(jit.jit_runner_config("r", &owned(&["macos"])).await.unwrap().is_none());
}

// GitHubScaleSetClientTests, the new scale set
#[tokio::test]
async fn a_scale_set_is_made_or_labelled() {
    let list = format!("GET {SETS}?");
    let fake = Fake::new().await;
    fake.once(&list, 200, r#"{"count":0,"value":[]}"#);
    fake.once(&format!("POST {SETS}?"), 200, r#"{"id":8,"name":"kinhin"}"#);
    fake.once(&format!("POST {SETS}/8/"), 200, r#"{"encodedJITConfig":"x"}"#);
    fake.config().await.unwrap();
    let made = fake.seen(&format!("POST {SETS}?"));
    assert!(made[0].ends_with(r#"{"labels":[{"name":"kinhin","type":"System"}],"name":"kinhin","runnerGroupId":1}"#));

    for (answer, is_confirmed) in [(r#"{"id":5,"labels":["Kinhin"]}"#, true), (r#"{"id":5}"#, false)] {
        let fake = Fake::new().await;
        fake.once(
            &list,
            200,
            r#"{"count":1,"value":[{"id":5,"name":"kinhin","labels":["old"]}]}"#,
        );
        fake.once("PATCH", 200, answer);
        fake.config().await.unwrap();
        assert!(fake.seen("PATCH")[0].ends_with(r#"{"labels":[{"name":"kinhin","type":"System"}]}"#));
        let warned = fake.logged("did not confirm the label 'kinhin'");
        assert_eq!(warned, !is_confirmed, "{answer}");
    }

    let fake = Fake::new().await;
    fake.once(&list, 200, r#"{"count":2,"value":[{"id":5},{"id":6}]}"#);
    assert!(
        fake.failure()
            .await
            .ends_with("scale-set lookup for 'kinhin' returned 2 results")
    );

    let new = format!("POST {SETS}?");
    for (listed, request, status, problem) in [
        (r#"{"value":[]}"#, &*new, 400, "GitHub HTTP 400: no"),
        (
            r#"{"value":[]}"#,
            &*new,
            200,
            "Could not decode GitHub response: new scale set",
        ),
        (r#"{"value":[{"id":5}]}"#, "PATCH", 400, "GitHub HTTP 400: no"),
    ] {
        let fake = Fake::new().await;
        fake.once(&list, 200, listed);
        fake.once(request, status, "no");
        assert!(fake.failure().await.contains(problem), "{problem}");
    }
}

// GitHubScaleSetClientTests, the runner group
#[tokio::test]
async fn a_runner_group_is_found_by_its_name() {
    let fake = Fake::new().await;
    fake.once(GROUPS, 200, r#"{"count":0,"value":[]}"#);
    fake.once(
        GROUPS,
        200,
        r#"{"value":[{"id":3,"name":"Default"},{"id":4,"name":"default"}]}"#,
    );
    fake.config().await.unwrap();
    assert_eq!(fake.seen("runnerGroupId=4").len(), 1);

    let fake = Fake::new().await;
    for _ in 0..2 {
        fake.once(GROUPS, 200, r#"{"value":[{"id":3,"name":"other"}]}"#);
    }
    assert_eq!(
        fake.failure().await,
        "scale-set id unavailable: scale-set message service failed: runner group 'default' was not found; create it in \
         GitHub before attaching"
    );
}

#[tokio::test]
async fn a_scale_set_that_was_deleted_is_made_again() {
    let fake = Fake::new().await;
    fake.once(&format!("POST {SETS}/5/generatejitconfig"), 404, "");
    let text = "scale-set JIT config generation failed: GitHub returned 404 for ";
    assert!(fake.failure().await.starts_with(text));
    fake.config().await.unwrap();
    assert_eq!(fake.seen("runnerGroupId=1").len(), 2);
}

// GitHubScaleSetClientTests.testJitConfigConflictKeepsMessage
#[tokio::test]
async fn a_name_that_is_taken_is_no_session_conflict() {
    let fake = Fake::new().await;
    fake.once(
        &format!("POST {SETS}/5/generatejitconfig"),
        409,
        r#"{"typeName":"AgentExistsException"}"#,
    );
    let failure = fake.failure().await;
    assert!(
        failure.contains("GitHub HTTP 409") && failure.contains("AgentExistsException"),
        "{failure}"
    );
}

#[tokio::test]
async fn a_new_registration_token_may_take_a_moment() {
    let fake = Fake::new().await;
    fake.once(REGISTER, 401, "");
    fake.once(REGISTER, 403, "");
    fake.config().await.unwrap();
    assert_eq!(fake.seen(REGISTER).len(), 3);

    let fake = Fake::new().await;
    for _ in 0..4 {
        fake.once(REGISTER, 401, "");
    }
    assert!(
        fake.failure()
            .await
            .contains("admin token unavailable: GitHub rejected the token (401)")
    );
    assert_eq!(fake.seen(REGISTER).len(), 4);
}

#[tokio::test]
async fn an_answer_that_cannot_be_used_gives_no_config() {
    let config = format!("POST {SETS}/5/generatejitconfig");
    let token = "POST /api/v3/repos/acme/web/actions/runners/registration-token";
    let broken = r#"{"token":"line\nbreak"}"#;
    for (answers, problem) in [
        (
            &[(&*config, 200, "{}")][..],
            "Could not decode GitHub response: generatejitconfig",
        ),
        (&[(token, 201, broken)], "rejected the token (401)"),
        (
            &[(REGISTER, 200, "{}")],
            "Could not decode GitHub response: runner-registration",
        ),
    ] {
        let fake = Fake::new().await;
        for (start, status, body) in answers {
            fake.once(start, *status, body);
        }
        let failure = fake.failure().await;
        assert!(failure.contains(problem), "{failure}");
    }
}

// FleetEngineScaleSetTests, the admin token
#[tokio::test]
async fn an_admin_token_is_replaced_before_it_ends_or_when_it_is_refused() {
    let fake = Fake::new().await;
    fake.config().await.unwrap();
    fake.rig.clock.advance(std::time::Duration::from_secs(3_539));
    fake.config().await.unwrap();
    assert_eq!(fake.seen(REGISTER).len(), 1);
    fake.rig.clock.advance(std::time::Duration::from_secs(1));
    fake.config().await.unwrap();
    assert_eq!(fake.seen(REGISTER).len(), 2);

    let config = format!("POST {SETS}/5/generatejitconfig");
    fake.once(&config, 401, "");
    fake.once(REGISTER, 400, "no");
    assert!(
        fake.failure()
            .await
            .contains("admin token unavailable: GitHub HTTP 400: no")
    );
    fake.config().await.unwrap();
    fake.once(&config, 401, "");
    fake.config().await.unwrap();
    assert_eq!(fake.seen(REGISTER).len(), 5);
    assert!(
        fake.seen("generatejitconfig")
            .last()
            .unwrap()
            .contains("[Bearer admin4]")
    );
}

// GitHubScaleSetHostileTests
#[tokio::test]
async fn a_token_goes_only_where_it_belongs() {
    let token = admin_token(1, 3_600);
    for (url, is_good) in [
        ("https://evil.example/x", true),
        ("https://user@evil.example/x", false),
        ("http://evil.example/x", false),
        ("https://10.0.0.1/x", false),
        ("nonsense", false),
    ] {
        let fake = Fake::new().await;
        fake.once(REGISTER, 200, &json!({ "url": url, "token": token }).to_string());
        let failure = fake.failure().await;
        // Of an Enterprise Server's answer only the path counts, and this one has nothing there.
        let expected = if is_good {
            "404 for /x/_apis/runtime/runnergroups/"
        } else {
            "is not one of GitHub's"
        };
        assert!(failure.contains(expected), "{url}: {failure}");
    }

    let fake = Fake::new().await;
    fake.once(
        REGISTER,
        200,
        &json!({ "url": fake.uri, "token": "line\nbreak" }).to_string(),
    );
    assert!(fake.failure().await.contains("rejected the token (401)"));

    for (id, queue, problem) in [
        (
            "s1",
            "https://evil.example/queue",
            "message queue URL is not a GitHub Actions endpoint",
        ),
        ("../x", "", "invalid session id"),
    ] {
        let fake = Fake::new().await;
        let mut answer = session(&fake.uri, id, "queue1", None);
        if !queue.is_empty() {
            answer["messageQueueUrl"] = queue.into();
        }
        fake.once(&format!("POST {SETS}/5/sessions"), 200, &answer.to_string());
        fake.forge.start_listeners().await;
        fake.until_seen("GET /queue").await;
        assert!(fake.logged(problem), "{problem}");
        fake.forge.stop_listeners().await;
    }
}

#[tokio::test]
async fn a_session_without_statistics_has_them_read() {
    let fake = Fake::new().await;
    fake.script().assigned = 1;
    let answer = session(&fake.uri, "s1", "queue1", None).to_string();
    fake.once(&format!("POST {SETS}/5/sessions"), 200, &answer);
    fake.forge.start_listeners().await;
    assert_eq!(fake.jobs().await.len(), 1);
    fake.forge.stop_listeners().await;
}

// GitHubScaleSetForgeTests, what goes to the REST API and what is not supported
#[tokio::test]
async fn the_rest_is_what_every_github_account_does() {
    let fake = Fake::new().await;
    let forge = &fake.forge;
    let api = "GET /api/v3/repos/acme/web/actions";
    let runners = r#"{"total_count":1,"runners":[{"id":9,"name":"kinhin-1","busy":true,"status":"online"}]}"#;
    fake.once(&format!("{api}/runners"), 200, runners);
    fake.once(&format!("{api}/runners"), 200, runners);
    assert_eq!(forge.fresh_runners().await.unwrap(), forge.runners().await.unwrap());
    forge.delete_runner("9").await.unwrap();
    let web = format!("{}/acme/web", fake.uri);
    assert_eq!(
        (forge.id(), forge.name(), forge.registration_url()),
        (ForgeId::GitHub, "github".to_owned(), web)
    );
    assert_eq!(
        (forge.account().as_str(), forge.credentials().scope.as_str()),
        ("work", "acme/web")
    );
    assert_eq!(forge.labels(), owned(&["self-hosted", "macOS"]));
    assert_eq!(forge.exit_semantics(), kinhin_domain::ForgeExitSemantics::Deregisters);
    assert!(forge.rate_limit().is_none() && forge.history().is_some() && forge.listener().is_some());
    for _ in 0..8 {
        fake.once(&format!("{api}/runs"), 200, r#"{"total_count":0,"workflow_runs":[]}"#);
    }
    assert_eq!(forge.running_jobs().await.unwrap(), []);
    assert_eq!(forge.pipeline_detail("kinhin-1", None).await.unwrap(), None);
    assert_eq!(forge.job_outcome(&JobCorrelation::default()).await.unwrap(), None);
    assert_eq!(forge.project_file("acme/web", None).await.unwrap(), None);
    let job = PipelineJob::new("1", "build", PipelineStepState::Pending);
    assert_eq!(forge.pipeline_log(&job, None).await.unwrap(), None);

    let actions = forge.queue_actions().unwrap();
    let suffix = "is not supported for scale-set accounts: jobs are delivered by GitHub, not read from a queue";
    for (result, what) in [
        (forge.mint_registration_token().await.map(drop), "A registration token"),
        (actions.requeue_queued_jobs().await, "Requeueing queued jobs"),
        (actions.skip_queued_jobs().await, "Skipping queued jobs"),
    ] {
        assert_eq!(result.unwrap_err().to_string(), format!("{what} {suffix}"));
    }
}
