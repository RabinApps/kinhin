//! What the formats of common credentials catch, and what they leave alone.

use std::time::{Duration, Instant};

use kinhin_core::redact::MASK;
use kinhin_domain::Redactor;

use crate::{knowing, redact};

/// Each line with the secret written as `<secret>`: the line stays, and the secret becomes the mask. Written in two
/// parts, `<a|b>`, where a scanner would take the fake for a real one.
#[test]
fn a_credential_is_masked_and_the_text_around_it_stays() {
    for line in [
        // GitHub, GitLab, Bitbucket, Buildkite
        "using <gh|p_abcdefghijklmnopqrstuvwxyz0123456789>",
        "<gh|s_ABCDEFGHIJKLMNOPQRSTUVWXYZ012345> expired",
        "pat <github|_pat_11ABCDEFG0abcdefghijkl_mnopqrstuvwxyz1234>",
        "runner <gl|rt-abcdefghij0123456789> registered",
        "got <gl|pat-abcdef_ghij-0123456789>",
        "got <AT|CTT3xFfGN0abcdefghijklmnopqrstuvwxyz=12AB>",
        "<AT|BBabcdefghijklmnopqrstuvwx1234>",
        "api <bk|ua_abcdefghijklmnopqrstuvwx> used",
        "<GR1|348941abcdef0123456789abcd>",
        // Headers
        "PRIVATE-TOKEN: <hunter2hunter2>",
        "private-token <hunter2hunter2>",
        "Authorization: token <s3cr3tvalue123>",
        "authorization: Bearer <abc.def.ghi>",
        "AUTHORIZATION Bearer <abc.def.ghi>",
        "x-api-key: <kQ7hostile9zT>",
        "X-Api-Key=<kQ7hostile9zT>",
        r#"{"x-api-key":<"kQ7hostile9zT">}"#,
        "Authorization=Basic <kQ7hostile9zT>",
        r#"{"Authorization": "Bearer <kQ7hostile9zT>"}"#,
        "?authorization=Bearer%20<kQ7hostile9zT>",
        "header=Bearer%20<kQ7hostile9zT0000>",
        "header=Bearer+<kQ7hostile9zT0000>",
        "sent Bearer <abcdefghijklmnop1234>",
        // Flags
        "./config.sh --token <'AAAA1111BBBB'> --labels x",
        "./config.sh --TOKEN <AAAA1111BBBB> --labels x",
        "register --token=<AAAA1111BBBB>",
        r#"run --token <"AAAA 1111"> next"#,
        "x --pat <abc123>",
        // Keys and values
        "failed: access_token=<xyz987secret>",
        "password: <hunter2hunter2>",
        r#"{"token":<"AAAA1111BBBB">}"#,
        r#"{"password": <"hunter2hunter2">}"#,
        "GITHUB_TOKEN=<AAAA1111BBBB> run",
        "a_token=<'x'>b-secret=<y>",
        "APIKEY=<zzz>",
        "client_secret: <topsecretvalue>",
        "aws_secret_access_key=<wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY>",
        // URLs
        "clone https://oauth2:<s3cr3tvalue123>@gitea.example/org/repo",
        "clone https://deploy:<pa/ss/word99>@git.example.com/org/repo.git",
        "alert to https://hooks.slack.com/services/<T000AAAA/B000BBBB/XXXXsecretXXXX1234> failed",
        r#"url: "https://discord.com/api/webhooks/<123456789012345678/abcDEF_ghi-JKL0123456789tokenvalue>""#,
        "https://discordapp.com/api/v10/webhooks/<123456789012345678/abcDEF_ghi>",
        "https://contoso.webhook.office.com/webhookb2/<1111-2222@3333/IncomingWebhook/abcd1234efgh/5678>",
        "https://example.com/api/v2/webhook/<s3cretpathtoken99>",
        "HTTPS://HOOKS.SLACK.COM/SERVICES/<T/B/X>",
        "alert to https://ntfy.sh/<kinhin-private-topic-8f3a>",
        "POST https://api.telegram.org/bot<123456:ABCdefGHIjkl_mnoPQR>/sendMessage",
        "https://logic.azure.com/workflows/abc?api-version=1&sig=<SiGnAtUrE12345>",
        // Others
        "token is <ey|JhbGciOiJIUzI1NiJ9.ey|JzdWIiOiIxMjM0NTY3ODkwIn0.dBjftJeZ4CVPmB92K27uhbUJU1p1r_wW1gFWFOEjXk> end",
        "key <AK|IAIOSFODNN7EXAMPLE> used",
        "key <AS|IAIOSFODNN7EXAMPLE> used",
        "openai <sk|-proj-abcdefghijklmnopqrstuvwx1234>",
        "stripe <sk|_live_abcdefghijklmnop1234>",
        "npm <np|m_abcdefghijklmnopqrstuvwxyz0123456789>",
        "slack <xo|xb-1234567890-0987654321-AbCdEfGhIjKl>",
    ] {
        let text = line.replace(['<', '>', '|'], "");
        let mut parts = line.split('<');
        let first = parts.next().unwrap().to_owned();
        let expected = parts.fold(first, |shown, part| shown + MASK + part.split_once('>').unwrap().1);
        assert_eq!(redact(&text), expected);
    }
}

#[test]
fn ordinary_text_stays() {
    for line in [
        "",
        "the api-keys page lists two",
        "authorization is basic",
        "bearer tokens are not supported",
        "starting fleet engine for github (capacity cap: 2)",
        "runner tokens refreshed",
        "SHA-256 mismatch (expected 5a2cd92908a93d7276a194e1de6008099f3e7946f3f8e14aa7a1a7b4a31fdec2)",
        "deleting VM kinhin-1790375001 (failed: tart clone failed)",
        "task-runner-with-a-very-long-descriptive-name-here started",
        "disk-usage-report-for-the-main-volume-is-ready",
        "commit 5a2cd92908a93d7276a194e1de6008099f3e7946 pushed",
        "VM id 7f3c2b1a-9d4e-4f56-8a7b-0c1d2e3f4a5b ready",
        "see https://github.com:443/org/repo@v1 for details",
        "fetch https://example.com/docs/webhooks-guide and https://hooks.example.com/status",
        "visit https://ntfy.sh/ for docs",
        "ASIAN markets and AKIAKI are words; eyJ is a prefix; npm_config is fine",
        "BEGIN PRIVATE KEY is mentioned in a sentence",
        "xoxo hugs, sk-1 short",
        "https://user@example.com/path and http://localhost:8080/api/v1/run",
        // Names that only end like a key.
        "compat=value1",
        "_token=value1",
        "a__token=value1",
        "mytoken=value1",
    ] {
        assert_eq!(redact(line), line);
    }
}

#[test]
fn a_private_key_is_masked_across_lines() {
    let begin = ["-----BEGIN OPENSSH PRIV", "ATE KEY-----"].concat();
    let end = ["-----END OPENSSH PRIV", "ATE KEY-----"].concat();
    let body = "b3BlbnNzaC1rZXktdjEAAAAA\nQyNTUxOQAAACBkZXBsb3k=";
    for (text, expected) in [
        (
            format!("before\n{begin}\n{body}\n{end}\nafter"),
            "before\n[REDACTED]\nafter",
        ),
        // Cut short: masked to the end.
        (format!("before\n{begin}\n{body}"), "before\n[REDACTED]"),
        // A line by itself looks like any other text. Feed a key in one piece.
        (body.to_owned(), body),
    ] {
        assert_eq!(redact(&text), expected);
    }
}

/// The output is the choice of whoever wrote the job, so no line may take long.
#[test]
fn a_hostile_line_is_masked_quickly() {
    const SIZE: usize = 100_000;
    let key = ["-----BEGIN PRIV", "ATE KEY-----"].concat();
    let redactor = knowing(&[]);
    for unit in [
        "a_",
        "a-",
        "://a:",
        "://a:b/",
        "token ",
        "token=",
        "token='",
        "Bearer ",
        &key,
        "eyJ",
        "eyJabcdefgh.",
        "https://x/webhook/",
        "https://x/",
        "xox",
        "sk-",
        "?sig=",
        "private-token ",
        "--token ",
        "--token '",
        " ",
        "a",
    ] {
        let text = "password".to_owned() + &unit.repeat(SIZE / unit.len()) + " token=hunter2hunter2";
        let started = Instant::now();
        let shown = redactor.redact(&text);
        let took = started.elapsed();
        assert!(took < Duration::from_secs(5), "{unit:?} took {took:?}");
        assert!(!shown.contains("hunter2hunter2"), "{unit:?}");
    }
}
