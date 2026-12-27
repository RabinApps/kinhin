//! Tokens go in and never come out, and what a forge says to one.

use std::sync::atomic::Ordering;

use kinhin_core::paths::Platform;
use kinhin_daemon::Client;
use kinhin_domain::{AccountName, ForgeId};
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{
    self, CredentialDeleteRequest, CredentialSetReply, CredentialSetRequest, CredentialState, CredentialStatusReply,
    ForgeProbeCode, ForgeProbeReply, ForgeProbeRequest, RpcMethod,
};

use crate::world::{CONFIG, Running, World, ask, read};

const SECRET: &str = "a-new-secret-token";

fn of_account(forge: rpc::ForgeId, name: &str, token: &str) -> CredentialSetRequest {
    CredentialSetRequest {
        forge: Some(forge),
        name: Some(name.to_owned()),
        token: SecretText::new(token.to_owned()),
        webhook: None,
    }
}

async fn set(client: &Client, asked: &CredentialSetRequest) -> Option<String> {
    let answer = client.command_with(RpcMethod::CredentialSet, asked).await.unwrap();
    read::<CredentialSetReply>(answer).problem
}

/// Every stored or missing token as `owner: state`.
async fn states(client: &Client) -> Vec<String> {
    let reply: CredentialStatusReply = ask(client, RpcMethod::CredentialStatus).await;
    let line = |one: rpc::StoredCredential| {
        let forge = one.forge.map(|forge| forge.as_str().to_owned());
        let owner = [forge, one.name, one.webhook];
        let owner: Vec<_> = owner.into_iter().flatten().collect();
        format!("{}: {}", owner.join(" "), one.state.as_str())
    };
    reply.credentials.into_iter().map(line).collect()
}

/// Neither the log on the disk nor the one in memory has the token.
async fn end_without_a_trace(world: &World, daemon: Running) {
    assert!(!daemon.logged(SECRET));
    daemon.end().await.unwrap();
    assert!(!world.log_file().contains(SECRET));
}

/// There is no fleet yet: its config came after the daemon.
#[tokio::test]
async fn a_first_start_that_fails_says_why() {
    let world = World::empty();
    let daemon = world.start().await;
    world.configure("accounts: 5\n");
    let started = daemon.client.command(RpcMethod::Start, None).await;
    let why = started.unwrap_err().to_string();
    assert!(why.contains("accounts"), "{why}");
    world.configure(CONFIG);
    world.refuse("Gitea did not answer");
    let problem = set(&daemon.client, &of_account(rpc::ForgeId::Gitea, "gitea", SECRET)).await;
    let problem = problem.unwrap();
    assert!(problem.contains("Gitea did not answer"), "{problem}");
    assert!(daemon.status().await.start_retry_at.is_some());
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_new_token_is_used_at_once() {
    let world = World::new();
    let daemon = world.start().await;
    let token = format!(" {SECRET}\n");
    assert_eq!(
        set(&daemon.client, &of_account(rpc::ForgeId::Gitea, "gitea", &token)).await,
        None
    );
    let entries = daemon.log.recent(5_000);
    let attached = entries.iter().filter(|entry| entry.message.contains("attached"));
    assert_eq!(attached.count(), 2, "once at the start and once with the new token");
    // This one waits for its account.
    let waiting = of_account(rpc::ForgeId::Forgejo, "gitea", SECRET);
    assert_eq!(set(&daemon.client, &waiting).await, None);

    world.refuse(SECRET);
    let refused = set(&daemon.client, &of_account(rpc::ForgeId::Gitea, "gitea", SECRET)).await;
    let refused = refused.unwrap();
    assert!(!refused.contains(SECRET) && !refused.is_empty(), "{refused}");

    let webhook = CredentialSetRequest {
        forge: None,
        name: None,
        token: SecretText::new(SECRET.to_owned()),
        webhook: Some("ops".to_owned()),
    };
    assert_eq!(set(&daemon.client, &webhook).await, None);
    end_without_a_trace(&world, daemon).await;
}

#[tokio::test]
async fn a_token_that_cannot_be_one_is_not_stored() {
    let world = World::new();
    let daemon = world.start().await;
    for (token, expected) in [(" \n", "no token given"), ("two words", "has a space or a line break")] {
        let asked = of_account(rpc::ForgeId::Gitea, "gitea", token);
        let answer = daemon.client.command_with(RpcMethod::CredentialSet, &asked).await;
        let why = answer.unwrap_err().to_string();
        assert!(why.contains(expected) && !why.contains("two words"), "{why}");
    }
    daemon.end().await.unwrap();
}

/// The first token of a new installation is what the fleet was waiting for.
#[tokio::test]
async fn the_first_token_starts_the_fleet() {
    let mut world = World::empty();
    world.environment.pop();
    let daemon = world.start().await;
    let first = of_account(rpc::ForgeId::Gitea, "gitea", SECRET);
    let problem = set(&daemon.client, &first).await.unwrap();
    assert!(problem.contains("config not found"), "{problem}");
    end_without_a_trace(&world, daemon).await;
}

#[tokio::test]
async fn the_status_names_every_token_there_could_be() {
    let world = World::new();
    let hooks = "alerts: {webhooks: [{name: a, url: 'https://h.example.com/x', headers_keychain: ops}, \
                 {name: b, url: 'https://h.example.com/y', headers_keychain: ops}]}\n";
    let work = CONFIG.replace(
        "[{name: gitea,",
        "[{name: work, forge: github, scope: acme/x}, {name: gitea,",
    );
    world.configure(&format!("{work}{hooks}"));
    let daemon = world.start().await;
    let expected = [
        "github work: missing",
        "gitea gitea: present",
        "github github: missing",
        "gitlab gitlab: missing",
        "forgejo forgejo: missing",
        "buildkite buildkite: missing",
        "azuredevops azuredevops: missing",
        "bitbucket bitbucket: missing",
        "kinhin-relay kinhin-relay: missing",
        "ops: missing",
    ];
    assert_eq!(states(&daemon.client).await, expected);
    daemon.end().await.unwrap();
}

/// A store that nobody can open is not an empty one.
#[tokio::test]
async fn a_locked_store_says_why() {
    let mut world = World::new();
    world.environment.clear();
    world.platform = Platform::MacOs;
    let daemon = world.start().await;
    let reply: CredentialStatusReply = ask(&daemon.client, RpcMethod::CredentialStatus).await;
    for one in reply.credentials {
        assert_eq!(one.state, CredentialState::Locked);
        assert!(one.problem.unwrap().contains("cannot keep tokens"));
    }
    let asked = of_account(rpc::ForgeId::Gitea, "gitea", SECRET);
    let refused = daemon.client.command_with(RpcMethod::CredentialSet, &asked).await;
    let refused = refused.unwrap_err().to_string();
    assert!(
        refused.contains("cannot keep tokens") && !refused.contains(SECRET),
        "{refused}"
    );
    let gone = CredentialDeleteRequest {
        forge: None,
        name: None,
        webhook: Some("ops".to_owned()),
    };
    let refused = daemon.client.command_with(RpcMethod::CredentialDelete, &gone).await;
    assert!(refused.unwrap_err().to_string().contains("cannot keep tokens"));
    let stored = probe(&daemon.client, &target("", None)).await;
    assert!(stored.problem.unwrap().contains("cannot keep tokens"));
    let given = probe(&daemon.client, &target("acme/api", Some(SECRET))).await;
    assert!(!given.check.unwrap().ok);
    end_without_a_trace(&world, daemon).await;
}

/// With the store of Linux, which keeps them.
#[cfg(unix)]
#[tokio::test]
async fn a_token_stays_until_it_is_removed() {
    let mut world = World::empty();
    world.environment.clear();
    world.platform = Platform::Linux;
    world.configure(CONFIG);
    let daemon = world.start().await;
    let stored = "gitea gitea: present".to_owned();
    assert!(!states(&daemon.client).await.contains(&stored));
    let asked = of_account(rpc::ForgeId::Gitea, "gitea", SECRET);
    assert_eq!(set(&daemon.client, &asked).await, None);
    assert!(daemon.status().await.running, "the token was all that was missing");
    assert!(states(&daemon.client).await.contains(&stored));

    // Without a token of its own a probe takes the stored one.
    assert_eq!(probe(&daemon.client, &target("", None)).await.problem, None);
    assert_eq!(world.outside.asked.lock().unwrap()[0].1, SECRET);

    let gone = CredentialDeleteRequest {
        forge: Some(rpc::ForgeId::Gitea),
        name: Some("gitea".to_owned()),
        webhook: None,
    };
    for _ in 0..2 {
        daemon
            .client
            .command_with(RpcMethod::CredentialDelete, &gone)
            .await
            .unwrap();
        assert!(!states(&daemon.client).await.contains(&stored));
    }
    assert!(daemon.status().await.running, "what is attached stays so");
    end_without_a_trace(&world, daemon).await;
}

/// With a store that every system has. What a debug build keeps for the session is gone with the daemon.
#[tokio::test]
async fn a_token_of_a_webhook_can_be_removed_on_every_system() {
    let mut world = World::new();
    world.environment.push(("KINHIN_TOKEN_STORE", "env".to_owned()));
    let daemon = world.start().await;
    let gone = CredentialDeleteRequest {
        forge: None,
        name: None,
        webhook: Some("ops".to_owned()),
    };
    daemon
        .client
        .command_with(RpcMethod::CredentialDelete, &gone)
        .await
        .unwrap();
    daemon.end().await.unwrap();
}

fn target(scope: &str, token: Option<&str>) -> ForgeProbeRequest {
    ForgeProbeRequest {
        allow_insecure_http: None,
        forge: rpc::ForgeId::Gitea,
        instance: Some("https://git.example.com".to_owned()),
        name: "gitea".to_owned(),
        scope: Some(scope.to_owned()),
        token: token.map(|token| SecretText::new(token.to_owned())),
    }
}

async fn probe(client: &Client, asked: &ForgeProbeRequest) -> ForgeProbeReply {
    read(client.command_with(RpcMethod::ForgeProbe, asked).await.unwrap())
}

#[tokio::test]
async fn a_probe_lists_what_a_token_sees() {
    let world = World::empty();
    let daemon = world.start().await;
    let many = (0..301).map(|number| format!("acme/{number}")).collect();
    *world.outside.repositories.lock().unwrap() = Ok(Some(many));
    let seen = probe(&daemon.client, &target("", Some(SECRET))).await;
    assert_eq!((seen.visible, seen.problem, seen.check), (Some(301), None, None));
    assert_eq!(seen.code, None);
    let names = seen.repositories.unwrap();
    assert_eq!((names.len(), names[0].as_str()), (300, "acme/0"));
    let (account, token) = world.outside.asked.lock().unwrap().pop().unwrap();
    assert_eq!(token, SECRET);
    assert_eq!(
        (account.forge, account.name),
        (ForgeId::Gitea, AccountName::new("gitea").unwrap())
    );
    assert_eq!(account.instance.as_deref(), Some("https://git.example.com"));

    let checked = probe(&daemon.client, &target("acme/api", Some(SECRET)))
        .await
        .check
        .unwrap();
    let works = "Token works against acme/api @ https://git.example.com";
    assert_eq!((checked.ok, checked.message.as_str()), (true, works));
    // One without servers of its own.
    let hosted = ForgeProbeRequest {
        forge: rpc::ForgeId::Github,
        instance: None,
        ..target("acme/api", Some(SECRET))
    };
    let checked = probe(&daemon.client, &hosted).await.check.unwrap();
    assert!(checked.ok, "{}", checked.message);
    end_without_a_trace(&world, daemon).await;
}

#[tokio::test]
async fn a_probe_says_why_a_token_is_of_no_use() {
    let world = World::new();
    let daemon = world.start().await;
    for (token, expected) in [("", "no token given"), ("a b", "has a space or a line break")] {
        let answer = probe(&daemon.client, &target("acme/api", Some(token))).await;
        assert!(answer.problem.unwrap().contains(expected));
        assert_eq!((answer.repositories, answer.check, answer.visible), (None, None, None));
        assert_eq!(answer.code, Some(ForgeProbeCode::NoToken));
    }
    let unknown = ForgeProbeRequest {
        name: "work".to_owned(),
        ..target("", None)
    };
    let answer = probe(&daemon.client, &unknown).await;
    assert_eq!(
        answer.problem.as_deref(),
        Some("no token is stored for the account 'work'")
    );

    *world.outside.repositories.lock().unwrap() = Err(format!("401 for {SECRET}"));
    world.refuse(SECRET);
    let answer = probe(&daemon.client, &target("acme/api", Some(SECRET))).await;
    assert_eq!(answer.problem.as_deref(), Some("401 for [REDACTED]"));
    assert_eq!(answer.code, Some(ForgeProbeCode::Other));
    let check = answer.check.unwrap();
    assert!(!check.ok && check.message.starts_with("Token check failed: "));
    assert!(!check.message.contains(SECRET), "{}", check.message);
    // A token that may do its work need not be able to list anything.
    let answer = probe(&daemon.client, &target("acme/api", Some(SECRET))).await;
    assert_eq!((answer.problem, answer.repositories, answer.code), (None, None, None));
    assert!(answer.check.unwrap().ok);
    end_without_a_trace(&world, daemon).await;
}

/// Swift's client can only look at the words, which each forge has its own.
#[tokio::test]
async fn a_probe_has_a_code_for_the_kind_of_problem() {
    let world = World::empty();
    let daemon = world.start().await;
    *world.outside.repositories.lock().unwrap() = Err("no list".to_owned());
    for (scope, said, expected) in [
        ("acme/api", "401", ForgeProbeCode::TokenRefused),
        ("acme/api", "404", ForgeProbeCode::NotFound),
        ("acme/api", "who knows", ForgeProbeCode::Other),
        ("", "401", ForgeProbeCode::TokenRefused),
        // The scope is one that kinhin made up.
        ("", "404", ForgeProbeCode::Other),
    ] {
        world.refuse(said);
        let answer = probe(&daemon.client, &target(scope, Some(SECRET))).await;
        assert_eq!(answer.problem.as_deref(), Some("no list"));
        assert_eq!(answer.code, Some(expected), "{scope} {said}");
    }
    // The scope is not there, although the token sees others.
    *world.outside.repositories.lock().unwrap() = Ok(Some(vec!["acme/web".to_owned()]));
    world.refuse("404");
    let answer = probe(&daemon.client, &target("acme/api", Some(SECRET))).await;
    assert_eq!((answer.problem, answer.visible), (None, Some(1)));
    assert_eq!(answer.code, Some(ForgeProbeCode::NotFound));
    daemon.end().await.unwrap();
}

/// The rules for a scope and a server are those of the config file.
#[tokio::test]
async fn a_probe_only_checks_what_the_config_can_have() {
    let world = World::empty();
    let daemon = world.start().await;
    let on = |forge, scope| ForgeProbeRequest {
        forge,
        ..target(scope, Some(SECRET))
    };
    for (asked, expected) in [
        (on(rpc::ForgeId::Gitea, "a b/c"), "scope"),
        (
            ForgeProbeRequest {
                instance: Some("http://git.example.com".to_owned()),
                ..on(rpc::ForgeId::Gitea, "acme/api")
            },
            "http",
        ),
    ] {
        let check = probe(&daemon.client, &asked).await.check.unwrap();
        assert!(!check.ok && check.message.contains(expected), "{}", check.message);
    }
    // Before anything is sent, also while no scope is chosen. The forges' own error only says to use https.
    let asked_before = world.outside.asked.lock().unwrap().len();
    let http = |is_allowed| ForgeProbeRequest {
        allow_insecure_http: is_allowed,
        instance: Some("http://git.example.com".to_owned()),
        ..on(rpc::ForgeId::Gitea, "")
    };
    let answer = probe(&daemon.client, &http(None)).await;
    assert_eq!(answer.code, Some(ForgeProbeCode::InsecureAddress));
    let problem = answer.problem.unwrap();
    assert!(problem.contains("allow_insecure_http: true"), "{problem}");
    assert_eq!(world.outside.asked.lock().unwrap().len(), asked_before);
    let answer = probe(&daemon.client, &http(Some(true))).await;
    assert_eq!((answer.problem, answer.visible), (None, Some(1)));
    // There is nothing at all to say about this one, which must not look like a token that works.
    *world.outside.repositories.lock().unwrap() = Ok(None);
    let answer = probe(&daemon.client, &on(rpc::ForgeId::Bitbucket, "")).await;
    assert_eq!(
        answer.problem.as_deref(),
        Some("kinhin can only check a Bitbucket token together with a scope")
    );
    world.outside.has_no_connector.store(true, Ordering::SeqCst);
    let check = probe(&daemon.client, &on(rpc::ForgeId::Gitea, "acme/api")).await.check;
    assert!(check.unwrap().message.contains("no certificates"));
    daemon.end().await.unwrap();
}

/// Otherwise a setup would end with a fleet that never runs a job.
#[tokio::test]
async fn a_probe_says_that_strict_would_refuse_the_account() {
    let world = World::empty();
    let daemon = world.start().await;
    let on = |instance: &str, scope| ForgeProbeRequest {
        instance: Some(instance.to_owned()),
        ..target(scope, Some(SECRET))
    };
    for scope in ["", "acme/api"] {
        let answer = probe(&daemon.client, &on("https://10.0.0.7", scope)).await;
        let why = answer.strict_refusal.unwrap();
        assert!(
            why.contains("isolation: strict refuses this: 10.0.0.7 is on this machine"),
            "{why}"
        );
        assert_eq!(answer.problem, None, "the token itself is good");
    }
    // Docker elsewhere keeps all containers in one VM, which strict does not accept from any account.
    let why = probe(&daemon.client, &on("https://git.example.com", ""))
        .await
        .strict_refusal;
    assert_eq!(why.is_none(), cfg!(target_os = "linux"), "{why:?}");
    let invalid = probe(&daemon.client, &on("https://10.0.0.7/path", "")).await;
    assert_eq!(invalid.strict_refusal, None);
    daemon.end().await.unwrap();
}
