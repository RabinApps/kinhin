//! Dates as text.

use std::time::{SystemTime, UNIX_EPOCH};

const SECONDS_PER_DAY: i64 = 86_400;

/// `time` in UTC as `yyyyMMdd'T'HHmmss'Z'`.
pub(crate) fn compact_utc(time: SystemTime) -> String {
    let seconds = seconds_since_epoch(time);
    let (year, month, day) = civil_date(seconds.div_euclid(SECONDS_PER_DAY));
    let second = seconds.rem_euclid(SECONDS_PER_DAY);
    format!(
        "{year:04}{month:02}{day:02}T{:02}{:02}{:02}Z",
        second / 3600,
        second / 60 % 60,
        second % 60
    )
}

/// Whole seconds, rounded down, also for a clock set before 1970.
fn seconds_since_epoch(time: SystemTime) -> i64 {
    match time.duration_since(UNIX_EPOCH) {
        Ok(after) => i64::try_from(after.as_secs()).unwrap_or(i64::MAX),
        Err(error) => {
            let before = error.duration();
            let started_second = i64::from(before.subsec_nanos() > 0);
            i64::try_from(before.as_secs())
                .unwrap_or(i64::MAX)
                .saturating_neg()
                .saturating_sub(started_second)
        }
    }
}

/// Year, month and day of a day counted from 1970-01-01, in the Gregorian calendar (Howard Hinnant's `civil_from_days`:
/// it counts years from March, so the leap day comes last).
fn civil_date(days: i64) -> (i64, i64, i64) {
    let days = days + 719_468;
    let era = days.div_euclid(146_097);
    let day_of_era = days.rem_euclid(146_097);
    let year_of_era = (day_of_era - day_of_era / 1_460 + day_of_era / 36_524 - day_of_era / 146_096) / 365;
    let day_of_year = day_of_era - (365 * year_of_era + year_of_era / 4 - year_of_era / 100);
    let shifted_month = (5 * day_of_year + 2) / 153;
    let day = day_of_year - (153 * shifted_month + 2) / 5 + 1;
    let month = (shifted_month + 2) % 12 + 1;
    let year = year_of_era + era * 400 + i64::from(month <= 2);
    (year, month, day)
}

#[cfg(test)]
mod tests {
    use std::time::Duration;

    use proptest::prelude::*;

    use super::*;

    fn after(seconds: u64) -> String {
        compact_utc(UNIX_EPOCH + Duration::from_secs(seconds))
    }

    #[test]
    fn known_dates() {
        // From `date -u -d @<seconds> +%Y%m%dT%H%M%SZ`.
        assert_eq!(after(0), "19700101T000000Z");
        assert_eq!(after(951_782_400), "20000229T000000Z");
        assert_eq!(after(1_767_225_599), "20251231T235959Z");
        assert_eq!(after(1_766_534_400), "20251224T000000Z");
        assert_eq!(after(4_107_542_400), "21000301T000000Z");
        assert_eq!(after(253_402_300_799), "99991231T235959Z");
    }

    #[test]
    fn a_fraction_of_a_second_is_dropped() {
        assert_eq!(
            compact_utc(UNIX_EPOCH + Duration::from_millis(1_999)),
            "19700101T000001Z"
        );
    }

    #[test]
    fn a_clock_before_1970_still_gives_a_date() {
        assert_eq!(compact_utc(UNIX_EPOCH - Duration::from_secs(1)), "19691231T235959Z");
        assert_eq!(
            compact_utc(UNIX_EPOCH - Duration::from_millis(1_500)),
            "19691231T235958Z"
        );
    }

    proptest! {
        #[test]
        fn the_next_day_is_the_next_date(days in -700_000_i64..3_000_000) {
            let (year, month, day) = civil_date(days);
            let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
            let length = match month {
                2 => 28 + i64::from(leap),
                4 | 6 | 9 | 11 => 30,
                _ => 31,
            };
            let expected = match (month, day) {
                (12, 31) => (year + 1, 1, 1),
                _ if day == length => (year, month + 1, 1),
                _ => (year, month, day + 1),
            };
            prop_assert_eq!(civil_date(days + 1), expected);
        }
    }
}
