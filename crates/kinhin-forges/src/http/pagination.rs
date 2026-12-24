//! Bounds for reading from a forge that may be hostile or broken: a count the server reports must never make the client
//! page for ever or fill memory. Ported from `ForgePagination.swift`.

use std::ops::RangeInclusive;

use kinhin_domain::{ForgeId, RedactedText, Redactor};
use reqwest::Url;

use crate::Error;

/// The pages any one paginated read follows at most.
pub(crate) const PAGES: RangeInclusive<u32> = 1..=20;

/// The most placeholders that are made from a count alone.
const MAX_REPORTED_COUNT: i64 = 1_000;

/// The address `link` of the next page. The token goes there, so it has to be on the server `api`.
pub(crate) fn trusted(forge: ForgeId, api: &Url, link: &str, redactor: &dyn Redactor) -> Result<Url, Error> {
    let is_api = |url: &Url| url.origin() == api.origin() && url.username().is_empty() && url.password().is_none();
    Url::parse(link)
        .ok()
        .filter(is_api)
        .ok_or_else(|| Error::UntrustedLink {
            forge,
            link: RedactedText::new(link, redactor),
        })
}

/// A count the server reports, within `0..=1000`.
pub(crate) fn clamped_count(reported: i64) -> usize {
    usize::try_from(reported.clamp(0, MAX_REPORTED_COUNT)).unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    // HostileForgeTests.testGiteaQueuedTaskCountIsClamped
    #[test]
    fn a_reported_count_stays_in_bounds() {
        for (reported, count) in [
            (i64::MIN, 0),
            (-5, 0),
            (0, 0),
            (7, 7),
            (1_000, 1_000),
            (1_001, 1_000),
            (i64::MAX, 1_000),
        ] {
            assert_eq!(clamped_count(reported), count, "{reported}");
        }
    }
}
