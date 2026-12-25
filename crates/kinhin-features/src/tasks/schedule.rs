//! When a task runs next, without a clock. `CronExpression.nextRun` and `TaskSchedule.swift`.

use jiff::civil::Date;
use jiff::tz::{AmbiguousOffset, Offset, TimeZone};
use jiff::{SignedDuration, ToSpan};
use kinhin_config::{CronExpression, TaskSchedule};
use kinhin_domain::Timestamp;

/// How many days a cron expression is searched for: over eight years, so that 29 February is found also around 2100,
/// which is no leap year.
const SEARCH_DAYS: i64 = 366 * 8 + 32;

/// The first time after `after` at which `schedule` is due. `None` when it never is again.
///
/// A cron expression is about the clock on the wall. A time that the start of summer time skips is due at the end of the
/// gap, once also when several times fall into it. A time that its end repeats is due the first time only.
#[must_use]
pub fn next_run(schedule: &TaskSchedule, after: Timestamp) -> Option<Timestamp> {
    match schedule {
        TaskSchedule::Every(seconds) => {
            let seconds = SignedDuration::from_secs(*seconds).as_secs_f64();
            Timestamp::from_unix_seconds(after.unix_seconds() + seconds).ok()
        }
        TaskSchedule::Cron {
            expression, time_zone, ..
        } => {
            let zone = TimeZone::get(time_zone).ok()?;
            let after = exact(after)?;
            let next = next_cron(expression, &zone, after);
            next.and_then(|next| Timestamp::from_unix_seconds(next.as_duration().as_secs_f64()).ok())
        }
    }
}

/// How often `schedule` is due from `first`, where it is, to `through`. Counts to `cap` at most.
#[must_use]
pub fn count_runs(schedule: &TaskSchedule, first: Timestamp, through: Timestamp, cap: i64) -> i64 {
    let later = |from: &Timestamp| next_run(schedule, *from).filter(|next| *next <= through);
    let runs = std::iter::successors(Some(first).filter(|first| *first <= through), later);
    let is_within_cap = |count: &i64| *count <= cap;
    (1..)
        .take_while(is_within_cap)
        .zip(runs)
        .last()
        .map_or(0, |(count, _)| count)
}

/// The schedule in one line, such as `0 3 * * * (Europe/London)` or `every 6h`. The schedule file of the tasks has it too,
/// to tell when a schedule changed.
#[must_use]
pub fn describe_schedule(schedule: &TaskSchedule) -> String {
    match schedule {
        TaskSchedule::Cron {
            expression, time_zone, ..
        } => format!("{} ({time_zone})", expression.source()),
        TaskSchedule::Every(seconds) => format!("every {}", describe_seconds(*seconds)),
    }
}

/// The shortest text for a time that is exact: 21600 is `6h`, 5400 is `90m`, 90 is `90s`.
#[must_use]
pub fn describe_seconds(seconds: i64) -> String {
    let units = [("w", 604_800), ("d", 86_400), ("h", 3_600), ("m", 60)];
    let fits = units
        .into_iter()
        .find(|(_, size)| seconds >= *size && seconds % size == 0);
    fits.map_or_else(
        || format!("{seconds}s"),
        |(unit, size)| format!("{}{unit}", seconds / size),
    )
}

/// `time` as the clock of this machine shows it, such as `2026-06-10 03:00`, for a person. `TaskCommand.shortDate`
#[must_use]
pub fn local_time(time: Timestamp) -> String {
    time_in(&TimeZone::system(), time)
}

fn time_in(zone: &TimeZone, time: Timestamp) -> String {
    let shown = exact(time).map(|time| zone.to_datetime(time).strftime("%Y-%m-%d %H:%M").to_string());
    shown.unwrap_or_default()
}

fn exact(time: Timestamp) -> Option<jiff::Timestamp> {
    let since = SignedDuration::try_from_secs_f64(time.unix_seconds()).ok();
    since.and_then(|since| jiff::Timestamp::from_duration(since).ok())
}

fn next_cron(expression: &CronExpression, zone: &TimeZone, after: jiff::Timestamp) -> Option<jiff::Timestamp> {
    let today = zone.to_datetime(after).date();
    let days = (0..SEARCH_DAYS).map_while(|days| today.checked_add(days.days()).ok());
    let mut runs = days
        .filter(|day| names_day(expression, *day))
        .flat_map(|day| runs_on(expression, zone, day));
    runs.find(|run| *run > after)
}

fn names_day(expression: &CronExpression, day: Date) -> bool {
    let weekday = day.weekday().to_sunday_zero_offset();
    expression.matches_day(day.month().into(), day.day().into(), weekday.into())
}

/// The times of `day`, in order.
fn runs_on<'a>(
    expression: &'a CronExpression,
    zone: &'a TimeZone,
    day: Date,
) -> impl Iterator<Item = jiff::Timestamp> + 'a {
    let times = expression
        .hours()
        .flat_map(|hour| expression.minutes().map(move |minute| hour * 60 + minute));
    times
        .filter_map(move |minutes| instant(zone, day, minutes))
        // A whole day can be skipped too, as Samoa did in 2011. Its times are not those of the next day.
        .filter(move |run| zone.to_datetime(*run).date() == day)
}

/// When the clocks of `zone` show the minute `minutes` of `day`.
fn instant(zone: &TimeZone, day: Date, minutes: i64) -> Option<jiff::Timestamp> {
    let midnight = day.to_datetime(jiff::civil::Time::midnight());
    let time = midnight.checked_add(minutes.minutes()).ok();
    time.and_then(|time| {
        let at = |offset: Offset| offset.to_timestamp(time).ok();
        match zone.to_ambiguous_timestamp(time).offset() {
            AmbiguousOffset::Unambiguous { offset } => at(offset),
            AmbiguousOffset::Fold { before, .. } => at(before),
            // With the offset from after the gap, a time in it is just before the change.
            AmbiguousOffset::Gap { after, .. } => {
                let change = at(after).and_then(|early| zone.following(early).next());
                change.map(|change| change.timestamp())
            }
        }
    })
}

#[cfg(test)]
mod tests {
    use proptest::prelude::*;

    use super::*;

    const NEW_YORK: &str = "America/New_York";
    const LONDON: &str = "Europe/London";

    fn date(text: &str) -> Timestamp {
        Timestamp::parse_iso8601(text).unwrap()
    }

    fn cron(expression: &str, zone: &str) -> TaskSchedule {
        TaskSchedule::Cron {
            expression: CronExpression::parse(expression).unwrap(),
            time_zone: zone.to_owned(),
            is_zone_written: true,
        }
    }

    fn next(expression: &str, zone: &str, after: &str) -> Option<String> {
        next_run(&cron(expression, zone), date(after)).map(Timestamp::to_iso8601)
    }

    #[test]
    fn there_is_no_run_after_the_last_day_that_can_be_named() {
        assert_eq!(next("0 3 * * *", "UTC", "9999-12-31T23:59:59Z"), None);
        assert_eq!(next("0 3 * * *", "Nowhere/Land", "2026-06-10T12:00:00Z"), None);
    }

    /// `CronExpressionTests`
    #[test]
    fn the_next_run_is_swifts() {
        for (expression, zone, after, expected) in [
            // Strictly after.
            ("0 3 * * *", "UTC", "2026-06-10T03:00:00Z", "2026-06-11T03:00:00Z"),
            ("0 3 * * *", "UTC", "2026-06-10T02:59:59Z", "2026-06-10T03:00:00Z"),
            ("0 3 * * *", "UTC", "2026-06-10T02:59:59.5Z", "2026-06-10T03:00:00Z"),
            // Over the end of an hour, a month and a year.
            ("* * * * *", "UTC", "2026-06-10T12:00:30Z", "2026-06-10T12:01:00Z"),
            ("0 0 * * *", "UTC", "2026-06-30T12:00:00Z", "2026-07-01T00:00:00Z"),
            ("0 0 1 1 *", "UTC", "2026-06-30T12:00:00Z", "2027-01-01T00:00:00Z"),
            // 10 June 2026 is a Wednesday.
            ("0 9 * * mon", "UTC", "2026-06-10T00:00:00Z", "2026-06-15T09:00:00Z"),
            ("0 9 * mar *", "UTC", "2026-06-10T00:00:00Z", "2027-03-01T09:00:00Z"),
            // The 15th or any Friday.
            ("0 0 15 * fri", "UTC", "2026-06-10T00:00:00Z", "2026-06-12T00:00:00Z"),
            ("0 0 15 * fri", "UTC", "2026-06-12T00:00:00Z", "2026-06-15T00:00:00Z"),
            ("0 0 29 2 *", "UTC", "2026-03-01T00:00:00Z", "2028-02-29T00:00:00Z"),
            ("0 0 29 2 *", "UTC", "2096-03-01T00:00:00Z", "2104-02-29T00:00:00Z"),
            // Summer time.
            ("0 3 * * *", NEW_YORK, "2026-06-10T00:00:00Z", "2026-06-10T07:00:00Z"),
            ("0 3 * * *", LONDON, "2026-06-10T00:00:00Z", "2026-06-10T02:00:00Z"),
            // 8 March 2026: 02:00 becomes 03:00, so there is no 02:30. The day after has one.
            ("30 2 * * *", NEW_YORK, "2026-03-07T12:00:00Z", "2026-03-08T07:00:00Z"),
            ("30 2 * * *", NEW_YORK, "2026-03-08T07:00:00Z", "2026-03-09T06:30:00Z"),
            ("0 2,3 * * *", NEW_YORK, "2026-03-08T05:00:00Z", "2026-03-08T07:00:00Z"),
            ("0 2,3 * * *", NEW_YORK, "2026-03-08T07:00:00Z", "2026-03-09T06:00:00Z"),
            ("30 1 * * *", LONDON, "2026-03-29T00:00:00Z", "2026-03-29T01:00:00Z"),
            // 1 November 2026: 02:00 becomes 01:00, so there are two 01:30.
            ("30 1 * * *", NEW_YORK, "2026-11-01T00:00:00Z", "2026-11-01T05:30:00Z"),
            ("30 1 * * *", NEW_YORK, "2026-11-01T05:30:00Z", "2026-11-02T06:30:00Z"),
            ("0 * * * *", NEW_YORK, "2026-11-01T04:30:00Z", "2026-11-01T05:00:00Z"),
            ("0 * * * *", NEW_YORK, "2026-11-01T05:00:00Z", "2026-11-01T07:00:00Z"),
            // Samoa had no 30 December 2011, a Friday.
            (
                "0 9 * * fri",
                "Pacific/Apia",
                "2011-12-29T00:00:00Z",
                "2012-01-05T19:00:00Z",
            ),
        ] {
            assert_eq!(next(expression, zone, after).as_deref(), Some(expected));
        }
    }

    #[test]
    fn there_is_no_run_without_a_zone_or_after_the_last_year() {
        assert_eq!(next("0 3 * * *", "Mars/Olympus", "2026-06-10T00:00:00Z"), None);
        assert_eq!(next("0 3 * * *", "UTC", "9999-12-31T04:00:00Z"), None);
        assert_eq!(
            next_run(&TaskSchedule::Every(86_400), date("9999-12-31T04:00:00Z")),
            None
        );
    }

    /// `TaskScheduleTests`
    #[test]
    fn an_interval_counts_from_the_last_run() {
        let next = next_run(&TaskSchedule::Every(21_600), date("2026-06-10T00:00:00Z"));
        assert_eq!(next, Some(date("2026-06-10T06:00:00Z")));
    }

    #[test]
    fn runs_are_counted_with_the_first_one() {
        let first = date("2026-06-10T01:00:00Z");
        for (schedule, through, cap, expected) in [
            (cron("0 * * * *", "UTC"), "2026-06-10T01:30:00Z", 1_000, 1),
            (cron("0 * * * *", "UTC"), "2026-06-10T04:00:00Z", 1_000, 4),
            (TaskSchedule::Every(3_600), "2026-06-10T04:00:00Z", 1_000, 4),
            (cron("0 * * * *", "UTC"), "2026-06-10T00:00:00Z", 1_000, 0),
            (cron("* * * * *", "UTC"), "2026-12-01T00:00:00Z", 50, 50),
        ] {
            assert_eq!(count_runs(&schedule, first, date(through), cap), expected);
        }
    }

    #[test]
    fn a_schedule_is_shown_as_the_schedule_file_has_it() {
        assert_eq!(describe_schedule(&TaskSchedule::Every(21_600)), "every 6h");
        assert_eq!(
            describe_schedule(&cron("0 3 * * *", LONDON)),
            "0 3 * * * (Europe/London)"
        );
        for (seconds, expected) in [
            (21_600, "6h"),
            (5_400, "90m"),
            (90, "90s"),
            (86_400, "1d"),
            (1_209_600, "2w"),
            (0, "0s"),
        ] {
            assert_eq!(describe_seconds(seconds), expected);
        }
    }

    #[test]
    fn a_person_reads_the_time_of_this_machine() {
        let time = date("2026-06-10T01:59:59Z");
        assert_eq!(time_in(&TimeZone::get(LONDON).unwrap(), time), "2026-06-10 02:59");
        assert_eq!(local_time(time), time_in(&TimeZone::system(), time));
    }

    proptest! {
        #[test]
        fn the_next_run_is_later_and_on_a_minute_it_names(start in 1_700_000_000_u32..1_900_000_000) {
            let after = Timestamp::from_unix_seconds(start.into()).unwrap();
            let next = next_run(&cron("*/7 1-3 * * *", NEW_YORK), after).unwrap();
            prop_assert!(next > after);
            prop_assert!(next.seconds_since(after) < 86_400.0 * 1.2);
            prop_assert!((next.unix_seconds() % 60.0).abs() < f64::EPSILON);
        }
    }
}
