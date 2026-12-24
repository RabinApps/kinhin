use kinhin_config::{Facts, Machine as Probe, load};
use kinhin_core::host;
use kinhin_domain::{BuildKind, InstanceNaming};

use super::*;

fn config(accounts: &str) -> Config {
    let naming = InstanceNaming::resolve(None, BuildKind::Release).unwrap();
    let text = format!(
        "accounts: [{accounts}]\ndocker: {{image: r}}\nruntimes: {{default: docker, tart: {{enabled: false}}}}\n"
    );
    let facts = Facts {
        host: host::facts(),
        naming: &naming,
        home: "/home/me",
        support_directory: "/home/me/kinhin",
        time_zone: "UTC",
        probe: &Probe,
    };
    load(&text, &facts).unwrap().config
}

/// The owner and the label that these flags mean, or why there is none.
fn target(flags: &[&str], config: Option<&Config>) -> Result<(String, String), Failure> {
    use clap::Parser;
    #[derive(Parser)]
    struct Line {
        #[command(flatten)]
        target: TokenTarget,
    }
    let line = Line::try_parse_from(["auth"].iter().chain(flags)).unwrap();
    resolve(&line.target, config).map(|target| (format!("{} {}", target.forge.as_str(), target.name), target.label()))
}

/// `AuthCommandTests` and `AuthAccountsCommandTests`
#[test]
fn a_forge_or_a_name_says_whose_token_it_is() {
    let many = config(
        "{name: work, forge: gitea, scope: a/b, instance: 'https://g.example.com'}, \
         {name: gl, forge: gitlab, scope: g/p}, {name: bk, forge: buildkite, scope: a/c}, \
         {name: az, forge: azuredevops, scope: p, instance: 'https://dev.azure.com/a'}, \
         {name: bb, forge: bitbucket, scope: w}, {name: fj, forge: forgejo, scope: a, instance: 'https://f.example.com'}, \
         {name: forgejo, forge: forgejo, scope: b, instance: 'https://f.example.com'}",
    );
    for (flags, owner, label) in [
        (&[][..], "github github", "GitHub PAT"),
        (&["--gitea"], "gitea work", "Gitea access token for account 'work'"),
        (&["--forgejo"], "forgejo forgejo", "Forgejo access token"),
        (&["--gitlab"], "gitlab gl", "GitLab access token for account 'gl'"),
        (
            &["--buildkite"],
            "buildkite bk",
            "Buildkite API access token for account 'bk'",
        ),
        (
            &["--azuredevops"],
            "azuredevops az",
            "Azure DevOps personal access token for account 'az'",
        ),
        (
            &["--bitbucket"],
            "bitbucket bb",
            "Bitbucket access token for account 'bb'",
        ),
        (
            &["--account", "work"],
            "gitea work",
            "Gitea access token for account 'work'",
        ),
        (
            &["--account", "work", "--gitea"],
            "gitea work",
            "Gitea access token for account 'work'",
        ),
        // The token can be there before the account.
        (&["--account", "gitea"], "gitea gitea", "Gitea access token"),
        (&["--github"], "github github", "GitHub PAT"),
    ] {
        let expected = Ok((owner.to_owned(), label.to_owned()));
        assert_eq!(target(flags, Some(&many)), expected, "{flags:?}");
    }
    assert_eq!(target(&["--gitea"], None).unwrap().0, "gitea gitea");

    let refused = |flags: &[&str]| target(flags, Some(&config(""))).unwrap_err();
    let why = refused(&["--gitlab"]);
    let text = "no GitLab account in config — add one first: kinhin auth add NAME --gitlab --scope SCOPE";
    assert_eq!(why, Failure::new(text, AUTH));
    for name in ["nobody", "gitlab"] {
        let why = refused(&["--account", name]);
        assert!(
            why.message.contains(&format!("kinhin auth add {name} --github|")),
            "{why:?}"
        );
        assert_eq!(why.code, AUTH);
    }
    let why = target(&["--account", "work", "--gitlab"], Some(&many)).unwrap_err();
    assert_eq!(
        why,
        Failure::new("the account 'work' is one of Gitea, so --gitlab does not fit", USAGE)
    );
}

#[test]
fn every_forge_says_how_its_scope_looks() {
    let hints: Vec<_> = ForgeId::ALL.iter().map(|forge| scope_hint(*forge)).collect();
    for part in [
        "owner/name",
        "group/project",
        "org-slug/cluster",
        "agent pool",
        "workspace slug",
    ] {
        assert!(hints.iter().any(|hint| hint.contains(part)), "{part}");
    }
}

#[test]
fn a_list_says_whether_a_token_is_there() {
    let config = config(
        "{name: work, forge: gitea, scope: a/b, instance: 'https://g.example.com'}, {name: gl, forge: gitlab, scope: g/p}",
    );
    let row = |index: usize, state, problem: Option<&str>| {
        let row = AccountToken {
            account: config.accounts[index].clone(),
            state,
            problem: problem.map(str::to_owned),
        };
        let listed = ListedAccount::new(&row);
        (listed.line(), serde_json::to_value(&listed).unwrap())
    };
    let (line, document) = row(0, CredentialState::Present, None);
    assert_eq!(line, "work\tgitea\ta/b @ https://g.example.com\ttoken stored");
    let expected = serde_json::json!(
        {"name": "work", "forge": "gitea", "scope": "a/b", "instance": "https://g.example.com", "token": "stored"}
    );
    assert_eq!(document, expected);
    let (line, document) = row(1, CredentialState::Missing, None);
    assert_eq!(
        (line.as_str(), &document["token"]),
        ("gl\tgitlab\tg/p\tno token", &"none".into())
    );
    let (line, document) = row(1, CredentialState::Locked, Some("no access"));
    assert_eq!(line, "gl\tgitlab\tg/p\ttoken error: no access");
    assert_eq!(
        (&document["token"], &document["error"]),
        (&"error".into(), &"no access".into())
    );
}

/// `AuthRepairCommandTests`
#[test]
fn a_repair_says_which_tokens_can_be_read() {
    let token = |account: &str, is_legacy, is_readable| Repaired {
        account: account.to_owned(),
        is_legacy,
        is_readable,
    };
    assert_eq!(repaired(&[]).1, NEEDS_ATTENTION);
    let good = token("github-pat", false, true);
    assert_eq!(
        repaired(std::slice::from_ref(&good)),
        (vec!["github-pat: can be read".to_owned()], 0)
    );
    let (lines, code) = repaired(&[good, token("gitea-pat", true, false)]);
    assert_eq!(code, NEEDS_ATTENTION);
    assert!(lines[1].starts_with("legacy:gitea-pat: still blocked"), "{lines:?}");
}

#[test]
fn a_daemon_that_cannot_be_asked_is_another_failure_than_one_that_refuses() {
    let refusal = refused(Error::Rejected("no such account".to_owned()));
    assert_eq!(refusal, Failure::new("no such account", AUTH));
    assert_ne!(refused(Error::Timeout(None)).code, AUTH);
}
