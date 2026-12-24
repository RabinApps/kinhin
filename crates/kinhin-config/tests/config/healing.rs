//! `healing:`.

use kinhin_config::{AiMode, AutoMode, Healing, IdleReclaim, Ollama};
use kinhin_domain::HostOs;

use crate::support::{assert_refused, assert_refused_on, config};

fn healing(keys: &str) -> Healing {
    config(&format!("healing: {{{keys}}}")).healing
}

// Swift: HealingConfigTests.testDefaultsWhenAbsent, testEveryKeyParses, testIdleReclaimKeysParse.
#[test]
fn the_section_is_read_and_has_defaults() {
    let default = Healing {
        enabled: true,
        auto: AutoMode::Safe,
        ai: AiMode::Auto,
        max_attempts: 3,
        ollama: None,
        idle_reclaim: IdleReclaim::Auto,
        idle_grace: 600,
    };
    assert_eq!(healing(""), default);
    assert_eq!(config("labels: [x]").healing, default);
    let full = Healing {
        enabled: false,
        auto: AutoMode::None,
        ai: AiMode::Off,
        max_attempts: 5,
        ollama: None,
        idle_reclaim: IdleReclaim::Approval,
        idle_grace: 300,
    };
    let keys = "enabled: false, auto: none, ai: off, max_attempts: 5, idle_reclaim: approval, idle_grace: 300";
    assert_eq!(healing(keys), full);
}

// Swift: HealingConfigTests' tests of `ai: ollama`.
#[test]
fn ollama_is_read_and_has_defaults() {
    let ollama = |keys: &str| healing(&format!("ai: ollama, ollama: {{{keys}}}")).ollama.unwrap();
    let minimal = Ollama {
        host: "http://127.0.0.1:11434".to_owned(),
        model: "my-llm".to_owned(),
        fast_model: None,
        keep_alive: "30m".to_owned(),
    };
    assert_eq!(ollama("model: ' my-llm '"), minimal);
    let full = Ollama {
        host: "https://ollama.example.com".to_owned(),
        fast_model: Some("clef-flash".to_owned()),
        keep_alive: "0".to_owned(),
        ..minimal
    };
    let keys = "model: my-llm, fast_model: clef-flash, host: 'https://ollama.example.com', keep_alive: 0";
    assert_eq!(ollama(keys), full);
    assert_eq!(
        ollama("model: m, host: 'http://localhost:11434'").host,
        "http://localhost:11434"
    );
}

// Swift: HealingConfigTests' rejections.
#[test]
fn a_bad_section_is_refused() {
    assert_refused(&[
        (
            "healing: {auto: sometimes}",
            "healing.auto must be safe or none, got 'sometimes'",
        ),
        (
            "healing: {ai: cloud}",
            "healing.ai must be auto, off or ollama, got 'cloud'",
        ),
        (
            "healing: {max_attempts: 0}",
            "healing.max_attempts must be between 1 and 10, got 0",
        ),
        (
            "healing: {max_attempts: 11}",
            "healing.max_attempts must be between 1 and 10, got 11",
        ),
        (
            "healing: {idle_reclaim: now}",
            "healing.idle_reclaim must be auto, approval or off, got 'now'",
        ),
        (
            "healing: {idle_grace: 59}",
            "healing.idle_grace must be between 60 and 86400 seconds, got 59",
        ),
        (
            "healing: {idle_grace: 86401}",
            "healing.idle_grace must be between 60 and 86400 seconds, got 86401",
        ),
        (
            "healing: {enable: true}",
            "unknown key 'healing.enable' — did you mean 'healing.enabled'?. Unknown keys are rejected so a typo \
             cannot silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "healing: {ai: ollama}",
            "healing.ai: ollama needs a healing.ollama block with a model",
        ),
        (
            "healing: {ai: auto, ollama: {model: m}}",
            "healing.ollama is only used with healing.ai: ollama",
        ),
        (
            "healing: {ai: ollama, ollama: {fast_model: f}}",
            "healing.ollama.model is required with healing.ai: ollama",
        ),
        (
            "healing: {ai: ollama, ollama: {model: m, modle: typo}}",
            "unknown key 'healing.ollama.modle' — did you mean 'healing.ollama.model'?. Unknown keys are rejected so \
             a typo cannot silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "healing: {ai: ollama, ollama: {model: m, fast_model: ' m '}}",
            "healing.ollama.fast_model must be a different model from healing.ollama.model",
        ),
        (
            "healing: {ai: ollama, ollama: {model: m, fast_model: ''}}",
            "healing.ollama.fast_model is empty; remove it to use the LLM alone",
        ),
        (
            "healing: {ai: ollama, ollama: {model: m, keep_alive: ''}}",
            "healing.ollama.keep_alive is empty; use a duration such as 30m, or 0",
        ),
        (
            "healing: {ai: ollama, ollama: {model: m, host: ollama box}}",
            "healing.ollama.host must be an http or https URL, got 'ollama box'",
        ),
        (
            "healing: {ai: ollama, ollama: {model: m, host: 'ftp://localhost'}}",
            "healing.ollama.host must be an http or https URL, got 'ftp://localhost'",
        ),
        (
            "healing: {ai: ollama, ollama: {model: m, host: 'https://me@ollama.example.com'}}",
            "healing.ollama.host must not contain a user name or password",
        ),
        (
            "healing: {ai: ollama, ollama: {model: m, host: 'http://ollama.example.com'}}",
            "healing.ollama.host must use https unless it is this Mac (localhost, 127.0.0.1 or ::1)",
        ),
    ]);
    assert_refused_on(
        HostOs::Linux,
        &[(
            "docker: {image: i}\nhealing: {ai: ollama, ollama: {model: m, host: 'http://ollama.example.com'}}",
            "healing.ollama.host must use https unless it is this Linux host (localhost, 127.0.0.1 or ::1)",
        )],
    );
}
