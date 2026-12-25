//! Dates, and the three ways Swift writes them to JSON.
//!
//! Kinhin's files and messages use different encodings (`docs/state-format.md` section 2), and mixing them up corrupts
//! schedules and expiry without an error. So [`Timestamp`], the value code works with, has no JSON form at all, and each
//! encoding is its own type. A field declares the encoding of its file, and the wrong one does not compile:
//!
//! ```
//! use kinhin_schema::{ReferenceDate, Timestamp};
//! let now = Timestamp::from_unix_seconds(1_797_000_000.0)?;
//! let stored: ReferenceDate = now.into();
//! # assert_eq!(stored.timestamp(), now);
//! # Ok::<(), kinhin_schema::DateError>(())
//! ```
//!
//! ```compile_fail,E0308
//! use kinhin_schema::{EpochMillisDate, ReferenceDate, Timestamp};
//! let now = Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
//! let stored: ReferenceDate = EpochMillisDate::from(now);
//! ```
//!
//! ```compile_fail,E0277
//! use kinhin_schema::Timestamp;
//! fn writes_json<T: serde::Serialize>() {}
//! writes_json::<Timestamp>();
//! ```

use std::cmp::Ordering;
use std::time::{Duration, SystemTime};

use serde::{Deserialize, Serialize};

/// 2001-01-01T00:00:00Z, Swift's reference date, in seconds since 1970.
const REFERENCE_AFTER_UNIX: f64 = 978_307_200.0;
/// The same in seconds since 0001-01-01T00:00:00Z.
const REFERENCE_AFTER_YEAR_ONE: f64 = 63_113_904_000.0;
/// 0001-01-01T00:00:00Z in seconds since the reference date.
const EARLIEST: f64 = -REFERENCE_AFTER_YEAR_ONE;
/// 10000-01-01T00:00:00Z in seconds since the reference date.
const END: f64 = 252_423_993_600.0;

/// A date that cannot be represented.
#[derive(Clone, Debug, PartialEq, thiserror::Error)]
pub enum DateError {
    /// Not a number, or outside the years 1 to 9999.
    #[error("the date is outside the years 1 to 9999")]
    OutOfRange,
    /// Not an ISO 8601 date and time with a zone.
    #[error("Expected date string to be ISO8601-formatted.")]
    NotIso8601,
}

/// A point in time, held as Swift's `Date` holds it: seconds since 2001-01-01T00:00:00Z as a double, so values from a
/// Swift file compare and round as they do there. Always within the years 1 to 9999.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Timestamp(f64);

impl Eq for Timestamp {}

impl PartialOrd for Timestamp {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

impl Ord for Timestamp {
    fn cmp(&self, other: &Self) -> Ordering {
        // Agrees with `==`: the value is never NaN, and the constructor turns -0.0 into 0.0.
        self.0.total_cmp(&other.0)
    }
}

/// A clock that is set to a year outside 1 to 9999 reads as the nearest moment inside.
impl From<SystemTime> for Timestamp {
    fn from(time: SystemTime) -> Self {
        let seconds = time
            .duration_since(SystemTime::UNIX_EPOCH)
            .map_or_else(|before| -before.duration().as_secs_f64(), |after| after.as_secs_f64());
        Self((seconds - REFERENCE_AFTER_UNIX).clamp(EARLIEST, END - 1.0) + 0.0)
    }
}

impl Timestamp {
    /// From seconds since 2001-01-01T00:00:00Z (`Date(timeIntervalSinceReferenceDate:)`).
    ///
    /// # Errors
    /// [`DateError::OutOfRange`] when `seconds` is not a number or outside the years 1 to 9999.
    pub fn from_reference_seconds(seconds: f64) -> Result<Self, DateError> {
        if (EARLIEST..END).contains(&seconds) {
            Ok(Self(seconds + 0.0))
        } else {
            Err(DateError::OutOfRange)
        }
    }

    /// From seconds since 1970-01-01T00:00:00Z (`Date(timeIntervalSince1970:)`).
    ///
    /// # Errors
    /// As [`Timestamp::from_reference_seconds`].
    pub fn from_unix_seconds(seconds: f64) -> Result<Self, DateError> {
        Self::from_reference_seconds(seconds - REFERENCE_AFTER_UNIX)
    }

    /// Seconds since 2001-01-01T00:00:00Z.
    #[must_use]
    pub const fn reference_seconds(self) -> f64 {
        self.0
    }

    /// Seconds since 1970-01-01T00:00:00Z.
    #[must_use]
    pub fn unix_seconds(self) -> f64 {
        self.0 + REFERENCE_AFTER_UNIX
    }

    /// Seconds from `earlier` to this; negative when `earlier` is later.
    #[must_use]
    pub fn seconds_since(self, earlier: Self) -> f64 {
        self.0 - earlier.0
    }

    /// Reads an ISO 8601 date and time with a zone (`Z`, `+02:00`, `+0200` or `+02`), with or without fractional
    /// seconds: forges differ. `None` for anything else.
    #[must_use]
    pub fn parse_iso8601(text: &str) -> Option<Self> {
        let (date, rest) = text.split_once('T')?;
        let (time, zone) = rest.split_at(rest.find(['Z', '+', '-'])?);
        let (clock, fraction) = time
            .split_once('.')
            .map_or((time, None), |(clock, digits)| (clock, Some(digits)));

        let [year, month, day] = number_fields(date, '-', [4, 2, 2])?;
        let days = days_since_year_one(year, month, day)?;
        let [hour, minute, second] = number_fields(clock, ':', [2, 2, 2])?;
        if hour > 23 || minute > 59 || second > 59 {
            return None;
        }
        let nanos = fraction.map_or(Some(0), nanoseconds)?;
        let local = Duration::new(days * 86_400 + hour * 3_600 + minute * 60 + second, nanos).as_secs_f64();
        Self::from_reference_seconds(local - zone_offset(zone)? - REFERENCE_AFTER_YEAR_ONE).ok()
    }

    /// As ISO 8601 in UTC with whole seconds (a fraction is dropped), such as `2026-12-11T14:40:00Z`.
    #[must_use]
    pub fn to_iso8601(self) -> String {
        // The sum of a large number and a fraction can round up to the next second, so the fraction goes first.
        // In range by construction, so the conversion cannot fail and the default is never used.
        let whole = Duration::try_from_secs_f64(self.0.floor() + REFERENCE_AFTER_YEAR_ONE).unwrap_or_default();
        let (days, second) = (whole.as_secs() / 86_400, whole.as_secs() % 86_400);
        let (year, month, day) = civil_date(days);
        format!(
            "{year:04}-{month:02}-{day:02}T{:02}:{:02}:{:02}Z",
            second / 3_600,
            second / 60 % 60,
            second % 60
        )
    }
}

/// Exactly three numbers in `text`, each of its width in digits.
fn number_fields(text: &str, separator: char, widths: [usize; 3]) -> Option<[u64; 3]> {
    let mut fields = text.split(separator);
    let mut numbers = [0; 3];
    for (number, width) in numbers.iter_mut().zip(widths) {
        *number = digits(fields.next()?, width)?;
    }
    fields.next().is_none().then_some(numbers)
}

/// `text` as a number, when it is exactly `width` ASCII digits.
fn digits(text: &str, width: usize) -> Option<u64> {
    let plain = text.len() == width && text.bytes().all(|byte| byte.is_ascii_digit());
    text.parse().ok().filter(|_| plain)
}

/// The digits after the decimal point as nanoseconds; digits past the ninth are dropped.
fn nanoseconds(fraction: &str) -> Option<u32> {
    if fraction.is_empty() || !fraction.bytes().all(|byte| byte.is_ascii_digit()) {
        return None;
    }
    format!("{fraction:0<9.9}").parse().ok()
}

/// Seconds east of UTC.
fn zone_offset(zone: &str) -> Option<f64> {
    if zone == "Z" {
        return Some(0.0);
    }
    let (sign, offset) = match zone.strip_prefix('-') {
        Some(offset) => (-1.0, offset),
        None => (1.0, zone.strip_prefix('+')?),
    };
    let (hours, minutes) = match offset.split_once(':') {
        Some((hours, minutes)) => (digits(hours, 2)?, digits(minutes, 2)?),
        None if offset.len() == 2 => (digits(offset, 2)?, 0),
        None => {
            let number = digits(offset, 4)?;
            (number / 100, number % 100)
        }
    };
    (hours < 24 && minutes < 60).then(|| sign * Duration::from_secs(hours * 3_600 + minutes * 60).as_secs_f64())
}

/// Days from 0001-01-01 to a date of the proleptic Gregorian calendar; `None` when there is no such date.
fn days_since_year_one(year: u64, month: u64, day: u64) -> Option<u64> {
    if year == 0 || !(1..=12).contains(&month) || day == 0 {
        return None;
    }
    // Years start in March here, so the leap day is the last day of a year.
    let year_from_march = if month <= 2 { year - 1 } else { year };
    let day_of_year = (153 * ((month + 9) % 12) + 2) / 5 + day - 1;
    let leap_days = year_from_march / 4 - year_from_march / 100 + year_from_march / 400;
    let days = year_from_march * 365 + leap_days + day_of_year - 306;
    // 30 February comes back as a day of March.
    (civil_date(days) == (year, month, day)).then_some(days)
}

/// The year, month and day that lie `days` after 0001-01-01.
fn civil_date(days: u64) -> (u64, u64, u64) {
    // Counted from 0000-03-01, in 400-year eras of 146,097 days.
    let shifted = days + 306;
    let (era, day_of_era) = (shifted / 146_097, shifted % 146_097);
    let year_of_era = (day_of_era - day_of_era / 1_460 + day_of_era / 36_524 - day_of_era / 146_096) / 365;
    let day_of_year = day_of_era - (365 * year_of_era + year_of_era / 4 - year_of_era / 100);
    let month_from_march = (5 * day_of_year + 2) / 153;
    let day = day_of_year - (153 * month_from_march + 2) / 5 + 1;
    let month = (month_from_march + 2) % 12 + 1;
    (era * 400 + year_of_era + u64::from(month <= 2), month, day)
}

macro_rules! encoded_date {
    ($(#[$meta:meta])* $name:ident, $wire:literal) => {
        $(#[$meta])*
        #[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
        #[serde(try_from = $wire, into = $wire)]
        pub struct $name(Timestamp);

        impl $name {
            /// The point in time.
            #[must_use]
            pub const fn timestamp(self) -> Timestamp {
                self.0
            }
        }

        impl From<Timestamp> for $name {
            fn from(timestamp: Timestamp) -> Self {
                Self(timestamp)
            }
        }
    };
}

encoded_date!(
    /// Written as a JSON number of seconds since 2001-01-01T00:00:00Z, Swift's default. Used by `fleet.json`,
    /// `restart-handoff.json` and the RPC payloads.
    ReferenceDate,
    "f64"
);
encoded_date!(
    /// Written as a JSON number of milliseconds since 1970. Used by the instance ledger, `state/instances/`.
    EpochMillisDate,
    "f64"
);
encoded_date!(
    /// Written as an ISO 8601 string in UTC with whole seconds, so a fraction does not survive. Used by the task files,
    /// the image records, `healing.json`, the scale-set sessions and `bench_status`.
    Iso8601Date,
    "String"
);

impl TryFrom<f64> for ReferenceDate {
    type Error = DateError;

    fn try_from(seconds: f64) -> Result<Self, DateError> {
        Timestamp::from_reference_seconds(seconds).map(Self)
    }
}

impl From<ReferenceDate> for f64 {
    fn from(date: ReferenceDate) -> Self {
        date.0.reference_seconds()
    }
}

impl TryFrom<f64> for EpochMillisDate {
    type Error = DateError;

    fn try_from(milliseconds: f64) -> Result<Self, DateError> {
        Timestamp::from_unix_seconds(milliseconds / 1_000.0).map(Self)
    }
}

impl From<EpochMillisDate> for f64 {
    fn from(date: EpochMillisDate) -> Self {
        1_000.0 * date.0.unix_seconds()
    }
}

impl TryFrom<String> for Iso8601Date {
    type Error = DateError;

    fn try_from(text: String) -> Result<Self, DateError> {
        Timestamp::parse_iso8601(&text).map(Self).ok_or(DateError::NotIso8601)
    }
}

impl From<Iso8601Date> for String {
    fn from(date: Iso8601Date) -> Self {
        date.0.to_iso8601()
    }
}

#[cfg(test)]
mod tests {
    use proptest::prelude::*;

    use super::*;

    fn unix(seconds: f64) -> Timestamp {
        Timestamp::from_unix_seconds(seconds).unwrap()
    }

    fn parsed(text: &str) -> Option<f64> {
        Timestamp::parse_iso8601(text).map(Timestamp::unix_seconds)
    }

    #[test]
    fn a_clock_always_shows_a_date() {
        let days = |days: u64| Duration::from_secs(days * 86_400);
        let date = |time: SystemTime| Timestamp::from(time).to_iso8601();
        assert_eq!(date(SystemTime::UNIX_EPOCH + days(1)), "1970-01-02T00:00:00Z");
        assert_eq!(date(SystemTime::UNIX_EPOCH - days(1)), "1969-12-31T00:00:00Z");
        // After the year 9999.
        assert_eq!(date(SystemTime::UNIX_EPOCH + days(3_000_000)), "9999-12-31T23:59:59Z");
    }

    #[test]
    fn one_moment_has_three_encodings() {
        let moment = unix(1_797_000_000.0);
        assert_eq!(
            serde_json::to_value(ReferenceDate::from(moment)).unwrap(),
            serde_json::json!(818_692_800.0)
        );
        assert_eq!(
            serde_json::to_value(EpochMillisDate::from(moment)).unwrap(),
            serde_json::json!(1_797_000_000_000.0)
        );
        assert_eq!(
            serde_json::to_string(&Iso8601Date::from(moment)).unwrap(),
            "\"2026-12-11T14:40:00Z\""
        );
    }

    #[test]
    fn whole_numbers_as_swift_writes_them_are_read() {
        let moment = unix(1_797_000_000.0);
        assert_eq!(
            serde_json::from_str::<ReferenceDate>("818692800").unwrap().timestamp(),
            moment
        );
        assert_eq!(
            serde_json::from_str::<EpochMillisDate>("1797000000000")
                .unwrap()
                .timestamp(),
            moment
        );
        assert_eq!(
            serde_json::from_str::<Iso8601Date>("\"2026-12-11T14:40:00Z\"")
                .unwrap()
                .timestamp(),
            moment
        );
    }

    #[test]
    fn a_value_in_another_encoding_is_refused_where_the_json_shows_it() {
        assert!(serde_json::from_str::<ReferenceDate>("\"2026-12-11T14:40:00Z\"").is_err());
        assert!(serde_json::from_str::<Iso8601Date>("818692800").is_err());
        let error = serde_json::from_str::<Iso8601Date>("\"yesterday\"").unwrap_err();
        assert!(
            error
                .to_string()
                .starts_with("Expected date string to be ISO8601-formatted."),
            "{error}"
        );
        // Milliseconds read as reference seconds land tens of thousands of years ahead.
        let error = serde_json::from_str::<ReferenceDate>("1797000000000").unwrap_err();
        assert!(
            error.to_string().starts_with("the date is outside the years 1 to 9999"),
            "{error}"
        );
        assert!(serde_json::from_str::<EpochMillisDate>("1e300").is_err());
    }

    #[test]
    fn only_years_1_to_9999_exist() {
        assert_eq!(
            Timestamp::from_reference_seconds(EARLIEST).unwrap().to_iso8601(),
            "0001-01-01T00:00:00Z"
        );
        assert_eq!(
            Timestamp::from_reference_seconds(END - 1.0).unwrap().to_iso8601(),
            "9999-12-31T23:59:59Z"
        );
        for seconds in [EARLIEST - 1.0, END, f64::NAN, f64::INFINITY, f64::NEG_INFINITY] {
            assert_eq!(
                Timestamp::from_reference_seconds(seconds),
                Err(DateError::OutOfRange),
                "{seconds}"
            );
        }
    }

    #[test]
    fn dates_order_and_subtract() {
        assert!(unix(1.0) < unix(2.0));
        assert_eq!(unix(1.0).partial_cmp(&unix(1.0)), Some(Ordering::Equal));
        let zero = |seconds| Timestamp::from_reference_seconds(seconds).unwrap();
        assert_eq!(zero(-0.0).cmp(&zero(0.0)), Ordering::Equal);
        assert!((unix(3.5).seconds_since(unix(5.0)) + 1.5).abs() < f64::EPSILON);
    }

    // PipelineDetailTests.testDatesParseWithAndWithoutFractionalSeconds, with the values checked.
    #[test]
    fn forge_dates_parse_with_and_without_a_fraction_and_in_any_zone() {
        assert_eq!(parsed("1970-01-01T00:00:00Z"), Some(0.0));
        assert_eq!(parsed("2026-10-02T10:00:00Z"), Some(1_790_935_200.0));
        assert_eq!(parsed("2026-10-02T10:00:00.5Z"), Some(1_790_935_200.5));
        assert_eq!(parsed("2026-10-02T10:00:00.12500000099Z"), Some(1_790_935_200.125));
        for same in [
            "2026-10-02T12:00:00+02:00",
            "2026-10-02T12:00:00+0200",
            "2026-10-02T12:00:00+02",
        ] {
            assert_eq!(parsed(same), Some(1_790_935_200.0), "{same}");
        }
        assert_eq!(parsed("2026-10-02T04:30:00-05:30"), Some(1_790_935_200.0));
        assert_eq!(parsed("2024-02-29T00:00:00Z"), Some(1_709_164_800.0));
    }

    #[test]
    fn anything_that_is_not_a_date_is_refused() {
        for bad in [
            "",
            "yesterday",
            "2026-10-02",
            "2026-10-02T10:00:00",
            "2026-10T10:00:00Z",
            "2026-10-02-01T10:00:00Z",
            "26-10-02T10:00:00Z",
            "2026-1x-02T10:00:00Z",
            "2026-13-02T10:00:00Z",
            "2026-00-02T10:00:00Z",
            "2026-10-00T10:00:00Z",
            "2026-02-29T10:00:00Z",
            "0000-10-02T10:00:00Z",
            "0001-01-01T00:00:00+01:00",
            "2026-10-02T10:00Z",
            "2026-10-02T24:00:00Z",
            "2026-10-02T10:60:00Z",
            "2026-10-02T10:00:60Z",
            "2026-10-02T10:00:00.Z",
            "2026-10-02T10:00:00.1xZ",
            "2026-10-02T10:00:00Zjunk",
            "2026-10-02T10:00:00+",
            "2026-10-02T10:00:00+2x",
            "2026-10-02T10:00:00+020",
            "2026-10-02T10:00:00+24:00",
            "2026-10-02T10:00:00+2:00",
            "2026-10-02T10:00:00+02:0",
            "2026-10-02T10:00:00+02:60",
        ] {
            assert_eq!(parsed(bad), None, "{bad}");
        }
    }

    #[test]
    fn a_fraction_never_rounds_up_to_the_next_second() {
        let date = Timestamp::from_reference_seconds(215_226_726_411.999_97).unwrap();
        let back = Timestamp::parse_iso8601(&date.to_iso8601()).unwrap();
        assert_eq!(back.reference_seconds().to_bits(), 215_226_726_411_f64.to_bits());
    }

    proptest! {
        #[test]
        fn reference_dates_round_trip_exactly(seconds in EARLIEST..END) {
            let date = ReferenceDate::try_from(seconds).unwrap();
            let json = serde_json::to_string(&date).unwrap();
            prop_assert_eq!(serde_json::from_str::<ReferenceDate>(&json).unwrap(), date);
        }

        #[test]
        fn epoch_milliseconds_round_trip_to_the_millisecond(milliseconds in 0_u32.., high in 0_u32..1_000) {
            let date = EpochMillisDate::try_from(f64::from(high) * 4_294_967_296.0 + f64::from(milliseconds)).unwrap();
            let json = serde_json::to_string(&date).unwrap();
            let back = serde_json::from_str::<EpochMillisDate>(&json).unwrap();
            prop_assert!(back.timestamp().seconds_since(date.timestamp()).abs() < 0.0005);
        }

        #[test]
        fn iso_dates_round_trip_to_the_second(seconds in EARLIEST..END) {
            let date = Iso8601Date::from(Timestamp::from_reference_seconds(seconds).unwrap());
            let json = serde_json::to_string(&date).unwrap();
            let back = serde_json::from_str::<Iso8601Date>(&json).unwrap();
            prop_assert!((back.timestamp().reference_seconds() - seconds.floor()).abs() < f64::EPSILON);
        }
    }
}
