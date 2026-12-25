//! What stays in memory for the RPC.

use std::sync::{Arc, Mutex};

use kinhin_core::log::{Context, Level, Log, LogOptions};

use super::{log_with, options};

fn remembering(remembered: usize) -> Log {
    let options = LogOptions {
        remembered,
        ..options()
    };
    log_with(options, &[], std::io::sink()).0
}

fn messages(log: &Log, limit: usize) -> Vec<String> {
    log.recent(limit).iter().map(|entry| entry.message.clone()).collect()
}

/// `testRingKeepsTheNewestItemsInOrderAfterWrapping`
#[test]
fn the_newest_entries_stay_in_order() {
    let log = remembering(5);
    for number in 1..=3 {
        log.info("t", &number.to_string());
    }
    assert_eq!(messages(&log, 10), ["1", "2", "3"]);
    for number in 4..=12 {
        log.info("t", &number.to_string());
    }
    assert_eq!(messages(&log, 10), ["8", "9", "10", "11", "12"]);
    assert_eq!(messages(&log, 2), ["11", "12"]);
    assert!(messages(&log, 0).is_empty());
}

#[test]
fn at_least_one_entry_stays() {
    let log = remembering(0);
    log.info("t", "a");
    log.info("t", "b");
    assert_eq!(messages(&log, 10), ["b"]);
}

/// `testEntriesCarryIncreasingSequenceNumbers`. The clones and contexts of a log share its numbers.
#[test]
fn entries_are_numbered_from_one_without_gaps() {
    let log = remembering(10);
    log.info("t", "a");
    log.debug("t", "below the minimum, so it takes no number");
    log.clone().info("t", "b");
    log.warn("t", "c");
    let numbers: Vec<u64> = log.recent(10).iter().map(|entry| entry.seq).collect();
    assert_eq!(numbers, [1, 2, 3]);
}

#[test]
fn a_line_below_the_minimum_is_dropped() {
    let levels = [Level::Debug, Level::Info, Level::Warn, Level::Error];
    for (index, minimum) in levels.into_iter().enumerate() {
        let options = LogOptions { minimum, ..options() };
        let (log, _writer) = log_with(options, &[], std::io::sink());
        log.debug("t", "");
        log.info("t", "");
        log.warn("t", "");
        log.error("t", "");
        let kept: Vec<Level> = log.recent(10).iter().map(|entry| entry.level).collect();
        assert_eq!(kept, levels[index..], "{minimum:?}");
        assert_eq!(log.lost_lines(), 0, "a dropped line is not a lost one");
    }
}

/// Only of what goes through its own handle, and never a secret.
#[test]
fn a_listener_hears_what_is_kept() {
    let (log, _writer) = log_with(options(), &["hunter2-hunter2"], std::io::sink());
    let heard = Arc::new(Mutex::new(Vec::new()));
    let told = Arc::clone(&heard);
    let watched = log.with_listener(Arc::new(move |message| told.lock().unwrap().push(message.to_owned())));
    log.info("t", "of others");
    watched.info("t", "a \u{1b}[1mhunter2-hunter2");
    watched.debug("t", "below the minimum");
    watched.in_context(Arc::new(Context::new("vm", None))).warn("t", "b");
    assert_eq!(*heard.lock().unwrap(), ["a [REDACTED]", "b"]);
    assert_eq!(messages(&log, 10), ["of others", "a [REDACTED]", "b"]);
}
