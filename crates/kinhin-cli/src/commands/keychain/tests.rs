use std::io;

use kinhin_testkit::command::{FakeRunner, Reply};

use super::*;

fn token(account: &str, is_legacy: bool, is_readable: bool) -> Repaired {
    Repaired {
        account: account.to_owned(),
        is_legacy,
        is_readable,
    }
}

fn check(platform: Platform, replies: &[Reply]) -> (FreshCheck, Arc<FakeRunner>) {
    let runner = Arc::new(FakeRunner::new());
    runner.on("keychain-verify", replies.iter().cloned());
    let check = FreshCheck {
        platform,
        kinhin: Arc::new(|| Ok("/opt/kinhin".into())),
        runner: runner.clone(),
    };
    (check, runner)
}

/// `AuthRepairCommandTests`: "Allow" is for one process only, and a token that is not in the answer was not read.
#[tokio::test]
async fn only_what_a_new_process_reads_is_restored() {
    let answer = r#"[{"account": "github-pat", "legacy": false, "ok": true},
        {"account": "gitea-pat", "legacy": false, "ok": false},
        {"account": "github-pat:work", "legacy": true, "ok": true}]"#;
    let (check, runner) = check(Platform::MacOs, &[Reply::says(answer)]);
    let asked = vec![
        token("github-pat", false, true),
        token("gitea-pat", false, true),
        token("github-pat:work", false, true),
    ];
    let confirmed = check.confirm(Ok(asked)).await.unwrap();
    let readable: Vec<_> = confirmed.iter().map(|token| token.is_readable).collect();
    assert_eq!(readable, [true, false, false]);
    assert_eq!(runner.calls(), [["/opt/kinhin", "keychain-verify"]]);
}

#[tokio::test]
async fn no_answer_is_never_a_restored_token() {
    let tokens = || vec![token("github-pat", false, true)];
    for reply in [Reply::says("no JSON"), Reply::fails(2, "locked"), Reply::Missing] {
        let failure = check(Platform::MacOs, &[reply])
            .0
            .confirm(Ok(tokens()))
            .await
            .unwrap_err();
        assert_eq!(failure.code, AUTH);
        let start = "could not verify the access in a new process: ";
        assert!(failure.message.starts_with(start), "{}", failure.message);
    }
    let (mut lost, _) = check(Platform::MacOs, &[]);
    lost.kinhin = Arc::new(|| Err(io::ErrorKind::NotFound.into()));
    lost.confirm(Ok(tokens())).await.unwrap_err();
}

#[tokio::test]
async fn nothing_runs_where_the_system_asks_nobody() {
    let one = vec![token("github-pat", false, true)];
    for (platform, tokens) in [(Platform::Linux, one), (Platform::MacOs, Vec::new())] {
        let (check, runner) = check(platform, &[]);
        assert_eq!(check.confirm(Ok(tokens.clone())).await.unwrap(), tokens);
        assert!(runner.calls().is_empty());
        let failure = check.confirm(Err(Refusal::new("locked"))).await.unwrap_err();
        assert_eq!(failure, Failure::new("locked", AUTH));
    }
}

/// `scripts/golden/expected/keychain-verify.txt` and `KeychainVerifyRow`
#[test]
fn the_exit_code_says_whether_all_can_be_read() {
    let good = token("github-pat", false, true);
    let bad = token("gitea-pat", true, false);
    let nobody = || Box::new(io::sink());
    let code = |tokens| show(tokens, false, &mut Output::new(nobody(), nobody(), false));
    assert_eq!(code(Ok(vec![good.clone()])), 0);
    assert_eq!(code(Ok(vec![good.clone(), bad])), NEEDS_ATTENTION);
    assert_eq!(code(Ok(Vec::new())), USAGE);
    assert_eq!(code(Err(Refusal::new("locked"))), USAGE);
    let row = serde_json::to_value(TokenRow::from(good)).unwrap();
    assert_eq!(
        row,
        serde_json::json!({"account": "github-pat", "legacy": false, "ok": true})
    );
}
