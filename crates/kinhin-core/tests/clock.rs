//! The machine's clocks. That one of them counts sleep cannot be tested without putting the machine to sleep; the reason it
//! does is in `clock.rs`.
#![cfg(test)]

use std::time::{Duration, SystemTime};

use kinhin_core::clock::{Clock, SystemClock};

#[test]
fn wall_time_is_the_time_of_day() {
    let before = SystemTime::now();
    let wall = SystemClock::new().wall();
    assert!(before <= wall && wall <= SystemTime::now());
}

#[test]
fn awake_and_elapsed_time_never_go_back() {
    let clock = SystemClock::default();
    let first = (clock.awake(), clock.elapsed());
    let second = (clock.awake(), clock.elapsed());
    assert!(first.0 <= second.0);
    assert!(first.1 <= second.1);
    assert!(second.0 < Duration::from_hours(1), "awake time starts with the clock");
}

/// `/proc/uptime` counts sleep, so it tells the boot-time clock from the others.
#[cfg(target_os = "linux")]
#[test]
fn elapsed_time_is_the_time_since_boot() {
    let uptime = || {
        let text = std::fs::read_to_string("/proc/uptime").unwrap();
        Duration::from_secs_f64(text.split(' ').next().unwrap().parse().unwrap())
    };
    let before = uptime();
    let elapsed = SystemClock::new().elapsed();
    let after = uptime();
    // The file rounds down to hundredths of a second.
    assert!(
        before <= elapsed && elapsed <= after + Duration::from_millis(10),
        "{before:?} {elapsed:?} {after:?}"
    );
}
