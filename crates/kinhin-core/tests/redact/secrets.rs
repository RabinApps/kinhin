//! Secrets that were registered.

use base64::{Engine, engine::general_purpose::STANDARD};
use kinhin_core::redact::MASK;
use kinhin_domain::Redactor;

use crate::{knowing, redact};

#[test]
fn a_known_secret_is_masked_wherever_it_is() {
    let redactor = knowing(&[" a1b2c3d4e5f60718293a4b5c6d7e8f9012345678\n", "short", "ab-secret-ab"]);
    for (text, expected) in [
        (
            "failed for a1b2c3d4e5f60718293a4b5c6d7e8f9012345678 at host",
            "failed for [REDACTED] at host",
        ),
        // Too short to mask without mangling ordinary text.
        ("a short word", "a short word"),
        // Copies that overlap leave no piece.
        ("x ab-secret-ab-secret-ab y", "x [REDACTED] y"),
    ] {
        assert_eq!(redactor.redact(text), expected);
    }
}

#[test]
fn a_known_secret_is_found_in_every_form() {
    let redactor = knowing(&["known, secret"]);
    for text in ["a known, secret", "known%2C%20secret"] {
        assert!(redactor.finds_known(text), "{text}");
    }
    // What only looks like a secret is not known.
    assert!(!redactor.finds_known("known, --token abcdef"));
}

#[test]
fn the_longer_of_two_nested_secrets_is_masked_whole() {
    let redactor = knowing(&["inner-secret-value"]);
    redactor.register_registration_secret("outer-inner-secret-value-tail");
    assert_eq!(redactor.redact("x outer-inner-secret-value-tail y"), "x [REDACTED] y");
}

#[test]
fn only_the_newest_registration_secrets_are_kept() {
    let redactor = knowing(&[]);
    let secret = |index: usize| format!("jit-config-{index}-xxxxxxxxxxxx");
    redactor.register_registration_secret("tiny");
    for index in (0..=256).chain([1]) {
        redactor.register_registration_secret(&secret(index));
    }
    assert_eq!(redactor.redact("a tiny word"), "a tiny word");
    assert_eq!(redactor.redact(&secret(0)), secret(0), "the oldest is gone");
    for index in [1, 2, 256] {
        assert_eq!(redactor.redact(&secret(index)), MASK, "{index}");
    }
    // One that came again counts as new.
    redactor.register_registration_secret("one-more-secret");
    redactor.register_registration_secret("and-another-secret");
    assert_eq!(redactor.redact(&secret(1)), MASK);
    assert_eq!(redactor.redact(&secret(3)), secret(3));
}

/// The value of a rule stops at `;`, `@` or a quote. Run first, it would mask the start of these and leave the end.
#[test]
fn a_rule_never_leaves_the_end_of_a_known_secret() {
    for (secret, line) in [
        ("p;longtail-value", "token=p;longtail-value"),
        ("p,longtail-value", "password: p,longtail-value"),
        ("pa@ss-longtail", "clone https://user:pa@ss-longtail@host.example/x.git"),
        ("it's-longtail", "--token it's-longtail"),
        ("a b-longtail", "Authorization: token a b-longtail"),
    ] {
        assert!(redact(line).contains("longtail"), "control: {line}");
        let shown = knowing(&[secret]).redact(line);
        assert!(!shown.contains("longtail") && shown.contains(MASK), "{shown}");
    }
}

#[test]
fn a_credential_around_a_known_secret_is_masked_whole() {
    let redactor = knowing(&["abcdefgh"]);
    for (line, expected) in [
        ("using ghp_abcdefgh0123456789ABCDEFGH", "using [REDACTED]"),
        ("using ghp_0123456789ABCDEFGHabcdefgh", "using [REDACTED]"),
        (
            "Authorization: Bearer xx.abcdefgh.yy",
            "Authorization: Bearer [REDACTED]",
        ),
        ("token=xxabcdefghyy", "token=[REDACTED]"),
    ] {
        assert_eq!(redactor.redact(line), expected);
    }
}

#[test]
fn a_known_secret_is_masked_in_the_forms_a_server_echoes() {
    let secret = "s3cr3t/value+with=odd&chars~é";
    let redactor = knowing(&[secret]);
    for form in [
        "s3cr3t%2Fvalue%2Bwith%3Dodd%26chars~%C3%A9",
        "s3cr3t%2fvalue%2bwith%3dodd%26chars~%c3%a9",
        "s3cr3t/value+with=odd&chars~%C3%A9",
    ] {
        assert!(redact(form).contains("value"), "control: {form}");
        assert_eq!(redactor.redact(&format!("sent {form}.")), "sent [REDACTED].");
    }
    for user in ["", "u", "me", "bot", "kinhin"] {
        let standard = STANDARD.encode(format!("{user}:{secret}"));
        for basic in [standard.replace('+', "-").replace('/', "_"), standard] {
            let shown = redactor.redact(&format!("'{basic}'"));
            assert!(shown.contains(MASK), "{shown}");
            // What is left is the user, the colon and at most a few bits of the secret's ends.
            let left = shown.replace(MASK, "").replace(['=', '\''], "");
            assert!(left.len() <= (user.len() + 1) * 4 / 3 + 2, "{shown}");
        }
    }
}
