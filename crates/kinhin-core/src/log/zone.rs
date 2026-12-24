//! The time in front of a line.

use std::time::SystemTime;

use jiff::Timestamp;
use jiff::tz::TimeZone;

/// The time zone that lines of plain text are written in.
#[derive(Clone, Debug)]
pub struct Zone(TimeZone);

impl Zone {
    /// The one this machine is set to, or UTC when that cannot be found out.
    #[must_use]
    pub fn system() -> Self {
        Self(TimeZone::system())
    }

    /// UTC.
    #[must_use]
    pub const fn utc() -> Self {
        Self(TimeZone::UTC)
    }

    /// `time` here, as `yyyy-MM-dd HH:mm:ss`.
    pub(super) fn local(&self, time: SystemTime) -> String {
        self.0
            .to_datetime(timestamp(time))
            .strftime("%Y-%m-%d %H:%M:%S")
            .to_string()
    }
}

/// `time` in UTC, as `yyyy-MM-ddTHH:mm:ss.SSSZ`.
pub(super) fn iso8601(time: SystemTime) -> String {
    timestamp(time).strftime("%Y-%m-%dT%H:%M:%S%.3fZ").to_string()
}

/// A clock set further away than the year 9999 shows as 1970: a wrong date is no reason to lose the line.
fn timestamp(time: SystemTime) -> Timestamp {
    Timestamp::try_from(time).unwrap_or(Timestamp::UNIX_EPOCH)
}

#[cfg(test)]
mod tests {
    use std::time::{Duration, UNIX_EPOCH};

    use super::*;

    #[test]
    fn local_time_follows_the_zone_through_summer_and_winter() {
        let berlin = Zone(TimeZone::posix("CET-1CEST,M3.5.0,M10.5.0/3").unwrap());
        // From `TZ=Europe/Berlin date -d @<seconds>`.
        for (seconds, expected) in [
            (0, "1970-01-01 01:00:00"),
            (1_782_864_000, "2026-07-01 02:00:00"),
            (1_798_675_199, "2026-12-31 00:59:59"),
        ] {
            assert_eq!(berlin.local(UNIX_EPOCH + Duration::from_secs(seconds)), expected);
        }
    }

    #[test]
    fn iso_time_has_milliseconds_and_drops_the_rest() {
        for (time, expected) in [
            (UNIX_EPOCH, "1970-01-01T00:00:00.000Z"),
            (
                UNIX_EPOCH + Duration::from_micros(1_999_999),
                "1970-01-01T00:00:01.999Z",
            ),
            (UNIX_EPOCH + Duration::from_millis(1_050), "1970-01-01T00:00:01.050Z"),
        ] {
            assert_eq!(iso8601(time), expected);
        }
    }

    #[test]
    fn a_clock_beyond_every_calendar_still_gives_a_date() {
        // A year above 11000, which the clock of Windows can still hold.
        let far = UNIX_EPOCH + Duration::from_mins(5_000_000_000);
        assert_eq!(iso8601(far), "1970-01-01T00:00:00.000Z");
        assert_eq!(Zone::utc().local(far), "1970-01-01 00:00:00");
    }
}
