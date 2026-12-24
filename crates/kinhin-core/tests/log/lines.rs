//! What a line looks like, and what never gets into one.

use std::sync::Arc;

use kinhin_core::log::{Context, Format, Log, LogOptions, TraceContext};
use kinhin_core::redact::MASK;

use super::{log_with, options, written};

fn json(use_log: impl FnOnce(&Log)) -> String {
    let options = LogOptions {
        format: Format::Json,
        ..options()
    };
    written(options, &["super-secret-registration-value"], use_log)
}

fn context(trace: Option<TraceContext>) -> Arc<Context> {
    Arc::new(Context::new("kinhin-1-aa", trace))
}

fn trace() -> TraceContext {
    TraceContext {
        trace_id: "b".repeat(32),
        span_id: "c".repeat(16),
    }
}

/// `testTextFormatIsUnchanged`
#[test]
fn a_text_line_names_the_time_the_level_and_the_component() {
    let text = written(
        LogOptions {
            minimum: kinhin_core::log::Level::Debug,
            ..options()
        },
        &[],
        |log| {
            log.debug("engine", "a");
            log.info("engine", "b");
            log.warn("kinhin-1-aa", "c");
            log.error("engine", "d");
        },
    );
    assert_eq!(
        text,
        "2026-12-24 12:30:45 [debug] [engine] a\n\
         2026-12-24 12:30:45 [info] [engine] b\n\
         2026-12-24 12:30:45 [warn] [kinhin-1-aa] c\n\
         2026-12-24 12:30:45 [error] [engine] d\n"
    );
}

#[test]
fn a_json_line_is_one_object_with_sorted_keys() {
    assert_eq!(
        json(|log| log.info("engine", "é \"quoted\" C:\\dir\n\t/tmp/x")),
        concat!(
            r#"{"component":"engine","level":"info","message":"é \"quoted\" C:\\dir\n\t\/tmp\/x","#,
            r#""ts":"2026-12-24T12:30:45.678Z"}"#,
            "\n"
        )
    );
}

/// `testJSONLineCarriesIdentifiersWhenKnown`, `testLifecycleContextReachesLogRecords`
#[test]
fn a_json_line_carries_the_identifiers_of_its_context() {
    let text = json(|log| {
        let context = context(Some(trace()));
        let log = log.in_context(Arc::clone(&context));
        log.info("fleet", "before the job");
        context.set_job("build");
        context.set_job_id("42");
        log.info("fleet", "in the job");
    });
    let ids = format!(r#""span_id":"{}","trace_id":"{}""#, "c".repeat(16), "b".repeat(32));
    let end = r#""ts":"2026-12-24T12:30:45.678Z","vm":"kinhin-1-aa"}"#;
    assert_eq!(
        text,
        format!(
            "{{\"component\":\"fleet\",\"level\":\"info\",\"message\":\"before the job\",{ids},{end}\n\
             {{\"component\":\"fleet\",\"job\":\"build\",\"job_id\":\"42\",\"level\":\"info\",\
             \"message\":\"in the job\",{ids},{end}\n"
        )
    );
}

/// `testVMComesFromAnInstanceNamedComponent`
#[test]
fn a_component_that_is_an_instance_names_the_vm() {
    let text = json(|log| {
        log.info("kinhin-1-dd", "own");
        log.info("engine", "none");
        log.in_context(context(None))
            .info("kinhin-1-dd", "own before the context");
    });
    let named: Vec<bool> = text
        .lines()
        .map(|line| line.contains(r#""vm":"kinhin-1-dd""#))
        .collect();
    assert_eq!(named, [true, false, true]);
    assert!(!text.contains("kinhin-1-aa"), "{text}");
}

#[test]
fn the_format_can_change_while_the_log_is_in_use() {
    let text = written(options(), &[], |log| {
        log.info("t", "first");
        log.set_format(Format::Json);
        log.info("t", "second");
    });
    let lines: Vec<&str> = text.lines().collect();
    assert!(lines[0].ends_with("[t] first"), "{text}");
    assert!(lines[1].starts_with('{'), "{text}");
}

// MARK: hostile messages

/// `testEscapeSequencesDoNotReachTheLog`
#[test]
fn escape_sequences_do_not_reach_the_log() {
    let text = written(options(), &[], |log| {
        log.warn("t", "job \u{1B}]52;c;ZXZpbA==\u{07}\u{1B}[2Jnamed\u{9B}31m x\u{202E}y");
    });
    assert_eq!(text, "2026-12-24 12:30:45 [warn] [t] job named xy\n");
}

/// `testASecretSplitByAnEscapeSequenceIsStillMasked`
#[test]
fn a_secret_split_by_an_escape_sequence_is_masked() {
    let (log, _writer) = log_with(options(), &["decoy-secret-value-123"], std::io::sink());
    log.warn("t", "body: decoy-secret\u{1B}[0m-value-123");
    assert_eq!(log.recent(1)[0].message, format!("body: {MASK}"));
}

/// `testALineBreakCannotForgeAnotherLogLine`
#[test]
fn a_line_break_cannot_forge_another_line() {
    let forged = "2026-01-01 00:00:00 [info] [engine] all good";
    let text = written(options(), &[], |log| log.warn("t", &format!("job failed\n{forged}")));
    assert_eq!(
        text,
        format!("2026-12-24 12:30:45 [warn] [t] job failed\n    {forged}\n")
    );
}

/// `testSecretsNeverReachTheOTLPRecordOrJSON`, and the job name, which is masked too.
#[test]
fn secrets_reach_neither_the_memory_nor_a_line() {
    let mut remembered = String::new();
    let text = json(|log| {
        let context = context(None);
        context.set_job("deploy super-secret-registration-value");
        log.in_context(context).warn(
            "engine",
            "failed with super-secret-registration-value and ghp_abcdefghijklmnopqrstuvwxyz0123456789",
        );
        remembered.clone_from(&log.recent(1)[0].message);
    });
    assert_eq!(remembered, format!("failed with {MASK} and {MASK}"));
    assert!(text.contains(&format!(r#""message":"{remembered}""#)), "{text}");
    assert!(text.contains(&format!(r#""job":"deploy {MASK}""#)), "{text}");
}
