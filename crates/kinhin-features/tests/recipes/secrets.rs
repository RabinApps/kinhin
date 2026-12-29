//! `RecipeSecretScanTests`. The sample credentials are put together here from parts, so that this file itself holds
//! nothing that such a search would stop at.

use std::fs;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

use kinhin_domain::{ReleaseSettings, ToolchainsConfig};
use kinhin_features::recipes::{Recipe, RecipeError, SecretFinding, find_secrets};

use crate::{recipe, redactor};

const BODY: &str = "a8Fk2LmQ9zXc4VbN7wErT1yUi5Op3SdGh6Jk";

fn with_script(script: &str) -> Recipe {
    Recipe {
        labels: Vec::new(),
        provision_script: Some(script.to_owned()),
        ..recipe("docker-minimal")
    }
}

fn scan(script: &str) -> Vec<SecretFinding> {
    find_secrets(&with_script(script), &redactor())
}

fn lines(script: &str) -> Vec<usize> {
    scan(script).iter().map(|finding| finding.line).collect()
}

#[track_caller]
fn assert_found(line: &str, kind: &str) {
    let findings = scan(&format!("#!/bin/bash\n{line}\n"));
    let found: Vec<_> = findings.iter().map(|finding| finding.line).collect();
    assert_eq!(found, [2], "{line}: {findings:?}");
    assert!(findings[0].kind.contains(kind), "{line}: {findings:?}");
}

fn start(length: usize) -> &'static str {
    BODY.split_at(length).0
}

#[test]
fn tokens_of_known_shapes_are_found() {
    assert_found(&format!("echo ghp_{BODY}"), "GitHub");
    assert_found(&format!("x github_pat_{BODY}"), "GitHub");
    assert_found(&format!("glab auth glpat-{}", start(20)), "GitLab");
    assert_found(&format!("aws AKIA{}", "Q7RT2MLW9XCV4BN8"), "AWS");
    assert_found(&format!("slack xoxb-{BODY}"), "Slack");
    let hook = format!(
        "curl https://hooks.slack.com/services/T0A1B2C3D/B0A1B2C3D/{}",
        start(24)
    );
    assert_found(&hook, "Slack webhook");
    assert_found(&format!("stripe sk_live_{}", start(24)), "Stripe");
    assert_found(&format!("npm_{BODY}"), "npm");
    assert_found(
        &format!("//registry.npmjs.org/:_authToken={BODY}"),
        "named like a secret",
    );
    assert_found(&format!("jwt eyJhbGciOiJI.eyJzdWIiOiIx.{BODY}"), "JWT");
}

#[test]
fn a_private_key_needs_more_than_its_first_line() {
    let header = "-----BEGIN OPENSSH PRIVATE KEY-----";
    assert_eq!(lines(&format!("cat > k <<'E'\n{header}\n\n{BODY}{BODY}\nE")), [2]);
    assert_eq!(lines(&format!("printf '{header}\\n{BODY}\\n' > k")), [1]);
    assert_eq!(lines(&format!("grep -q '{header}' key.pem || exit 1\necho ok")), [0; 0]);
    assert_eq!(lines(&format!("echo '{header}' > k\necho \"$KEY_BODY\" >> k")), [0; 0]);
    assert_eq!(lines(header), [0; 0]);
}

#[test]
fn long_values_given_to_something_named_like_a_secret_are_found() {
    for line in [
        "export API_TOKEN=BODY",
        "API_TOKEN=\"BODY\"",
        "MY_SECRET='BODY'",
        "db_password: BODY",
        "{\"password\": \"BODY\"}",
        "TOKEN=${TOKEN:-BODY}",
        "AWS_SECRET_ACCESS_KEY=BODY",
        "PASSWORD=$'BODY'",
        "PASSWORD=\"a\\\"BODY\"",
        "TOKEN=\"${PREFIX}BODY\"",
        "PASSWORD='pa$$word-1234567'",
        "PASSPHRASE=\"correct horse 9 staple\"",
        "token := BODY",
        "PASSPHRASE=correct-horse-battery-staple",
    ] {
        assert_found(&line.replace("BODY", BODY), "named like a secret");
    }
    assert_found(&format!("mytool login --password {BODY}"), "option");
    assert_found(&format!("docker login -u sam -p {BODY} ghcr.io"), "option");
    assert_found(&format!("curl -u sam:{BODY} https://example.test"), "curl");
    assert_found(&format!("curl -H 'X: Bearer {BODY}'"), "authorization");
}

#[test]
fn urls_with_a_password_are_found() {
    assert_found("git clone https://sam:hunter2@git.example.test/x.git", "URL");
    assert_found(&format!("git clone https://{BODY}@git.example.test/x.git"), "URL");
    let without = r#"
        git clone https://$USER:$TOKEN@git.example.test/x.git
        git clone "https://x-access-token:${GH_TOKEN}@github.com/acme/app"
        git clone ssh://git@github.com/acme/app
        git clone https://a-user-without-digits@git.example.test/x.git
        curl http://localhost:8080/path@v2
        npm i https://registry.example.test:4873/@scope/pkg
    "#;
    assert_eq!(scan(without), []);
}

#[test]
fn references_and_ordinary_scripts_are_left_alone() {
    let script = r##"
        TOKEN="$GITHUB_TOKEN"
        export TOKEN=$TOKEN
        API_KEY="$(security find-generic-password -s "ci key" -w)"
        API_KEY=$(cat "$HOME/.config/a-long-file-name-1234567")
        PASSWORD=`openssl rand -base64 32`
        : "${NPM_TOKEN:?set NPM_TOKEN to a token that can read packages}"
        TOKEN=${TOKEN:-}
        if [ "$TOKEN" == "not-a-real-token-1" ]; then exit 1; fi
        SECRET_FILE=/run/secrets/a-long-file-name-1234567
        TOKEN=/run/secrets/a-long-file-name-1234567
        TOKEN_URL=https://example.test/oauth/token/1234567890
        PASSWORD=admin
        PASSWORD='$PASSWORD'
        docker build --secret id=npm-token-for-ci-1,src=/run/npm .
        kinhin task add report --env-secret API_TOKEN=report-token
        API_TOKEN=<your-token-goes-here-123>
        API_TOKEN=xxxxxxxxxxxxxxxxxxxxxxxxxxxx
        API_TOKEN=abcdefghijklmnop12345...
        API_TOKEN=abcdefghijklmnop12345…
        echo ghp_xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
        AWS_ACCESS_KEY_ID=AKIAIOSFODNN7EXAMPLE
        # The token: ask an administrator for one
        token: ${{ secrets.DEPLOY_TOKEN_FOR_PRODUCTION_1 }}
        npm config set //registry.npmjs.org/:_authToken "$NPM_TOKEN"
        curl -H "Authorization: Bearer $TOKEN" https://example.test
        curl -u "sam:$PASSWORD" https://example.test
        docker run -u 1000:1000 --user runner:staff image
        sha256=9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08
        mise use --global node@22 java@temurin-21
        read -rsp "Password: " PASSWORD
    "##;
    assert_eq!(scan(script), []);
}

/// The scripts that kinhin gives people to start from, and every code block in the documentation.
#[test]
fn the_scripts_of_this_repository_are_clean() {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("../..");
    let mut folders = vec![root.join("examples"), root.join("docs")];
    let mut files: Vec<PathBuf> = Vec::new();
    while let Some(folder) = folders.pop() {
        for entry in fs::read_dir(folder).unwrap() {
            let path = entry.unwrap().path();
            if path.is_dir() {
                folders.push(path);
            } else {
                files.push(path);
            }
        }
    }
    let is_text = |path: &&PathBuf| {
        let kind = path.extension().and_then(|kind| kind.to_str());
        matches!(kind, Some("sh" | "md" | "yml" | "yaml"))
    };
    let texts: Vec<_> = files.iter().filter(is_text).collect();
    assert!(texts.len() > 20);
    for path in texts {
        assert_eq!(scan(&fs::read_to_string(path).unwrap()), [], "{}", path.display());
    }
}

#[test]
fn labels_and_toolchains_are_searched_and_the_value_is_never_shown() {
    let token = format!("ghp_{BODY}");
    let release = ReleaseSettings {
        checksum: Some(format!("sha256:{}", "0f".repeat(32))),
        repository: None,
        base_url: Some(format!("https://sam:{BODY}@mirror.example.test/releases")),
    };
    let recipe = Recipe {
        labels: vec!["fine".to_owned(), token.clone()],
        toolchains: Some(ToolchainsConfig {
            specs: Some(vec!["node@22".to_owned()]),
            releases: Some([("mytool".to_owned(), release)].into()),
            ..ToolchainsConfig::default()
        }),
        ..with_script(&format!("echo hi\nTOKEN={token}\n"))
    };
    let findings = find_secrets(&recipe, &redactor());
    let places: Vec<_> = findings.iter().map(|finding| (finding.place, finding.line)).collect();
    assert_eq!(places, [("setup script", 2), ("labels", 2), ("toolchains", 3)]);
    let text = RecipeError::SecretsFound(findings).to_string();
    assert!(text.contains("  setup script, line 2: a GitHub token\n"), "{text}");
    assert!(text.contains("  labels, value 2: a GitHub token\n"), "{text}");
    assert!(!text.contains(BODY));
}

#[test]
fn a_stored_token_is_found_whatever_it_looks_like() {
    let redactor = redactor();
    redactor.register_secret("plainlooking");
    let findings = find_secrets(&with_script("echo a\nlogin plainlooking\n"), &redactor);
    assert_eq!(findings.len(), 1);
    assert_eq!((findings[0].line, findings[0].kind), (2, "a token kinhin has stored"));
}

#[test]
fn a_huge_line_is_searched_quickly() {
    let start = Instant::now();
    for piece in ["a", "token ", "://a:", "a-", "--password ", "token="] {
        scan(&piece.repeat(250_000 / piece.len()));
    }
    let took = start.elapsed();
    assert!(took < Duration::from_mins(1), "{took:?}");
}
